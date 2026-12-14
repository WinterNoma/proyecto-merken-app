"""Transfer check on synthetic Spanish turns, independent of the original session labels."""

import argparse
import re
from collections import Counter
from pathlib import Path

from experiments.g6 import bank, native, stats
from experiments.g6_hf import intake, score

from . import confirmed, intake_probe, vulkan_dialogue_score
from . import vulkan_activity as pdh
from .report import _control_source

TARGETS = "6f30bcdea99b390d8fa953ac1f45e8ae3f800067f9872d4d6171d60e6dbecfc8"
PROBE = intake_probe.INPUT_SHA256
FOCUS = {
    "edad_anos": re.compile(r"\b(?:años?|edad)\b", re.I),
    "cefalea": re.compile(r"\b(?:cabeza|cefaleas?|migrañas?)\b", re.I),
}


def select(folder: Path) -> tuple[list[dict], dict]:
    original = intake._read(
        folder / intake.INPUTS,
        {"id", "group", "transcript"},
        expected_sha256=intake.FROZEN_SHA256[intake.INPUTS],
    )
    if len({record["group"] for record in original.values()}) != intake.SESSION_COUNT:
        raise ValueError("expected independent Scribeski groups")
    samples, source = [], {}
    for group, record in enumerate(original.values(), 1):
        intake._turn_count(record["transcript"])
        for turn in record["transcript"]:
            if turn["speaker"] != "CLIENT":
                continue
            matches = [field for field, pattern in FOCUS.items() if pattern.search(turn["text"])]
            if not matches:
                continue
            (field,) = matches
            key = f"T{len(samples) + 1:03}"
            samples.append({"id": key, "text": turn["text"]})
            source[key] = (group, field)
    expected = "".join(bank.encoded(item) + "\n" for item in samples)
    if bank.digest(expected.encode("utf8")) != PROBE:
        raise ValueError("unexpected selection of client inputs")
    return samples, source


def _targets(path: Path, source: dict) -> dict:
    payload = path.read_bytes()
    if bank.digest(payload) != TARGETS:
        raise ValueError("changed turn annotation")
    result = bank.index([bank.decode(line) for line in payload.decode("utf8").split("\n") if line])
    if list(result) != list(source):
        raise ValueError("different annotation order")
    for key, target in result.items():
        if (
            source[key] != (target["group"], target["field"])
            or target["status"] not in ("context", "scorable")
            or (target["status"] == "context" and target["facts"])
            or type(target["agreed"]) is not bool
            or any(
                person not in ("yo", "otra_persona")
                or polarity not in ("afirma", "niega", "incierto")
                for person, polarity in target["facts"]
            )
        ):
            raise ValueError("invalid group, field or annotation")
    return result


def _predictions(samples: list[dict], rows: list[dict]) -> dict:
    predictions = {}
    for sample, row in zip(samples, rows, strict=True):
        if row["id"] != sample["id"]:
            raise ValueError("different response order")
        layers, _ = score.replay_one(sample, row)
        arms = {}
        for label in ("rules", "raw", "admitted"):
            facts = layers[label]
            arms[label] = (
                None
                if facts is None
                else Counter((fact["campo"], fact["sujeto"], fact["polaridad"]) for fact in facts)
            )
        arms["rules_memory"] = confirmed._observe(sample).facts
        arms["combined_memory"] = confirmed._observe(sample, row).facts
        predictions[sample["id"]] = arms
    return predictions


def _measure(targets: list[dict], predictions: dict, arm: str) -> dict:
    own_only = arm in ("rules_memory", "combined_memory")
    counts = Counter(
        dict.fromkeys(
            (
                "tp",
                "fp",
                "fn",
                "exact",
                "failures",
                "empty_reference",
                "empty_prediction",
                "spurious_turns",
                "other_only",
                "wrong_self",
                "cases",
            ),
            0,
        )
    )
    groups, affected = set(), set()
    for row in targets:
        field = row["field"]
        group = row["group"]
        groups.add(group)
        counts["cases"] += 1
        all_facts = Counter((field, who, polarity) for who, polarity in row["facts"])
        expected = confirmed._own_certain(all_facts) if own_only else all_facts
        selection = predictions[row["id"]][arm]
        proposed = confirmed._field(selection or Counter(), field)
        if own_only:
            proposed = confirmed._own_certain(proposed)
        counts["tp"] += (proposed & expected).total()
        counts["fp"] += (proposed - expected).total()
        counts["fn"] += (expected - proposed).total()
        counts["failures"] += selection is None
        counts["empty_prediction"] += selection is not None and not proposed
        counts["exact"] += selection is not None and proposed == expected
        if not expected:
            counts["empty_reference"] += 1
            if proposed:
                counts["spurious_turns"] += 1
                affected.add(group)
        if all_facts and all(person == "otra_persona" for _, person, _ in all_facts):
            counts["other_only"] += 1
            counts["wrong_self"] += any(person == "yo" for _, person, _ in proposed)
    return {**stats.rates(counts), "groups": len(groups), "groups_with_spurious": len(affected)}


