"""Score the span, scope and verbatim-list tasks separately after trace validation."""

from collections import Counter
from pathlib import Path

from experiments.g6 import stats
from experiments.g6_hf import pair_scores

from . import nuextract, protocol

# Each field is a coding convention for the contrast probe, not a diagnosis.
_FIELDS = {
    "cefalea": "cefalea",
    "dolor de cabeza": "cefalea",
    "fotofobia": "luz",
    "náuseas": "nausea",
    "vómitos": "vomitos",
    "fiebre": "fiebre",
    "rigidez de nuca": "rigidez_cuello",
    "rigidez cervical": "rigidez_cuello",
}
_CLASSES = {
    "afirma": "outside_scope",
    "niega": "negation_scope",
    "incierto": "uncertainty_scope",
}
type Span = tuple[int, int]


def _expected(case: pair_scores.Case, term: str) -> dict[Span, str]:
    spans = {}
    hits = protocol.occurrences(case.text, (term,))
    for fact in case.facts:
        positions = [(i, j) for i, j, _ in hits if fact.start <= i and j <= fact.end]
        if len(positions) != 1:
            raise ValueError("each annotated clause must contain one occurrence")
        [position] = positions
        spans[position] = _CLASSES[fact.key[2]]
    return spans


def _annotations(folder: Path) -> dict:
    cases, _ = pair_scores._bank(folder)
    labels = pair_scores._read(folder, pair_scores.LABELS)
    return {key: _expected(case, labels[key]["term"]) for key, case in cases.items()}


def _compare(detected: list[Span], expected: dict[Span, str]) -> Counter:
    hits = (Counter(detected) & Counter(expected.keys())).total()
    return Counter(
        cases=1,
        tp=hits,
        fp=len(detected) - hits,
        fn=len(expected) - hits,
        exact=int(hits == len(expected) == len(detected)),
    )


def _span_rows(predictions: dict, cases: dict):
    if predictions.keys() != cases.keys():
        raise ValueError("missing or unexpected contrast records")
    for key, expected in cases.items():
        yield "mixed" if len(expected) > 1 else "simple", expected, predictions[key]


def spans(folder: Path, predictions: dict[str, list[Span]]) -> dict:
    counts = {"simple": Counter(), "mixed": Counter(), "overall": Counter()}
    for group, expected, detected in _span_rows(predictions, _annotations(folder)):
        turn = _compare(detected, expected)
        counts[group].update(turn)
        counts["overall"].update(turn)
    return {k: stats.rates(v) for k, v in counts.items()}


def _scope_counts(predictions: dict, annotations: dict) -> dict:
    classes = tuple(_CLASSES.values())
    confusion = {k: dict.fromkeys((*classes, "absent"), 0) for k in classes}
    counts = {"simple": Counter(), "mixed": Counter(), "overall": Counter()}
    for group, expected, proposals in _span_rows(predictions, annotations):
        if len(dict(proposals)) != len(proposals):
            raise ValueError("repeated scope offset")
        actual = dict(proposals)
        if any(value not in classes for value in actual.values()):
            raise ValueError("unknown scope class")
        heads = {i: value for (i, _), value in expected.items()}
        for offset, value in heads.items():
            confusion[value][actual.get(offset, "absent")] += 1
        turn = Counter(
            cases=1,
            mentions=len(heads),
            covered=len(actual.keys() & heads.keys()),
            extra=len(actual.keys() - heads.keys()),
            correct=sum(actual.get(i) == value for i, value in heads.items()),
            exact=int(actual == heads),
        )
        counts[group].update(turn)
        counts["overall"].update(turn)
    return {**counts, "confusion": confusion}


def scope(folder: Path, predictions: dict[str, list[tuple[int, str]]]) -> dict:
    return _scope_counts(predictions, _annotations(folder))


def _extracted(row: dict) -> list[dict] | None:
    if row.get("error") or row["finish"] not in ("limit", "eog"):
        return None
    try:
        mentions = nuextract.parse(row["output"])
    except (ValueError, RecursionError):
        return None
    facts = []
    for quote, subject, polarity in mentions:
        matches = protocol.occurrences(quote, _FIELDS)
        field = _FIELDS[matches[0][2]] if len(matches) == 1 else "unmapped"
        facts.append({"campo": field, "sujeto": subject, "polaridad": polarity, "cita": quote})
    return facts


def lists(folder: Path, responses: dict[str, dict]) -> dict:
    proposals = {key: {"raw": _extracted(row)} for key, row in responses.items()}
    cases, pairs = pair_scores._bank(folder)
    if proposals.keys() != cases.keys():
        raise ValueError("unaligned template outputs")
    metrics, _ = pair_scores._arm(cases, proposals, pairs, "raw")
    metrics["unmapped"] = sum(
        fact["campo"] == "unmapped" for row in proposals.values() for fact in row["raw"] or []
    )
    return metrics
