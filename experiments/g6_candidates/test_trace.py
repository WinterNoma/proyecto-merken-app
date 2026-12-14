from copy import deepcopy
from types import SimpleNamespace

import pytest

from experiments.g6 import bank

from . import acquire, protocol, report, trace


def _trial():
    name = "tde"
    start = dict(
        ready=True,
        verify_ms=2,
        load_ms=20,
        python="3.12.13",
        packages={"onnxruntime": "a", "tokenizers": "b", "numpy": "c"},
    )
    header = {"spec": acquire.settings(name, acquire.CPU), "start": start}
    samples = protocol.samples(name, None)
    rows = [
        {
            "id": req["id"],
            "answers": [bool(i == 0), None, False, False, False, False],
            "input_sha256": protocol.fingerprint(req),
            "wall_ms": 1,
            "cpu_ms": 2,
            "peak_rss_bytes": 30,
        }
        for i, req in enumerate(protocol.payloads(name, samples, None))
    ]
    return [header, *rows, {"closed": True, "count": len(rows)}]


def _save(path, records):
    body = b"".join(bank.encoded(x).encode() + b"\n" for x in records)
    path.write_bytes(body)
    return bank.digest(body)


def test_intents_verify_requests_and_closure_before_scoring_and_restore_original_ids(
    monkeypatch, tmp_path
):
    seen = []
    monkeypatch.setattr(
        report.intent_scores, "evaluate", lambda predictions: seen.append(predictions)
    )
    full = _trial()
    path = tmp_path / "decisions.jsonl"

    def run(records, *, fixed=None):
        observed = _save(path, records)
        return report.report("tde", acquire.CPU, None, path, fixed or observed)

    bad = deepcopy(full)
    bad[0]["spec"]["questions"].reverse()
    with pytest.raises(ValueError, match="setup"):
        run(bad)
    with pytest.raises(ValueError, match="incomplete"):
        run(full[:-1])
    with pytest.raises(ValueError, match="order"):
        run([full[0], full[2], full[1], *full[3:]])
    forged = deepcopy(full)
    forged[2]["input_sha256"] = full[1]["input_sha256"]
    with pytest.raises(ValueError, match="order"):
        run(forged)
    bad = deepcopy(full)
    bad[2]["answers"] = bad[2]["answers"][::-1]
    with pytest.raises(ValueError, match="hash"):
        run(bad, fixed=_save(path, full))
    bad[2]["answers"][0] = 1
    with pytest.raises(ValueError, match="verdicts"):
        run(bad)
    bad[2]["answers"][0] = False
    bad[2]["wall_ms"] = -1
    with pytest.raises(ValueError, match="memory"):
        run(bad)
    assert not seen
    result = run(full)
    assert list(seen[0]) == list(bank.turns("ACINS"))
    assert seen[0]["A01.1"] == full[1]["answers"]
    assert result["time"]["attempts"] == 122
    assert "A01.1" not in bank.encoded(result)


def test_sample_times_measure_tokens_even_when_the_first_character_uses_two_bytes():
    row = dict(output_tokens=3, first_sample_ms=10, last_sample_ms=30, ttft_ms=20, elapsed_ms=40)
    assert trace._sample_rate(row) == 100
    assert (
        trace._sample_rate({**row, "output_tokens": 1, "last_sample_ms": 10, "ttft_ms": None})
        is None
    )
    with pytest.raises(ValueError, match="sample times"):
        trace._sample_rate({**row, "first_sample_ms": 21})


def test_generator_rejects_changed_grammar_and_restores_prior_environment(monkeypatch, tmp_path):
    import os
    from contextlib import nullcontext

    key = "PULSYS_G6_GRAMMAR"
    monkeypatch.setenv(key, "prior")
    exe = tmp_path / "runner.exe"
    exe.write_bytes(b"test")
    settings = acquire.settings("lfm3", acquire.EXTENDED)
    settings["binary"] = bank.file_digest(exe)
    child = SimpleNamespace(ready={"grammar_sha256": None}, request=None)
    monkeypatch.setattr(acquire, "Runner", lambda *a, **kw: nullcontext(child))
    with pytest.raises(ValueError, match="grammar"):
        with acquire._generator(settings, tmp_path, exe):
            pytest.fail("altered grammar was accepted")
    assert os.environ[key] == "prior"
    settings.update(name="nuextract2", grammar=None)
    with acquire._generator(settings, tmp_path, exe):
        assert key not in os.environ
    assert os.environ[key] == "prior"
    child.ready = {}
    with pytest.raises(ValueError, match="grammar"):
        with acquire._generator(settings, tmp_path, exe):
            pytest.fail("missing grammar declaration")


