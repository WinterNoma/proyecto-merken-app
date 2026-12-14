from contextlib import contextmanager
from copy import deepcopy
from types import SimpleNamespace

import pytest

from experiments.g6 import bank, prompts

from . import acquire, chats, protocol
from . import example_order as probe

EXPECTED_POSITIONS = (1, 11, 21, 31, 41, 51, 61, 71)


def _write(path, records):
    payload = "".join(bank.encoded(record) + "\n" for record in records).encode("utf8")
    path.write_bytes(payload)
    return bank.digest(payload)


def _header(config):
    timing = dict(ready=True, process_ready_ms=15, verify_ms=2, load_ms=10)
    if config["engine"] == acquire.EXTENDED:
        timing["grammar_sha256"] = config["grammar"]
    return {"spec": config, "start": timing}


def _row(request, output, engine):
    row = {
        "id": request["id"],
        "input_sha256": protocol.fingerprint(request),
        "output": output,
        "input_tokens": 645,
        "output_tokens": 100,
        "finish": "eog",
        "error": None,
        "ttft_ms": 3,
        "last_token_ms": 9,
        "elapsed_ms": 10,
        "wall_ms": 11,
        "peak_rss_bytes": 42,
    }
    if engine == acquire.EXTENDED:
        row.update(first_sample_ms=2, last_sample_ms=9)
    return row


@pytest.fixture(params=("lfm25", "lfm3"))
def trial(request, monkeypatch, tmp_path):
    name = request.param
    engine = probe.HISTORICAL[name][0]
    config = acquire.settings(name, engine)
    samples = [{"id": f"private-{81 - i}", "text": f"Frase reservada {i}"} for i in range(1, 81)]
    monkeypatch.setattr(protocol, "samples", lambda *_: samples)
    monkeypatch.setattr(
        probe,
        "get_clock_info",
        lambda _: SimpleNamespace(implementation="QueryPerformanceCounter()"),
    )
    _, (first, second) = probe._system_variants(prompts.SYSTEM)
    requests = protocol.payloads(name, samples, None)
    base = tmp_path / "base.jsonl"
    first_json = bank.encoded(first)
    second_json = f'{{ "intencion": {bank.encoded(second["intencion"])}, "hechos": {bank.encoded(second["hechos"])} }}'
    other_json = '{"hechos":[],"intencion":[]}'
    malformed = '{"hechos": [}'
    original = dict(
        zip(
            EXPECTED_POSITIONS,
            (
                first_json,
                first_json,
                second_json,
                second_json,
                other_json,
                other_json,
                malformed,
                malformed,
            ),
            strict=True,
        )
    )
    inverted = dict(
        zip(
            EXPECTED_POSITIONS,
            (
                second_json,
                other_json,
                first_json,
                malformed,
                other_json,
                second_json,
                malformed,
                first_json,
            ),
            strict=True,
        )
    )
    historical = [
        _row(payload, original.get(i, other_json), engine) for i, payload in enumerate(requests, 1)
    ]
    base_sha = _write(base, [_header(config), *historical, {"closed": True, "count": 80}])
    monkeypatch.setitem(probe.HISTORICAL, name, (engine, base_sha))
    calls = []

    def predict(payload):
        calls.append(payload)
        position = int(payload["id"][1:])
        if len(calls) % 2:
            output = inverted[position]
        else:
            fact = {
                **first["hechos"][0],
                "cita": f"Frase reservada {position}",
            }
            output = bank.encoded({"hechos": [fact], "intencion": []})
        return _row(payload, output, engine)

    @contextmanager
    def simulated_generator(actual, *_):
        assert actual == config
        yield _header(config)["start"], predict

    monkeypatch.setattr(acquire, "_generator", simulated_generator)
    raw = tmp_path / "capture.jsonl"
    return SimpleNamespace(
        name=name,
        basedir=tmp_path,
        base=base,
        base_sha=base_sha,
        raw=raw,
        calls=calls,
        selected=[requests[pos - 1] for pos in EXPECTED_POSITIONS],
        original=[historical[pos - 1] for pos in EXPECTED_POSITIONS],
    )


def _capture(trial):
    probe.capture(
        trial.name,
        trial.basedir,
        trial.base,
        trial.basedir / "weights",
        trial.basedir / "runner",
        trial.raw,
    )
    return bank.file_digest(trial.raw)