def _summary(targets: dict, predictions: dict, *, include_resolved: bool) -> dict:
    if list(predictions) != list(targets):
        raise ValueError("predictions do not align to blind annotations")
    result = {}
    for field in FOCUS:
        subset = [
            row
            for row in targets.values()
            if row["field"] == field
            and row["status"] == "scorable"
            and (row["agreed"] or include_resolved)
        ]
        result[field] = {
            arm: _measure(subset, predictions, arm)
            for arm in ("rules", "raw", "admitted", "rules_memory", "combined_memory")
        }
    return result


def _activity(record: dict, monitor: Path, last_response: str) -> dict:
    pid, start, closed = pdh._execution(record)
    end = pdh._utc(last_response)
    if not start < end <= closed:
        raise ValueError("last intake response outside the runtime window")
    samples = pdh._process_samples(monitor, pid, "g6-vulkan-runner", start, end)
    rows = list(pdh._monitor_rows(monitor / "counters.csv", pdh.COUNTER_COLUMNS, start, end))
    adapters, digest = pdh._adapter_map(monitor.parent / "adapter-map.json")
    device, engines = pdh._compute_rows(rows, samples, adapters, pid)
    memory = pdh._metrics(rows, samples, device, pid)
    selected = {raw for _, raw in engines.values()}
    selected.update(raw for entries in memory.values() for _, raw in entries.values())
    return {
        "last_response_utc": last_response,
        "monitor_rows_sha256": pdh._sample_digest(samples, selected, rows),
        "adapter_map_sha256": digest,
        "adapter_instance": device,
        "positive_compute_samples": len({key for (key, _), (v, _) in engines.items() if v > 0}),
        "peak_dedicated_bytes": max(v for v, _ in memory["pid_dedicated_bytes"].values()),
        "peak_shared_bytes": max(v for v, _ in memory["pid_shared_bytes"].values()),
    }


def evaluate(folder: Path, work: Path, monitor: Path, seals: dict) -> dict:
    samples, source = select(folder)
    control = _control_source()
    records, predictions = {}, {}
    for name in ("qwen3-06b-q4", "bolt"):
        header, seen, rows = intake_probe.checked(
            name, work / "probe.jsonl", work / f"{name}.jsonl", seals[name]
        )
        if seen != samples:
            raise ValueError("inputs differ from the original selection")
        activity = _activity(header["execution"], monitor, rows[-1]["completed_utc"])
        records[name] = {**header, "activity": activity}
        predictions[name] = _predictions(samples, rows)
    for key in source:
        for arm in ("rules", "rules_memory"):
            if predictions["qwen3-06b-q4"][key][arm] != predictions["bolt"][key][arm]:
                raise ValueError("rule baseline changed across the two models")
    targets = _targets(work / "focused-targets.jsonl", source)
    for name, result in records.items():
        result["unanimous"] = _summary(targets, predictions[name], include_resolved=False)
        result["resolved"] = _summary(targets, predictions[name], include_resolved=True)
    return {
        "input_bank_sha256": intake.FROZEN_SHA256[intake.INPUTS],
        "inputs_sha256": PROBE,
        "annotations_sha256": TARGETS,
        "sources_sha256": control,
        "reference_day": score.REFERENCE_DAY.isoformat(),
        "models": records,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("bank", "work", "monitor", "out"):
        parser.add_argument("--" + key, type=Path, required=True)
    parser.add_argument("--q4-sha256", required=True)
    parser.add_argument("--bolt-sha256", required=True)
    args = parser.parse_args()
    hashes = {"qwen3-06b-q4": args.q4_sha256, "bolt": args.bolt_sha256}
    result = evaluate(args.bank, args.work, args.monitor, hashes)
    if vulkan_dialogue_score.LOCAL_PATH.search(bank.encoded(result)):
        raise ValueError("unexpected local path")
    native.store_report(result, args.out)


if __name__ == "__main__":
    main()
