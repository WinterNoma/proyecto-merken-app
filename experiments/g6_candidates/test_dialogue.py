from contextlib import contextmanager
from pathlib import Path

import pytest

from experiments.g6 import bank

from . import acquire, dialogue, dialogue_score

NAME = "lfm3"
ENGINE = acquire.EXTENDED


@pytest.fixture
def fake_runner(monkeypatch):
    calls = []
    errors = []

    @contextmanager
    def generator(spec, _storage, _runner):
        def predict(request):
            assert request.keys() == {"id", "prompt"}
            calls.append(request)
            intents = []
            if request["id"] == "C05.1":
                intents.append(
                    {"tipo": "cerrar_resumen", "cita": "Ando con dolor de cabeza, un 6 de 10."}
                )
            return {
                "id": request["id"],
                "output": bank.encoded({"hechos": [], "intencion": intents}),
                "error": None,
                "finish": "eog",
                "input_tokens": 600,
                "output_tokens": 21,
                "first_sample_ms": 5,
                "last_sample_ms": 10,
                "ttft_ms": 5,
                "last_token_ms": 10,
                "elapsed_ms": 12,
                "wall_ms": 13,
                "peak_rss_bytes": 1234,
                "peak_rss_reason": None,
            }

        yield (
            {
                "ready": True,
                "grammar_sha256": spec["grammar"],
                "load_ms": 20,
                "verify_ms": 40,
                "process_ready_ms": 65,
            },
            predict,
        )
        if errors:
            raise errors[0]

    monkeypatch.setattr(acquire, "_generator", generator)
    return calls, errors


def _capture(path, name=NAME):
    dialogue.capture(name, ENGINE, path.parent / "models", path.parent / "runner.exe", path)


def _save(path, header, rows, trailer=None):
    if trailer is None:
        trailer = {"closed": True, "count": len(rows)}
    payload = "".join(bank.encoded(record) + "\n" for record in [header, *rows, trailer]).encode()
    path.write_bytes(payload)
    return bank.digest(payload)


def test_full_bank_replays_three_trajectories_without_weights_or_labels(
    tmp_path, monkeypatch, fake_runner
):
    opened = []
    path_open = Path.open

    def record_open(path, *args, **kwargs):
        opened.append(path)
        return path_open(path, *args, **kwargs)

    monkeypatch.setattr(Path, "open", record_open)
    calls, _ = fake_runner
    raw = tmp_path / "raw.jsonl"
    _capture(raw)
    checksum = bank.file_digest(raw)
    header, rows = dialogue.read_capture(raw, checksum, NAME, ENGINE)
    assert header["spec"] == dialogue.specification(NAME, ENGINE)
    assert len(calls) == len(rows) > 142
    assert len({row["id"] for row in rows}) == 142
    assert len({(row["id"], row["input_sha256"]) for row in rows}) == len(rows)
    for call, row in zip(calls, rows, strict=True):
        assert row["input_sha256"] == bank.digest(call["prompt"].encode("utf8"))

    follow_ups = [call["prompt"] for call in calls if call["id"] == "C05.2"]
    assert len(follow_ups) >= 2
    assert all(
        "Historial: " in prompt and "Ando con dolor de cabeza" in prompt for prompt in follow_ups
    )
    assert '"id": "resumen"' not in follow_ups[0]
    assert '"id": "resumen"' in follow_ups[1]

    def unexpected_generator(*_):
        pytest.fail("replay tried to start inference")

    monkeypatch.setattr(acquire, "_generator", unexpected_generator)
    decisions = tmp_path / "decisions.jsonl"
    dialogue.replay(NAME, ENGINE, raw, checksum, decisions)
    initial = decisions.read_bytes()
    dialogue.replay(NAME, ENGINE, raw, checksum, decisions)
    assert decisions.read_bytes() == initial
    records = bank.index(bank.read_lines(decisions))
    assert list(records) == list(dict.fromkeys(row["id"] for row in rows))
    assert records["C05.1"]["schema"] and records["C05.1"]["own"]["action"] == "resumen"
    assert not records["C05.1"]["backup"]["called"]
    assert records["C05.2"]["fixed"]["input_sha256"] != records["C05.2"]["own"]["input_sha256"]
    assert all("gold" not in p.parts and "targets.sha256.json" != p.name for p in opened)


