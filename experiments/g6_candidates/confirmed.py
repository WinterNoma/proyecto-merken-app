"""Aggregate the R7 dialogue memory after replaying the 80 Spanish contrasts."""

import argparse
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

from experiments.g6 import bank, native
from experiments.g6_hf import capture, pair_scores, score

from . import acquire, protocol, trace
from .report import _control_source

MODELS = (*capture.CANDIDATES, *protocol.ORIGINALS, *protocol.CHAT)
COHORTS = ("third_party_affirmation", "third_party_only")
TEXT_ACTIONS = ("resumen", "borrador")
RECOVERY = (
    "expected_own_polarity_recovered",
    "expected_own_unconfirmed",
    "no_own_expected_or_confirmed",
    "other_incorrect_own_polarity",
)
type FieldError = tuple[str, str]


@dataclass(frozen=True)
class Observation:
    facts: Counter[pair_scores.FactKey]
    text_action: str | None
    contradiction_slots: int


def _reference_trace(
    name: str, folder: Path, raw: Path, digest: str
) -> tuple[dict, list[dict], list[dict]]:
    header, rows = score._read_capture(raw, digest, name)
    samples = capture.inputs(folder / capture.INPUTS)
    requests = capture.requests(samples, header["spec"]["template"])
    for row, request in zip(rows, requests, strict=True):
        if row["id"] != request["id"] or row["input_sha256"] != protocol.fingerprint(request):
            raise ValueError("wrong input, order or response ID")
    trace._generation_times(name, acquire.FROZEN, rows)
    return header, samples, rows


def _observe(source: dict, row: dict | None = None) -> Observation:
    episode = score._episode()
    turn = episode.step(
        source["id"], source["text"], predict=None if row is None else lambda *_: row
    )
    if row is not None and turn.trace.response is None:
        raise ValueError("missing model step")
    result = turn.result
    action = result.accion.id
    return Observation(
        Counter((h.campo.value, h.sujeto.value, h.polaridad.value) for h in turn.confirmed),
        action if action in TEXT_ACTIONS and (result.texto or "").strip() else None,
        len(episode.memory.dialogo.contradicciones),
    )


def _own_certain(expected: Counter[pair_scores.FactKey]) -> Counter[pair_scores.FactKey]:
    return Counter(
        {key: n for key, n in expected.items() if key[1] == "yo" and key[2] in ("afirma", "niega")}
    )


def _third_party_only(result: pair_scores.Result) -> dict[str, int]:
    if result.expected.total() != 1:
        return {}
    ((field, subject, _),) = result.expected
    if subject != "otra_persona":
        return {}
    return {field: result.observed[field, "yo", "afirma"] + result.observed[field, "yo", "niega"]}


def _field(facts: Counter[pair_scores.FactKey], field: str) -> Counter[pair_scores.FactKey]:
    return Counter({key: n for key, n in facts.items() if key[0] == field})


def _third_party_affirmation(result: pair_scores.Result) -> dict[str, int]:
    counts = {}
    for field in {key[0] for key in result.expected}:
        findings = pair_scores._other_only(
            [pair_scores.Result(_field(result.expected, field), result.observed, False)]
        )
        if findings["cases"]:
            counts[field] = findings["false_self_affirmations"]
    return counts


def _attribution_counts() -> Counter[str]:
    fields = ["eligible_turns", "erroneous_turns", "erroneous_facts"]
    for action in TEXT_ACTIONS:
        fields.extend((f"{action}_with_text", f"{action}_with_text_on_error"))
    return Counter(dict.fromkeys(fields, 0))


