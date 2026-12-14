"""Describe the agreed session labels in the external Scribeski Spanish bank."""

import argparse
import re
from collections import Counter
from pathlib import Path
from statistics import median

from experiments.g6.bank import decode, digest, index
from experiments.g6.native import store_report

INPUTS = "intake.es.inputs.jsonl"
LABELS = "intake.es.labels.jsonl"
SESSION_COUNT = 38
FROZEN_SHA256 = {
    INPUTS: "69867d4cebaa324e8463afd19e954367de5cc6d7999fc4ae8f23c35a96c52a13",
    LABELS: "9638a5e5039ad1ce32420114abfb2e853519ef3b82bc8ca83448d9839479950c",
}
TIMESTAMP = re.compile(r"[0-9]{2,}:[0-5][0-9]")
COVERAGE_MODES = {
    "third_party": "THIRD_PARTY",
    "corrected": "CORRECTED",
    "hypothetical": "HYPOTHETICAL",
}
MODES = {
    "AMBIGUOUS",
    "CORRECTED",
    "HYPOTHETICAL",
    "INDIRECT",
    "MISREFLECTED",
    "NOT_DISCUSSED",
    "PASSING",
    "PAST",
    "PENDING",
    "STATED",
    "THIRD_PARTY",
}


def _nonempty_string(value: object) -> bool:
    return isinstance(value, str) and bool(value.strip())


def _string_list(value: object) -> bool:
    return isinstance(value, list) and all(isinstance(item, str) for item in value)


def _read(path: Path, keys: set[str], *, expected_sha256: str | None) -> dict[str, dict]:
    payload = path.read_bytes()
    if expected_sha256 is not None and digest(payload) != expected_sha256:
        raise ValueError(f"SHA-256 mismatch: {path.name}")
    rows = [decode(line) for line in payload.decode("utf-8").split("\n") if line]
    if any(row.keys() != keys or not _nonempty_string(row["id"]) for row in rows):
        raise ValueError(f"invalid session record: {path.name}")
    return index(rows)


def _turn_count(transcript: object) -> int:
    if not isinstance(transcript, list) or not transcript:
        raise ValueError("missing transcript turns")
    for turn in transcript:
        if (
            not isinstance(turn, dict)
            or turn.keys() != {"time", "speaker", "text"}
            or not isinstance(turn["time"], str)
            or TIMESTAMP.fullmatch(turn["time"]) is None
            or turn["speaker"] not in ("CLIENT", "WORKER")
            or not _nonempty_string(turn["text"])
        ):
            raise ValueError("invalid transcript turn")
    return len(transcript)


def _field_modes(labels: object) -> Counter[str]:
    if not isinstance(labels, list):
        raise ValueError("invalid session labels")
    fields = set()
    modes: Counter[str] = Counter()
    for item in labels:
        if (
            not isinstance(item, dict)
            or item.keys() != {"field", "agreed", "mode", "value", "acceptable"}
            or not _nonempty_string(item["field"])
            or item["agreed"] is not True
            or not isinstance(item["mode"], str)
            or item["mode"] not in MODES
            or not _string_list(item["value"])
            or not _string_list(item["acceptable"])
        ):
            raise ValueError("invalid agreed field label")
        if item["field"] in fields:
            raise ValueError("duplicate agreed field in session")
        fields.add(item["field"])
        modes[item["mode"]] += 1
    return modes


def _report(folder: Path, checksums: dict[str, str]) -> dict:
    inputs = _read(
        folder / INPUTS, {"id", "group", "transcript"}, expected_sha256=checksums.get(INPUTS)
    )
    labels = _read(folder / LABELS, {"id", "labels"}, expected_sha256=checksums.get(LABELS))
    if not inputs or inputs.keys() != labels.keys():
        raise ValueError("unaligned session IDs or empty bank")

    turns_by_group: dict[str, int] = {}
    fields_by_mode: Counter[str] = Counter()
    sessions_by_mode: Counter[str] = Counter()
    for key, row in inputs.items():
        group = row["group"]
        if not _nonempty_string(group) or group in turns_by_group:
            raise ValueError("invalid or repeated session group")
        turns_by_group[group] = _turn_count(row["transcript"])
        modes = _field_modes(labels[key]["labels"])
        fields_by_mode.update(modes)
        sessions_by_mode.update(modes.keys())

    turn_counts = list(turns_by_group.values())
    return {
        "groups": len(turns_by_group),
        "sessions": len(inputs),
        "transcript_turns": sum(turn_counts),
        "turns_per_session": {
            "min": min(turn_counts),
            "median": median(turn_counts),
            "max": max(turn_counts),
            "histogram": {str(size): count for size, count in sorted(Counter(turn_counts).items())},
        },
        "agreed_field_entries": fields_by_mode.total(),
        "session_label_coverage": {
            name: {"fields": fields_by_mode[mode], "sessions": sessions_by_mode[mode]}
            for name, mode in COVERAGE_MODES.items()
        },
    }


def report(folder: Path) -> dict:
    """Aggregate schema-compatible sessions without exporting evidence or field values."""
    return _report(folder, {})


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bank", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args(argv)
    try:
        if args.out.resolve().suffix != ".json":
            raise ValueError("--out must resolve to a .json file")
        result = _report(args.bank, FROZEN_SHA256)
        if result["sessions"] != SESSION_COUNT:
            raise ValueError("unexpected session count")
        store_report(result, args.out)
    except (OSError, ValueError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
