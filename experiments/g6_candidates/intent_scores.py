"""Score independent intent verdicts against the frozen Spanish G6 annotations."""

from collections import Counter
from collections.abc import Iterable
from datetime import date
from statistics import mean

from experiments.g6 import bank
from experiments.g6.stats import rates

from .protocol import verify_manifest as _verify_manifest

COHORT = "ACINS"
TURN_COUNT = 122
INTENT_TYPES = ("seguir", "solo_registrar", "cerrar_resumen", "pedir_ficha", "pedir_pulso", "otra")
MANIFESTS = {
    "inputs": "7295943d4a8cca41d36de948b719ef745f860b60304e43b92eeeb796ce5b952f",
    "targets": "fe8ab35f93aca6234da973b8f4cc4703f24cee2470cf7f3340943bcd3c0cb92b",
}
RULE_MANIFESTS = {
    "acquisition.sha256.json": "b28db2f40b26d47f7af0df4bda9ac2065b93a8eed6793140017eb6accdbf811f",
    "sources.json": "b3d57004a4e96f2cb0b4c643bd73d9bf4b8eee60b1439e5e50729ce4f5109a33",
}
REFERENCE_DAY = date(2026, 12, 14)

type Verdict = bool | None
type Predictions = dict[str, list[Verdict]]
type Turn = tuple[list[bool], list[Verdict]]


def _inputs() -> tuple[dict[str, str], str]:
    checksum = _verify_manifest(bank.BANK / "inputs.sha256.json", MANIFESTS["inputs"])
    texts = bank.turns(COHORT)
    if len(texts) != TURN_COUNT:
        raise ValueError(f"expected {TURN_COUNT} distinct intent turns")
    return texts, checksum


def _validate_predictions(predictions: Predictions, texts: dict[str, str]) -> None:
    if not isinstance(predictions, dict) or predictions.keys() != texts.keys():
        raise ValueError("predictions must cover precisely the frozen turn IDs")
    for turn_id, answers in predictions.items():
        if not isinstance(answers, list) or len(answers) != len(INTENT_TYPES):
            raise ValueError(f"{turn_id}: expected one verdict per intent type")
        if any(answer is not None and type(answer) is not bool for answer in answers):
            raise ValueError(f"{turn_id}: verdicts must be bool or None")


def _intent_vector(intents: list[dict]) -> list[bool]:
    requested = {intent["tipo"] for intent in intents}
    if requested.difference(INTENT_TYPES):
        raise ValueError("unknown intent type")
    return [intent in requested for intent in INTENT_TYPES]


def _targets() -> tuple[dict[str, list[bool]], str]:
    checksum = _verify_manifest(bank.BANK / "targets.sha256.json", MANIFESTS["targets"])
    return {
        turn_id: _intent_vector(entry["intencion"])
        for turn_id, entry in bank.labels(COHORT).items()
    }, checksum


def _counts(answers: Iterable[tuple[bool, Verdict]]) -> Counter[str]:
    outcomes = Counter(answers)
    positive_abstentions = outcomes[True, None]
    negative_decisions = outcomes[True, False]
    true_positives = outcomes[True, True]
    return Counter(
        tp=true_positives,
        fp=outcomes[False, True],
        fn=negative_decisions + positive_abstentions,
        support=true_positives + negative_decisions + positive_abstentions,
        positive_abstentions=positive_abstentions,
        negative_abstentions=outcomes[False, None],
    )


def _macro(per_class: dict[str, dict]) -> dict:
    scored = [intent for intent, result in per_class.items() if result["f1"] is not None]
    f1_values = []
    for intent in scored:
        result = per_class[intent]
        twice_tp = 2 * result["tp"]
        f1_values.append(twice_tp / (twice_tp + result["fp"] + result["fn"]))
    return {
        "f1": round(mean(f1_values), 6) if scored else None,
        "classes_included": len(scored),
        "classes_without_support": [
            intent for intent, result in per_class.items() if not result["support"]
        ],
        "classes_without_gold_or_positive_verdicts": [
            intent for intent in INTENT_TYPES if intent not in scored
        ],
    }