def test_round_trip_interleaves_only_two_alterations_and_publishes_aggregates(trial, capsys):
    checksum = _capture(trial)
    assert checksum in capsys.readouterr().out
    plan = probe._plan(trial.name, trial.basedir, trial.base)
    assert plan.original == trial.original
    prefix, text1, obj1, text2, obj2 = prompts.SYSTEM.rsplit("\n", 4)
    expected = ("\n".join((prefix, text2, obj2, text1, obj1)), prefix)
    assert len(trial.calls) == 16
    for i, request in enumerate(trial.calls):
        original = trial.selected[i // 2]
        before, after = original["prompt"].split(prompts.SYSTEM)
        assert request == {"id": original["id"], "prompt": before + expected[i % 2] + after}
    with pytest.raises(FileExistsError):
        _capture(trial)
    assert len(trial.calls) == 16

    result = probe.replay(trial.name, trial.basedir, trial.base, trial.raw, checksum)
    variants = result["variants"]
    assert result["positions"] == list(EXPECTED_POSITIONS)
    assert [metrics["attempts"] for metrics in variants.values()] == [8, 8, 8]
    assert variants["original"]["exact_example_1"] == 2
    assert variants["inverted"]["exact_example_2"] == 2
    assert variants["inverted"]["absent_fact_quotes_matching_an_example"] == 6
    assert variants["no_examples"]["fact_quotes_present"] == 8
    assert variants["no_examples"]["fact_quotes_absent"] == 0
    assert result["inversion_identity_transitions"] == {
        "example_1": {"example_1": 0, "example_2": 1, "other": 1, "unusable": 0},
        "example_2": {"example_1": 1, "example_2": 0, "other": 0, "unusable": 1},
        "other": {"example_1": 0, "example_2": 1, "other": 1, "unusable": 0},
        "unusable": {"example_1": 1, "example_2": 0, "other": 0, "unusable": 1},
    }
    assert result["historical_sha256"] == trial.base_sha
    rendered = bank.encoded(result)
    for value in ("Frase reservada", "private-", "P001", "Eva", "Me duele", "input_sha256"):
        assert value not in rendered


@pytest.mark.parametrize(
    ("field", "value", "message"),
    [
        ("variant", "no_examples", "different variant"),
        ("id", "P002", "response ID"),
        ("input_sha256", "f" * 64, "prompt fingerprint"),
        ("finish", "limit", "token limit"),
        ("finish", "unknown", "invalid model finish"),
    ],
)
def test_replay_rejects_altered_metadata_even_with_matching_raw_sha(trial, field, value, message):
    _capture(trial)
    records = bank.read_lines(trial.raw)
    records[1][field] = value
    checksum = _write(trial.raw, records)
    with pytest.raises(ValueError, match=message):
        probe.replay(trial.name, trial.basedir, trial.base, trial.raw, checksum)


def test_replay_checks_both_receipts_and_requires_clean_closure(trial):
    checksum = _capture(trial)
    records = bank.read_lines(trial.raw)
    records[0]["design"]["positions"][0] = 2
    altered = _write(trial.raw, records)
    with pytest.raises(ValueError, match="capture hash"):
        probe.replay(trial.name, trial.basedir, trial.base, trial.raw, checksum)
    with pytest.raises(ValueError, match="demonstration design"):
        probe.replay(trial.name, trial.basedir, trial.base, trial.raw, altered)
    partial = _write(trial.raw, records[:-1])
    with pytest.raises(ValueError, match="incomplete"):
        probe.replay(trial.name, trial.basedir, trial.base, trial.raw, partial)
    trial.base.write_bytes(trial.base.read_bytes() + b" ")
    with pytest.raises(ValueError, match="trace hash"):
        probe.replay(trial.name, trial.basedir, trial.base, trial.raw, partial)


def test_observations_distinguish_stop_errors_schema_and_usable_objects():
    _, (first, second) = probe._system_variants(prompts.SYSTEM)
    partial = deepcopy(first)
    partial["hechos"][0]["cita"] = "está aquí"
    rows = [
        {"finish": "limit", "output": bank.encoded(partial)},
        {"finish": "eog", "output": bank.encoded(second), "error": "incomplete_output_utf8"},
        {"finish": "eog", "output": '{"hechos": [}'},
        {"finish": "timeout", "output": "", "error": "timeout"},
        {"finish": "error", "output": "", "error": "decode_failed"},
    ]
    metrics, identities = probe._observe(rows, ["Sí, está aquí."] * len(rows), (first, second))
    assert (
        metrics["stop_eog"],
        metrics["stop_limit"],
        metrics["stop_timeout"],
        metrics["stop_error"],
    ) == (2, 1, 1, 1)
    assert metrics["responses_with_error"] == 3
    assert metrics["schema_valid"] == 2
    assert metrics["usable_schema_valid"] == 1
    assert metrics["exact_example_2"] == 0
    assert metrics["fact_quotes_present"] == metrics["absent_fact_quotes_matching_an_example"] == 1
    assert identities == ["other", "unusable", "unusable", "unusable", "unusable"]


@pytest.mark.parametrize(
    "modified",
    (
        prompts.SYSTEM + "\n",
        prompts.SYSTEM.replace("Mensaje: Eva", "Usuario: Eva"),
        prompts.SYSTEM.replace('"edad_anos"', '"no_existe"'),
    ),
)
def test_rejects_unverified_example_block_boundaries(modified):
    with pytest.raises(ValueError, match="two complete trailing"):
        probe._system_variants(modified)


def test_refuses_ambiguous_system_splice():
    payload = {"id": "P001", "prompt": chats.prompt("lfm25", prompts.SYSTEM)}
    with pytest.raises(ValueError, match="exactly once"):
        probe._variant_request(payload, prompts.SYSTEM, "replacement")
