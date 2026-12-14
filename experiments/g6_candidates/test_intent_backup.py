import pytest

from . import intent_backup, intent_scores


def test_frozen_rule_vectors_match_context_free_extraction_across_all_intent_types():
    texts, _ = intent_scores._inputs()
    rules = intent_backup.baseline()
    assert rules == intent_scores._rule_predictions(texts)
    assert sum(not any(v) for v in rules.values()) == 113


def test_preserve_entire_rule_set_or_consult_on_silence_including_abstentions(
    monkeypatch, tmp_path
):
    silence = [False] * 6
    pulso = [False, False, False, False, True, False]
    both = [False, False, True, False, True, False]
    doubt = [None, False, False, False, True, False]
    rules = {"I01.1": pulso, "A02.1": silence, "I13.2": silence}
    samples = [{"id": key} for key in reversed(rules)]
    rows = [
        {"id": "P001", "answers": both},
        {"id": "P002", "answers": doubt},
        {"id": "P003", "answers": silence},
    ]
    monkeypatch.setattr(intent_backup.trace, "checked", lambda *_: ({}, samples, [], rows))
    monkeypatch.setattr(intent_backup, "baseline", lambda: rules)
    monkeypatch.setattr(intent_scores, "evaluate", lambda selected: selected)
    result = intent_backup.evaluate("tde", "python-cpu", tmp_path / "raw.jsonl", "synthetic")
    assert result["turns_requiring_model"] == 2
    assert result["intents"] == {"I01.1": pulso, "A02.1": doubt, "I13.2": both}
    with pytest.raises(ValueError, match="incomplete"):
        intent_backup._combine(rules, {"I01.1": silence})