def test_portable_trace_validation_rejects_tampering_before_replay(
    tmp_path, monkeypatch, fake_runner
):
    raw = tmp_path / "raw.jsonl"
    _capture(raw)
    checksum = bank.file_digest(raw)
    verify = bank.verify_files

    def checkout_only(path, base):
        if path.name == "sources.json":
            raise FileNotFoundError("historical host not checked out")
        return verify(path, base)

    with monkeypatch.context() as isolated:
        isolated.setattr(bank, "verify_files", checkout_only)
        header, rows = dialogue.read_capture(raw, checksum, NAME, ENGINE)
        with pytest.raises(FileNotFoundError, match="historical host"):
            dialogue.replay(NAME, ENGINE, raw, checksum, tmp_path / "blocked.jsonl")
        assert not (tmp_path / "blocked.jsonl").exists()

    altered = tmp_path / "altered.jsonl"
    with pytest.raises(ValueError, match="hash mismatch"):
        dialogue.read_capture(raw, "0" * 64, NAME, ENGINE)
    bad_checksum = _save(altered, header, rows, {"closed": False, "count": len(rows)})
    with pytest.raises(ValueError, match="incomplete"):
        dialogue.read_capture(altered, bad_checksum, NAME, ENGINE)
    bad_checksum = _save(altered, header, [rows[0], *rows])
    with pytest.raises(ValueError, match="duplicate"):
        dialogue.read_capture(altered, bad_checksum, NAME, ENGINE)
    bad_checksum = _save(altered, header, rows[1:])
    with pytest.raises(ValueError, match="missing or reordered"):
        dialogue.read_capture(altered, bad_checksum, NAME, ENGINE)
    bad_checksum = _save(altered, header, [{**rows[0], "last_sample_ms": 90}, *rows[1:]])
    with pytest.raises(ValueError, match="sample times"):
        dialogue.read_capture(altered, bad_checksum, NAME, ENGINE)

    index = next(i for i, row in enumerate(rows) if row["id"] == "C05.2")
    assert rows[index + 1]["id"] == "C05.2"
    reordered = [*rows[:index], rows[index + 1], rows[index], *rows[index + 2 :]]
    bad_checksum = _save(altered, header, reordered)
    out = tmp_path / "decisions.jsonl"
    with pytest.raises(ValueError, match="physical prompt order"):
        dialogue.replay(NAME, ENGINE, altered, bad_checksum, out)
    assert not out.exists()

    wrong_prompt = [{**rows[0], "input_sha256": "f" * 64}, *rows[1:]]
    bad_checksum = _save(altered, header, wrong_prompt)
    with pytest.raises(ValueError, match="missing capture"):
        dialogue.replay(NAME, ENGINE, altered, bad_checksum, out)
    assert not out.exists()


def test_projection_changes_or_relabelled_responses_fail_even_with_fresh_hashes(
    tmp_path, monkeypatch, fake_runner
):
    source = "lfm25"
    raw = tmp_path / "actual.jsonl"
    projected = tmp_path / "decisions.jsonl"
    _capture(raw, source)
    checksum = bank.file_digest(raw)
    dialogue.replay(source, ENGINE, raw, checksum, projected)
    expected = projected.read_bytes()
    records = bank.read_lines(projected)
    scored = []
    monkeypatch.setattr(dialogue_score, "_metrics", lambda *_: scored.append(True) or {})

    def evaluate(name=source, path=raw):
        return dialogue_score.evaluate(
            name, ENGINE, path, bank.file_digest(path), projected, bank.file_digest(projected)
        )

    for modified in (
        [records[1], records[0], *records[2:]],
        [{**records[0], "schema": not records[0]["schema"]}, *records[1:]],
    ):
        projected.write_bytes(b"".join(bank.encoded(r).encode() + b"\n" for r in modified))
        with pytest.raises(ValueError, match="replay"):
            evaluate()
    projected.write_bytes(expected)
    header, rows = dialogue.read_capture(raw, checksum, source, ENGINE)
    relabelled = tmp_path / "alternative.jsonl"
    for replacement in ("oskaron", "aion"):
        header["spec"] = dialogue.specification(replacement, ENGINE)
        _save(relabelled, header, rows)
        with pytest.raises(ValueError, match="response specification"):
            evaluate(replacement, relabelled)
    assert not scored
    evaluate()
    assert scored == [True]


def test_failed_runner_shutdown_leaves_no_success_footer(tmp_path, fake_runner):
    calls, errors = fake_runner
    errors.append(RuntimeError("runner close failed"))
    raw = tmp_path / "raw.jsonl"
    with pytest.raises(RuntimeError, match="runner close failed"):
        _capture(raw)
    assert len(calls) == len(bank.read_lines(raw)) - 1
    with pytest.raises(ValueError, match="incomplete"):
        dialogue.read_capture(raw, bank.file_digest(raw), NAME, ENGINE)
    with pytest.raises(FileExistsError):
        _capture(raw)


def test_rejects_unpinned_manifests_before_following_listed_paths(tmp_path, monkeypatch):
    monkeypatch.setattr(bank, "BANK", tmp_path)
    (tmp_path / "inputs.sha256.json").write_text('{"gold/I.jsonl":"irrelevant"}', encoding="utf8")
    with pytest.raises(ValueError, match="unexpected frozen manifest"):
        dialogue._episodes()
