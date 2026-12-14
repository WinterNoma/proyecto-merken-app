import pytest

from experiments.g6 import bank, native

from . import acquire, dialogue_score


def test_frozen_reference_reproduces_all_dialogue_metrics_and_timing_convention():
    name = "qwen3-06b-q4"
    base = bank.ROOT / "results"
    _, rows = native.open_records(base / "raw", name)
    entries = bank.index(bank.read_lines(base / f"decisions/{name}.jsonl"))
    expected = bank.decode((base / f"metrics/{name}.json").read_text(encoding="utf8"))
    expected.pop("starts")
    for section in (expected["time"], *expected["by_trajectory"].values()):
        section["visible_interval_tokens_s_proxy"] = section.pop("decode_tokens_s")
    actual = dialogue_score._metrics(name, acquire.FROZEN, rows, entries)
    assert actual == expected


def test_wrong_projection_or_different_reference_never_reaches_scoring(tmp_path, monkeypatch):
    bad = tmp_path / "other.jsonl"
    bad.write_bytes(b"{}\n")
    monkeypatch.setattr(dialogue_score.dialogue, "read_capture", lambda *_: ({}, []))
    with pytest.raises(ValueError, match="projection hash"):
        dialogue_score.evaluate("lfm3", acquire.EXTENDED, bad, "raw", bad, "wrong digest")
    monkeypatch.setattr(dialogue_score, "CONTROLS", bad)
    with pytest.raises(ValueError, match="controls or summary audit"):
        dialogue_score._metrics("lfm3", acquire.EXTENDED, [], {})