def _arm(
    cases: dict[str, pair_scores.Case], observations: dict[str, Observation]
) -> tuple[dict, dict[str, set[FieldError]]]:
    metrics = {key: _attribution_counts() for key in COHORTS}
    errors: dict[str, set[FieldError]] = {key: set() for key in COHORTS}
    matches = []
    for key, case in cases.items():
        observation = observations[key]
        result = pair_scores.Result(case.expected, observation.facts, False)
        matches.append(pair_scores.Result(_own_certain(result.expected), result.observed, False))
        counts = (_third_party_affirmation(result), _third_party_only(result))
        for cohort, fields in zip(COHORTS, counts, strict=True):
            if not fields:
                continue
            count = sum(fields.values())
            totals = metrics[cohort]
            totals["eligible_turns"] += 1
            totals["erroneous_turns"] += bool(count)
            totals["erroneous_facts"] += count
            errors[cohort].update((key, field) for field, number in fields.items() if number)
            if action := observation.text_action:
                totals[f"{action}_with_text"] += 1
                totals[f"{action}_with_text_on_error"] += bool(count)
    slots = [value.contradiction_slots for value in observations.values()]
    overall = pair_scores._summary(matches)
    overall["empty_memory"] = overall.pop("abstentions")
    del overall["failures"]
    return {
        "overall": overall,
        "attribution": metrics,
        "dialogue_contradictions": {"turns": sum(bool(n) for n in slots), "slots": sum(slots)},
    }, errors


def _recovery(
    cases: dict[str, pair_scores.Case],
    combined: dict[str, Observation],
    disappeared: set[FieldError],
) -> dict[str, int]:
    counts = dict.fromkeys(RECOVERY, 0)
    for key, field in disappeared:
        expected = _field(_own_certain(cases[key].expected), field)
        observed = _field(combined[key].facts, field)
        if not observed:
            status = "expected_own_unconfirmed" if expected else "no_own_expected_or_confirmed"
        elif observed == expected:
            status = "expected_own_polarity_recovered"
        else:
            status = "other_incorrect_own_polarity"
        counts[status] += 1
    return counts


def _compare(
    cases: dict[str, pair_scores.Case],
    rules: dict[str, Observation],
    combined: dict[str, Observation],
) -> dict:
    baseline, before = _arm(cases, rules)
    hybrid, after = _arm(cases, combined)
    changes = {}
    for cohort in COHORTS:
        previous = {key for key, _ in before[cohort]}
        current = {key for key, _ in after[cohort]}
        changes[cohort] = {
            "appeared": len(current - previous),
            "persisted": len(current & previous),
            "disappeared": len(previous - current),
            "disappeared_by_field": _recovery(cases, combined, before[cohort] - after[cohort]),
        }
    return {
        "cases": len(cases),
        "expected_confirmed_facts": baseline["overall"]["tp"] + baseline["overall"]["fn"],
        "rules": baseline,
        "combined": hybrid,
        "attribution_changes": changes,
    }


def evaluate(name: str, engine: str, folder: Path, raw: Path, digest: str) -> dict:
    if name not in MODELS or (name in capture.CANDIDATES and engine != acquire.FROZEN):
        raise ValueError("incompatible dialogue model and engine")
    if name not in capture.CANDIDATES:
        acquire.check_engine(name, engine)
    sources = _control_source()
    if name in capture.CANDIDATES:
        header, samples, rows = _reference_trace(name, folder, raw, digest)
    else:
        header, samples, _, rows = trace.checked(name, engine, folder, raw, digest)
    rules = {source["id"]: _observe(source) for source in samples}
    combined = {
        source["id"]: _observe(source, row) for source, row in zip(samples, rows, strict=True)
    }
    cases, _ = pair_scores._bank(folder)
    if {key: case.text for key, case in cases.items()} != {
        row["id"]: row["text"] for row in samples
    }:
        raise ValueError("unaligned dialogue cases")
    return {
        "name": name,
        "engine": engine,
        "reference_day": score.REFERENCE_DAY.isoformat(),
        "capture_sha256": digest,
        "capture_spec_sha256": bank.digest(bank.encoded(header["spec"]).encode("utf-8")),
        "sources_sha256": sources,
        "inputs_sha256": capture.INPUT_SHA256,
        "targets_sha256": pair_scores.FROZEN_SHA256[pair_scores.LABELS],
        **_compare(cases, rules, combined),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=MODELS)
    parser.add_argument("--engine", required=True, choices=(acquire.FROZEN, acquire.EXTENDED))
    parser.add_argument("--bank", required=True, type=Path)
    parser.add_argument("--raw", required=True, type=Path)
    parser.add_argument("--sha256", required=True)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    native.store_report(
        evaluate(args.name, args.engine, args.bank, args.raw, args.sha256), args.out
    )


if __name__ == "__main__":
    main()
