from pathlib import Path
from shutil import copy2, copytree

import pytest

from experiments.g6 import bank
from experiments.g6_candidates import intent_scores

INTENTS = ("seguir", "solo_registrar", "cerrar_resumen", "pedir_ficha", "pedir_pulso", "otra")


@pytest.fixture
def perfect_predictions() -> intent_scores.Predictions:
    return {
        turn_id: [any(item["tipo"] == intent for item in row["intencion"]) for intent in INTENTS]
        for turn_id, row in bank.labels("ACINS").items()
    }


def test_exact_multilabel_counts_both_requests(perfect_predictions) -> None:
    result = intent_scores.evaluate(perfect_predictions)
    assert perfect_predictions["I13.2"] == [True, True, False, False, False, False]
    assert result["intent_types"] == list(INTENTS)
    assert result["strict_exact"] == {"count": 122, "total": 122, "rate": 1.0}
    assert (result["micro"]["tp"], result["micro"]["fp"], result["micro"]["fn"]) == (42, 0, 0)
    assert [result["per_class"][name]["support"] for name in INTENTS] == [9, 9, 8, 2, 4, 10]
    assert result["by_expected_requests"]["2"] == {
        "turns": 1,
        "exact_turns": 1,
        "turns_with_predicted_requests": 1,
        "expected_requests": 2,
        "predicted_requests": 2,
        "correct_requests": 2,
        "false_requests": 0,
    }


def test_abstentions_deny_exactness_and_reduce_recall_on_positives(perfect_predictions) -> None:
    empty_with_abstention, empty_with_request, *_ = (
        turn_id for turn_id, verdicts in perfect_predictions.items() if not any(verdicts)
    )
    perfect_predictions[empty_with_abstention][2] = None
    perfect_predictions[empty_with_request][5] = True
    perfect_predictions["I13.2"][0] = None
    result = intent_scores.evaluate(perfect_predictions)

    assert result["strict_exact"]["count"] == 119
    assert result["coverage"]["questions"] == {"count": 730, "total": 732, "rate": 0.997268}
    assert result["coverage"]["complete_turns"]["count"] == 120
    assert result["micro"] == {
        "tp": 41,
        "fp": 1,
        "fn": 1,
        "support": 42,
        "positive_abstentions": 1,
        "negative_abstentions": 1,
        "precision": 0.97619,
        "recall": 0.97619,
        "f1": 0.97619,
    }
    assert result["per_class"]["seguir"]["positive_abstentions"] == 1
    assert result["per_class"]["cerrar_resumen"]["negative_abstentions"] == 1
    groups = result["by_expected_requests"]
    assert (groups["0"]["false_requests"], groups["0"]["turns_with_predicted_requests"]) == (1, 1)
    assert groups["0"]["exact_turns"] == 79
    assert groups["1"]["exact_turns"] == 40
    assert groups["2"]["exact_turns"] == 0
    assert groups["2"]["correct_requests"] == 1


def test_all_abstentions_are_not_an_empty_prediction(perfect_predictions) -> None:
    result = intent_scores.evaluate({turn_id: [None] * 6 for turn_id in perfect_predictions})
    assert result["strict_exact"]["count"] == 0
    assert result["coverage"]["questions"]["count"] == 0
    assert result["coverage"]["complete_turns"]["count"] == 0
    assert result["micro"]["positive_abstentions"] == 42
    assert result["micro"]["negative_abstentions"] == 690
    assert (result["micro"]["tp"], result["micro"]["fp"], result["micro"]["fn"]) == (0, 0, 42)


@pytest.mark.parametrize("bad_turn_id", ("I13.2", "not-a-turn"))
def test_unpaired_turns_rejected(perfect_predictions, bad_turn_id) -> None:
    if bad_turn_id in perfect_predictions:
        del perfect_predictions[bad_turn_id]
    else:
        perfect_predictions[bad_turn_id] = [False] * 6
    with pytest.raises(ValueError, match="frozen turn IDs"):
        intent_scores.evaluate(perfect_predictions)


@pytest.mark.parametrize(
    ("verdicts", "message"),
    (
        ([False] * 5, "one verdict per intent type"),
        ([False] * 7, "one verdict per intent type"),
        ((False,) * 6, "one verdict per intent type"),
        ([False] * 5 + [1], "verdicts must be bool or None"),
        ([False] * 5 + ["error"], "verdicts must be bool or None"),
        ({"error": "timeout"}, "one verdict per intent type"),
    ),
)
def test_invalid_verdicts_are_rejected(perfect_predictions, verdicts, message) -> None:
    perfect_predictions["I13.2"] = verdicts
    with pytest.raises(ValueError, match=message):
        intent_scores.evaluate(perfect_predictions)


