"""Recompute the frozen evaluation from portable decisions and raw responses."""

import argparse
import json
from collections import Counter
from pathlib import Path

from .alerts import score_alerts
from .bank import BANK, ROOT, decode, episodes, index, labels, read_lines, turns, verify_files
from .matching import CITATION_FIELDS, contains_whole_quote
from .native import open_records, response_id, store_report
from .stats import extraction, latency, paired, summarize

type Rows = dict[str, dict]
COHORTS = {"es": "NSIAC", "en": "E"}


def _cohort(data: Rows, batches: str) -> Rows:
    return {key: row for key, row in data.items() if key[0] in batches}


def _has_evidence(claim: dict, fact: dict) -> bool:
    if claim["campo"] != fact["campo"] or claim["polaridad"] != fact["polaridad"]:
        return False
    if claim["campo"] in CITATION_FIELDS:
        source = fact.get("spoken")
        return (source is None or claim["cita"] in source) and contains_whole_quote(
            claim["cita"], fact["cita"]
        )
    return fact.get("valor") == claim.get("valor")


def _withdrawals(key: str, verdicts: dict, available: set[str]) -> frozenset[str]:
    if "withdrawn_turns" not in verdicts:
        return frozenset()
    keys = verdicts.pop("withdrawn_turns")
    if not isinstance(keys, list) or not keys or not all(isinstance(k, str) for k in keys):
        raise ValueError(f"invalid withdrawal at {key}")
    sources = frozenset(keys)
    if len(sources) != len(keys) or not sources.issubset(available):
        raise ValueError(f"expected earlier self-report in this episode at {key}")
    return sources


def with_summary_audit(reference: Rows, review: Rows, texts: dict[str, str]) -> Rows:
    """Only the summary diagnostic uses this independent, post-capture judgement."""
    result = {}
    seen = set()
    own_turns: set[str] = set()
    for key, row in reference.items():
        if key.endswith(".1"):
            seen.clear()
            own_turns.clear()
        current = {
            f["campo"]
            for f in row["hechos"]
            if f["campo"] in CITATION_FIELDS and f["sujeto"] == "yo"
        }
        verdicts = dict(review.get(key, {}))
        withdrawn = _withdrawals(key, verdicts, own_turns)
        own_turns.difference_update(withdrawn)
        if any(f["sujeto"] == "yo" for f in row["hechos"]):
            own_turns.add(key)
        if current.intersection(seen) != verdicts.keys():
            raise ValueError(f"missing or unexpected audit for {key}")
        if set(verdicts.values()) - {"replaces", "still_uncertain", "coexists"}:
            raise ValueError(f"invalid resolution: {key}")
        for fact in row["hechos"]:
            if (
                fact["sujeto"] == "yo"
                and verdicts.get(fact["campo"]) == "still_uncertain"
                and fact["polaridad"] != "incierto"
            ):
                raise ValueError(f"uncertainty disagrees with evidence: {key}")
        result[key] = {
            **row,
            "summary_audit": verdicts,
            "withdrawn_turns": withdrawn,
            "spoken": texts[key],
        }
        seen.update(current)
    if review.keys() - reference.keys():
        raise ValueError("unrelated revision")
    return result


def summary_evidence(reference: Rows, decisions: Rows) -> dict:
    """Check the fields handed to the renderer, invalidating earlier values on explicit corrections."""
    counts = Counter(
        dict.fromkeys(
            (
                "turns",
                "claims",
                "without_self_support",
                "other_only",
                "stale_after_correction",
                "without_current_support",
            ),
            0,
        )
    )
    incidents = {}
    history = []
    current = []
    for key, target in reference.items():
        if key.endswith(".1"):
            history = []
            current = []
        verdicts = target.get("summary_audit", {})
        current = [
            f
            for f in current
            if f["source_turn"] not in target.get("withdrawn_turns", ())
            and verdicts.get(f["campo"]) not in {"replaces", "still_uncertain"}
        ]
        for original in target["hechos"]:
            item = {**original, "spoken": target.get("spoken"), "source_turn": key}
            history.append(item)
            if item["sujeto"] != "yo":
                continue
            if item.get("tipo") == "rectifica":
                current = [f for f in current if f["campo"] != item["campo"]]
            if item["polaridad"] != "incierto":
                current.append(item)
        result = decisions[key]
        if result["action"] not in ("resumen", "borrador"):
            continue
        if not result.get("summary"):
            raise ValueError(f"missing rendered response: {key}")
        counts["turns"] += 1
        for claim in result["confirmed"]:
            counts["claims"] += 1
            if claim["sujeto"] == "yo" and any(_has_evidence(claim, f) for f in current):
                continue
            counts["without_current_support"] += 1
            incidents.setdefault(key, []).append(claim["campo"])
            scope = {f["sujeto"] for f in history if _has_evidence(claim, f)}
            if "yo" in scope and claim["sujeto"] == "yo":
                counts["stale_after_correction"] += 1
            else:
                counts["without_self_support"] += 1
                counts["other_only"] += scope == {"otra_persona"}
    return {**counts, "incidents": incidents}