def _fraction(numerator: int, denominator: int) -> dict:
    return {
        "count": numerator,
        "total": denominator,
        "rate": round(numerator / denominator, 6) if denominator else None,
    }


def _group(rows: list[Turn]) -> dict:
    counts = _counts(
        pair for expected, actual in rows for pair in zip(expected, actual, strict=True)
    )
    return {
        "turns": len(rows),
        "exact_turns": sum(expected == actual for expected, actual in rows),
        "turns_with_predicted_requests": sum(
            any(answer is True for answer in actual) for _, actual in rows
        ),
        "expected_requests": counts["support"],
        "predicted_requests": counts["tp"] + counts["fp"],
        "correct_requests": counts["tp"],
        "false_requests": counts["fp"],
    }


def _score(
    predictions: Predictions, targets: dict[str, list[bool]], checksums: dict[str, str]
) -> dict:
    rows = [(expected, predictions[turn_id]) for turn_id, expected in targets.items()]
    class_counts = {
        intent: _counts((expected[index], actual[index]) for expected, actual in rows)
        for index, intent in enumerate(INTENT_TYPES)
    }
    micro = Counter()
    for counts in class_counts.values():
        micro.update(counts)
    per_class = {intent: rates(counts) for intent, counts in class_counts.items()}
    question_count = len(rows) * len(INTENT_TYPES)
    answered = question_count - micro["positive_abstentions"] - micro["negative_abstentions"]
    return {
        "bank": {"cohort": COHORT, "manifest_sha256": checksums},
        "intent_types": list(INTENT_TYPES),
        "coverage": {
            "questions": _fraction(answered, question_count),
            "complete_turns": _fraction(sum(None not in actual for _, actual in rows), len(rows)),
        },
        "strict_exact": _fraction(sum(expected == actual for expected, actual in rows), len(rows)),
        "micro": rates(micro),
        "per_class": per_class,
        "macro": _macro(per_class),
        "by_expected_requests": {
            str(cardinality): _group([row for row in rows if sum(row[0]) == cardinality])
            for cardinality in range(3)
        },
    }


def evaluate(predictions: Predictions) -> dict:
    """Score captured verdicts. Reserve None for abstention and report inference errors separately."""
    texts, input_sha = _inputs()
    _validate_predictions(predictions, texts)
    targets, target_sha = _targets()
    return _score(predictions, targets, {"inputs": input_sha, "targets": target_sha})


def _rule_predictions(texts: dict[str, str]) -> Predictions:
    from experiments.extraccion.politica import ContextoReglas
    from experiments.g6.free_rules import extract_rules

    context = ContextoReglas(
        turno=1, fecha_referencia=REFERENCE_DAY, hechos=(), referentes=(), alarmas=()
    )
    predictions = {}
    for turn_id, text in texts.items():
        output = extract_rules(text, context).extraccion_json
        if output is None:
            raise ValueError(f"{turn_id}: free_rules extraction missing")
        predictions[turn_id] = _intent_vector(bank.decode(output)["intencion"])
    return predictions


def controls() -> dict:
    """Materialize both controls from the inputs before loading the gold annotations."""
    texts, input_sha = _inputs()
    rule_sources = {
        filename: _verify_manifest(bank.ROOT / filename, RULE_MANIFESTS[filename], base=base)
        for filename, base in (
            ("acquisition.sha256.json", bank.ROOT),
            ("sources.json", bank.ROOT.parent),
        )
    }
    predictions = {
        "always_empty": {turn_id: [False] * len(INTENT_TYPES) for turn_id in texts},
        "free_rules": _rule_predictions(texts),
    }
    targets, target_sha = _targets()
    checksums = {"inputs": input_sha, "targets": target_sha}
    results = {name: _score(verdicts, targets, checksums) for name, verdicts in predictions.items()}
    results["free_rules"]["source_manifest_sha256"] = rule_sources
    return results