@pytest.mark.parametrize("directory", ("inputs", "gold"))
def test_changed_frozen_files_are_rejected(
    perfect_predictions, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, directory: str
) -> None:
    copied_bank = tmp_path / "bank"
    copytree(bank.BANK, copied_bank)
    tampered = copied_bank / directory / "A.jsonl"
    tampered.write_bytes(tampered.read_bytes() + b"\n")
    monkeypatch.setattr(bank, "BANK", copied_bank)
    with pytest.raises(ValueError, match=f"file mismatch: {directory}/A.jsonl"):
        intent_scores.evaluate(perfect_predictions)


def test_rewritten_manifest_is_rejected(perfect_predictions, tmp_path, monkeypatch) -> None:
    copied_bank = tmp_path / "bank"
    copytree(bank.BANK, copied_bank)
    manifest = copied_bank / "targets.sha256.json"
    manifest.write_bytes(manifest.read_bytes() + b"\n")
    monkeypatch.setattr(bank, "BANK", copied_bank)
    with pytest.raises(ValueError, match="unexpected frozen manifest: targets.sha256.json"):
        intent_scores.evaluate(perfect_predictions)


@pytest.mark.parametrize(
    ("source", "message"),
    (
        ("g6/free_rules.py", "file mismatch: free_rules.py"),
        ("extraccion/politica.py", "file mismatch: extraccion/politica.py"),
    ),
)
def test_controls_reject_modified_rule_sources_before_prediction(
    perfect_predictions, tmp_path, monkeypatch, source, message
) -> None:
    experiments = bank.ROOT.parent
    for manifest, base in (("acquisition.sha256.json", bank.ROOT), ("sources.json", experiments)):
        original = bank.ROOT / manifest
        names = bank.decode(original.read_text(encoding="utf-8"))
        for file in (original, *(base / name for name in names)):
            copied = tmp_path / file.relative_to(experiments)
            copied.parent.mkdir(parents=True, exist_ok=True)
            copy2(file, copied)
    tampered = tmp_path / source
    tampered.write_bytes(tampered.read_bytes() + b"\n")

    def unexpected_predict(texts):
        raise AssertionError("prediction called before verifying its sources")

    monkeypatch.setattr(bank, "ROOT", tmp_path / "g6")
    monkeypatch.setattr(intent_scores, "_rule_predictions", unexpected_predict)
    with pytest.raises(ValueError, match=message):
        intent_scores.controls()
    assert intent_scores.evaluate(perfect_predictions)["strict_exact"]["count"] == 122


def test_controls_generate_all_predictions_before_reading_gold(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from experiments.g6 import free_rules

    expected_texts = list(bank.turns("ACINS").values())
    seen_texts = []
    extract = free_rules.extract_rules
    verify = bank.verify_files
    labels = bank.labels

    def observed_extract(text, context):
        assert context.turno == 1
        assert context.fecha_referencia.isoformat() == "2026-12-14"
        assert (context.hechos, context.referentes, context.alarmas) == ((), (), ())
        seen_texts.append(text)
        return extract(text, context)

    def observed_verify(manifest, base):
        if manifest.name in {"acquisition.sha256.json", "sources.json"}:
            assert seen_texts == []
        if manifest.name == "targets.sha256.json":
            assert seen_texts == expected_texts
        return verify(manifest, base)

    def observed_labels(cohort):
        assert seen_texts == expected_texts
        return labels(cohort)

    monkeypatch.setattr(free_rules, "extract_rules", observed_extract)
    monkeypatch.setattr(bank, "verify_files", observed_verify)
    monkeypatch.setattr(bank, "labels", observed_labels)
    controls = intent_scores.controls()
    assert seen_texts == expected_texts
    assert controls["always_empty"]["strict_exact"]["count"] == 81
    assert controls["always_empty"]["micro"]["f1"] == 0
    assert controls["free_rules"]["source_manifest_sha256"] == {
        "acquisition.sha256.json": "b28db2f40b26d47f7af0df4bda9ac2065b93a8eed6793140017eb6accdbf811f",
        "sources.json": "b3d57004a4e96f2cb0b4c643bd73d9bf4b8eee60b1439e5e50729ce4f5109a33",
    }
    assert controls["free_rules"]["strict_exact"]["count"] == 88
    assert controls["free_rules"]["micro"]["f1"] == 0.27451
    assert controls["free_rules"]["by_expected_requests"]["0"]["false_requests"] == 0
    assert controls["free_rules"]["by_expected_requests"]["2"]["correct_requests"] == 0