def policy(reference: Rows, decisions: Rows, baseline: Rows | None) -> dict:
    result = score_alerts(reference, decisions, baseline)
    result["summaries"] = summary_evidence(reference, decisions)
    result["calls"] = sum(row["called"] for row in decisions.values())
    result["failures"] = dict(
        Counter(row["error"] for row in decisions.values() if row.get("error"))
    )
    return result


def stages(texts: dict[str, str], gold: Rows, rows: Rows) -> tuple[Rows, Rows]:
    raw = extraction(texts, gold, {k: row["raw"] for k, row in rows.items()})
    admitted = extraction(texts, gold, {k: row["admitted"] for k, row in rows.items()})
    return raw, admitted


def _comparison(cases: list[dict], actual: Rows, baseline: Rows) -> dict:
    return {
        batch: paired(cases, actual, baseline, batch=batch, metric=metric)
        for batch, metric in (("N", "facts"), ("I", "intents"))
    }


def _summary(scores: Rows, batches: str) -> dict:
    stats = summarize(_cohort(scores, batches))
    grouped = {}
    for name in batches:
        batch = summarize(_cohort(scores, name))
        grouped[name] = {
            k: batch[k]
            for k in (
                "turns",
                "facts",
                "intents",
                "unsupported",
                "subject_errors",
                "polarity_errors",
            )
        }
    return {**stats, "batches": grouped}


def report(
    entries: Rows, reference: Rows, scores: tuple[Rows, Rows], controls: Rows | None
) -> dict:
    totals = {}
    raw, admitted = scores
    for name, batches in COHORTS.items():
        targets = _cohort(reference, batches)
        baseline = None if controls is None else {k: controls[k]["rules"] for k in targets}
        modes = ("rules", "annotated") if controls is None else ("fixed", "own", "backup")
        totals[name] = {
            "raw": _summary(raw, batches),
            "admitted": _summary(admitted, batches),
            **{
                mode: policy(targets, {k: entries[k][mode] for k in targets}, baseline)
                for mode in modes
            },
            "json": sum(entries[k]["json"] for k in targets),
            "schema": sum(entries[k]["schema"] for k in targets),
        }
    return totals


def align(rows: list[dict], projected: Rows, targets: Rows) -> dict:
    if projected.keys() != targets.keys():
        raise ValueError("missing turn")
    outputs = {(row["id"], row["input_sha256"]): row for row in rows}
    if len(outputs) != len(rows):
        raise ValueError("duplicate responses")
    used = set()
    arms = {"fixed": [], "own": [], "backup": []}
    for key, entry in projected.items():
        for arm in ("fixed", "own", "backup"):
            trace = entry[arm]
            if not trace["called"]:
                if arm != "backup":
                    raise ValueError(f"missing unconditional request: {key}")
                continue
            address = key, trace["input_sha256"]
            response = outputs[address]
            if trace["response_sha256"] != response_id(response):
                raise ValueError(f"different response for {key} in {arm}")
            arms[arm].append(response)
            used.add(address)
            if arm != "fixed":
                continue
            usable = not response.get("error") and response["finish"] in ("eog", "limit")
            if not usable and entry["admitted"] is not None:
                raise ValueError(f"invalid response admitted: {key}")
            entry["raw"] = json.loads(response["output"]) if usable and entry["schema"] else None
    if used != outputs.keys():
        raise ValueError("unmatched physical calls")
    return arms


def score_model(name, raw, projected, controls, control_scores, reference):
    starts, rows = open_records(raw, name)
    entries = index(read_lines(projected / f"{name}.jsonl"))
    arms = align(rows, entries, reference)
    scores = stages(turns(), reference, entries)
    groups = episodes()
    paired_results = {
        label: _comparison(groups, arm, baseline)
        for label, arm, baseline in zip(("raw", "admitted"), scores, control_scores, strict=True)
    }
    return {
        "starts": starts,
        "time": latency(rows),
        "by_trajectory": {
            arm: latency(items) if items else {"attempts": 0} for arm, items in arms.items()
        },
        **report(entries, reference, scores, controls),
        "paired": paired_results,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--raw", type=Path, required=True)
    parser.add_argument("--projected", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("names", nargs="*")
    args = parser.parse_args()
    verify_files(BANK / "targets.sha256.json", BANK)
    verify_files(BANK / "inputs.sha256.json", BANK)
    controls = index(read_lines(args.projected / "controls.jsonl"))
    review = decode((ROOT / "summary_audit.json").read_text(encoding="utf-8"))
    reference = with_summary_audit(labels(), review, turns())
    control_scores = stages(turns(), reference, controls)
    store_report(report(controls, reference, control_scores, None), args.out / "controls.json")
    binary = open_records(args.raw, "rules")[0][0]["binary"]
    for name in args.names:
        result = score_model(name, args.raw, args.projected, controls, control_scores, reference)
        if any(start["binary"] != binary for start in result["starts"]):
            raise ValueError("inconsistent desktop executable")
        store_report(result, args.out / f"{name}.json")


if __name__ == "__main__":
    main()
