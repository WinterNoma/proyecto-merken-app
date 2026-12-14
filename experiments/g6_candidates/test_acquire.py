from contextlib import contextmanager
from pathlib import Path
from types import SimpleNamespace

import pytest

from experiments.g6 import bank
from experiments.g6_hf import capture as reference

from . import acquire, protocol


def test_frozen_requests_are_label_free_and_omit_history(monkeypatch):
    opened = []
    original = Path.open

    def read(path, *args, **kwargs):
        opened.append(path)
        return original(path, *args, **kwargs)

    monkeypatch.setattr(Path, "open", read)
    rows = protocol.samples("tde", None)
    assert len(rows) == 122
    assert all("gold" not in p.parts and "decisions" not in p.parts for p in opened)
    assert len(protocol.QUESTIONS) == len(set(protocol.QUESTIONS)) == 6
    requests = protocol.payloads("uno", rows, None)
    assert all(
        request == {"id": f"P{i:03}", "text": row["text"], "questions": protocol.QUESTIONS}
        for i, (request, row) in enumerate(zip(requests, rows, strict=True), 1)
    )
    for name in protocol.DECISIONS:
        assert protocol.payloads(name, rows, None) == requests
    with pytest.raises(ValueError, match="external inputs"):
        protocol.samples("tde", Path("unused"))


def test_changed_manifest_cannot_direct_an_intent_reader_to_annotations(monkeypatch, tmp_path):
    (tmp_path / "inputs.sha256.json").write_text('{"gold/example":"x"}', encoding="utf8")
    monkeypatch.setattr(bank, "BANK", tmp_path)
    with pytest.raises(ValueError, match="unexpected frozen manifest"):
        protocol.samples("uno", None)


def test_grammar_models_keep_root_relative_paths_and_contrast_ids():
    records = protocol.catalog()
    assert len(records) == 16
    assert len(protocol.ORIGINALS) == 15
    assert all(name not in protocol.NAMES for name in reference.CANDIDATES)
    for name in protocol.GENERATIVE:
        record = protocol.model_record(name)
        assert record["root"] == "exports" and record["path"].endswith(".gguf")
        assert not Path(record["path"]).is_absolute()
        assert record["bytes"] > 0 and len(record["sha256"]) == 64
        [item] = protocol.payloads(name, [{"text": "Hola", "id": "hidden-reference"}], None)
        assert "Hola" in item["prompt"] and "hidden-reference" not in item["prompt"]
        assert protocol.fingerprint(item) == bank.digest(item["prompt"].encode())


def test_scope_uses_only_the_frozen_lexicon_and_first_word_per_occurrence(tmp_path, monkeypatch):
    path = tmp_path / "terminos.jsonl"
    path.write_text('{"term":"dolor leve"}\n{"term":"tos"}\n', encoding="utf8")
    monkeypatch.setattr(protocol, "TERMS", bank.file_digest(path))
    rows = [{"id": "never sent", "text": "Dolor leve y tos, pero no tos ni tosco."}]
    [item] = protocol.payloads("scope", rows, tmp_path)
    assert item["spans"] == [(0, 5), (13, 16), (26, 29)]
    assert protocol.payloads("gliner", rows, tmp_path) == [{"text": rows[0]["text"], "id": "P001"}]
    path.write_text('{"term":"otra"}', encoding="utf8")
    with pytest.raises(ValueError, match="vocabulary"):
        protocol.payloads("scope", rows, tmp_path)


def test_table_artifact_and_limits_are_checked_before_model_load(tmp_path, monkeypatch):
    root = tmp_path / "nuevos/rho/versions/int8_g128"
    root.mkdir(parents=True)
    weights = root / "calibration.json"
    weights.write_bytes(b"int8")
    files = {"versions/int8_g128/calibration.json": {"bytes": 4, "sha256": bank.digest(b"int8")}}
    monkeypatch.setattr(protocol, "catalog", lambda: {"rho": {"files": files}})
    assert protocol.verified_folder(tmp_path, "rho") == root.parents[1]
    weights.write_bytes(b"fp16")
    with pytest.raises(ValueError, match="mismatch"):
        protocol.verified_folder(tmp_path, "rho")
    (root / "unlisted").write_text("unexpected", encoding="utf8")
    with pytest.raises(ValueError, match="inventory"):
        protocol.verified_folder(tmp_path, "rho")


def test_unsupported_routes_do_not_start_inference(tmp_path):
    with pytest.raises(ValueError, match="incompatible"):
        acquire.settings("nuextract-tiny", acquire.FROZEN)
    with pytest.raises(ValueError, match="incompatible"):
        acquire.settings("vela", acquire.EXTENDED)
    with pytest.raises(ValueError, match="outside"):
        acquire.capture("vela", acquire.CPU, tmp_path, None, Path(__file__), None)
    with pytest.raises(ValueError, match="separate"):
        acquire.capture("vela", acquire.CPU, tmp_path, None, tmp_path / "inside", None)


def test_failing_close_leaves_no_completion_record(tmp_path, monkeypatch):
    seen = []

    @contextmanager
    def factory(config, storage):
        def predict(request):
            seen.append(request)
            return {"id": request["id"], "answers": [False] * 6}

        yield {"ready": True}, predict
        raise OSError("close failure")

    monkeypatch.setattr(acquire, "_classifier", factory)
    path = tmp_path / "raw.jsonl"
    with pytest.raises(OSError, match="close failure"):
        acquire.capture("uno", acquire.CPU, tmp_path / "weights", None, path, None)
    records = bank.read_lines(path)
    assert len(records) == 123
    assert records[-1]["input_sha256"] == protocol.fingerprint(seen[-1])
    assert "closed" not in records[-1]
    with pytest.raises(FileExistsError):
        acquire.capture("uno", acquire.CPU, tmp_path / "weights", None, path, None)


def test_peak_and_model_errors_propagate_instead_of_implicit_abstention(monkeypatch):
    item = {"id": "P001", "text": "Hola"}

    def reject(text):
        raise RuntimeError("CPU error")

    with pytest.raises(RuntimeError, match="CPU error"):
        acquire._classify(SimpleNamespace(predict=reject), item)
    monkeypatch.setattr(acquire, "_peak_rss", lambda _: (None, "memory read"))
    with pytest.raises(RuntimeError, match="memory read"):
        acquire._classify(SimpleNamespace(predict=lambda text: []), item)