def test_native_library_set_is_verified_before_launch(monkeypatch, tmp_path):
    app = tmp_path / "llama-server.exe"
    app.write_bytes(b"version")
    manifest = {"files": {app.name: bank.file_digest(app)}}
    (tmp_path / "native.json").write_text(bank.encoded(manifest), encoding="utf8")
    monkeypatch.setattr(protocol, "ROOT", tmp_path)
    acquire._verify_ggml(app)
    (tmp_path / "unexpected.dll").write_bytes(b"x")
    with pytest.raises(ValueError, match="differ"):
        acquire._verify_ggml(app)


def test_impossible_process_times_never_reach_the_evaluator(tmp_path, monkeypatch):
    name = "lfm3"
    engine = acquire.EXTENDED
    spec = acquire.settings(name, engine)
    header = dict(
        spec=spec,
        start=dict(
            ready=True,
            process_ready_ms=55,
            verify_ms=10,
            load_ms=40,
            grammar_sha256=spec["grammar"],
        ),
    )
    samples = [{"id": "fictional", "text": "Luz"}]
    monkeypatch.setattr(protocol, "samples", lambda *_: samples)
    seen = []
    monkeypatch.setattr(report, "_control_source", lambda: "verified")
    monkeypatch.setattr(report.score, "project_requests", lambda *a: ([], {}))
    monkeypatch.setattr(report.pair_scores, "evaluate", lambda *a: seen.append(True))
    [req] = protocol.payloads(name, samples, None)
    response = dict(
        id="P001",
        input_sha256=protocol.fingerprint(req),
        input_tokens=51,
        output_tokens=3,
        output="éA",
        finish="eog",
        error=None,
        first_sample_ms=10,
        last_sample_ms=30,
        ttft_ms=20,
        last_token_ms=31,
        elapsed_ms=55,
        wall_ms=56,
        peak_rss_bytes=79,
    )
    path = tmp_path / "trace.jsonl"

    def measure(start=None, **edits):
        changed = {**header, "start": {**header["start"], **(start or {})}}
        digest = _save(path, [changed, {**response, **edits}, {"closed": True, "count": 1}])
        return report.report(name, engine, tmp_path, path, digest)

    bad = [
        dict(start=dict(process_ready_ms=3)),
        dict(output="", output_tokens=0, first_sample_ms=None, last_sample_ms=None),
        dict(output_tokens=1, first_sample_ms=10, last_sample_ms=10),
        dict(finish="timeout", error="timeout"),
        dict(input_tokens=4096, finish="error", error="decode_failed"),
    ]
    for example in bad:
        with pytest.raises(ValueError):
            measure(**example)
    assert not seen
    assert measure()["time"]["sampled_tokens_s"]["median"] == 100
    assert len(seen) == 1


def test_alias_must_resolve_to_the_exact_verified_launcher(tmp_path, monkeypatch):
    app = tmp_path / "llama-server.exe"
    app.write_bytes(b"version")
    manifest = {"files": {app.name: bank.file_digest(app)}}
    (tmp_path / "native.json").write_text(bank.encoded(manifest), encoding="utf8")
    alternate = tmp_path / "other.bin"
    alternate.write_bytes(b"other")
    monkeypatch.setattr(protocol, "ROOT", tmp_path)
    alias = tmp_path / "another" / app.name
    resolve = type(app).resolve
    monkeypatch.setattr(
        type(app),
        "resolve",
        lambda self, strict=False: alternate if self == alias else resolve(self, strict=strict),
    )
    with pytest.raises(ValueError, match="reference"):
        acquire._verify_ggml(alias)
