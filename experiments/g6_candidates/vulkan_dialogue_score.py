"""Verify Vulkan dialogue calls and their external activity before scoring the frozen bank."""

import argparse
import csv
import io
import re
from copy import deepcopy
from datetime import datetime
from pathlib import Path

from experiments.g6 import bank, native

from . import acquire, dialogue, dialogue_score, trace, vulkan_activity, vulkan_dialogue

LOCAL_PATH = re.compile(r"[A-Za-z]:[\\/]|\\\\\\\\|/(?:Users|home|private|tmp|mnt|opt|var)/")
SAMPLES = {"first_sample_ms", "last_sample_ms"}


def _responses(name: str, header: dict, rows: list[dict], trailer: dict) -> list[dict]:
    if not rows or bank.encoded(trailer) != bank.encoded({"closed": True, "count": len(rows)}):
        raise ValueError("incomplete Vulkan dialogue")
    spec = vulkan_dialogue.specification(name)
    trace._header(header, name, acquire.EXTENDED, expected=spec)
    if any(row.keys() != dialogue.FIELDS | SAMPLES for row in rows):
        raise ValueError("unexpected Vulkan sampling fields")
    cases = dialogue._episodes()
    # The existing dialogue checker binds the original spec but only knows CPU timing fields.
    common = [{key: value for key, value in row.items() if key not in SAMPLES} for row in rows]
    dialogue._check_rows(spec, common, cases)
    trace._generation_times(name, acquire.EXTENDED, rows)
    return cases


def read_portable(name: str, path: Path, digest: str) -> tuple[dict, list[dict]]:
    header, rows, trailer = _decode(path, digest)
    _responses(name, header, rows, trailer)
    return header, rows


def _decode(path: Path, digest: str) -> tuple[dict, list[dict], dict]:
    content = path.read_bytes()
    if bank.digest(content) != digest or not content.endswith(b"\n"):
        raise ValueError("different or incomplete capture")
    records = [bank.decode(line) for line in content[:-1].decode("utf8").split("\n")]
    if len(records) < 3:
        raise ValueError("missing capture records")
    header, *rows, trailer = records
    return header, rows, trailer


def _progress(name: str, data: bytes, cases: list[dict], rows: list[dict], start: str) -> str:
    with io.StringIO(data.decode("utf-8-sig"), newline="") as stream:
        events = list(csv.DictReader(stream, strict=True))
    if len(events) != len(cases) + 3:
        raise ValueError("missing episode receipt")
    calls = 0
    elapsed_ms = 0.0
    for index, case in enumerate(cases, 1):
        while calls < len(rows) and rows[calls]["id"].rsplit(".", 1)[0] == case["id"]:
            elapsed_ms += rows[calls]["wall_ms"]
            calls += 1
        line = events[index]
        expected = f"{name} {index} / {len(cases)} episodes {calls} calls"
        seconds = (
            datetime.fromisoformat(line["utc"]) - datetime.fromisoformat(start)
        ).total_seconds()
        if line["event"] != expected or seconds * 1000 + 0.001 < elapsed_ms:
            raise ValueError("episode progress differs from physical calls")
    if calls != len(rows):
        raise ValueError("unaccounted dialogue calls")
    # Receipt of the last episode bounds the end from above. The runner did not log a UTC end.
    return events[-3]["utc"]


def _activity(
    name: str, digest: str, execution: dict, files: tuple[Path, Path], cases: list, rows: list
) -> dict:
    if execution.keys() != {"pid", "log", "started_utc", "layers"}:
        raise ValueError("unexpected dialogue execution fields")
    log = execution["log"]
    if vulkan_dialogue.layer_count(name, log) != execution["layers"]:
        raise ValueError("inconsistent GPU layer count")
    events, monitor = files
    data = events.read_bytes()
    end = _progress(name, data, cases, rows, execution["started_utc"])
    evidence = {
        "pid": execution["pid"],
        "layers": execution["layers"],
        "log_sha256": bank.digest(log.encode("utf8")),
        "started_utc": execution["started_utc"],
        "finished_utc": end,
    }
    result = vulkan_activity.verify(
        name, digest, evidence, events, monitor, expected_items=dialogue.EPISODES
    )
    if (
        result["events_sha256"] != bank.digest(data)
        or result["recorded_dialogue_calls"] != len(rows)
        or result["final_progress_utc"] != datetime.fromisoformat(end).isoformat()
    ):
        raise ValueError("changed dialogue receipt")
    return {**result, "finish_source": "last_episode_receipt_upper_bound"}


def checked(name: str, raw: Path, digest: str, monitor: Path) -> tuple[dict, list[dict], dict]:
    header, rows, trailer = _decode(raw, digest)
    execution = header.pop("execution")
    cases = _responses(name, header, rows, trailer)
    activity = _activity(
        name, digest, execution, (raw.with_suffix(".cpu.csv"), monitor), cases, rows
    )
    return header, rows, activity


def _write(path: Path, records: list[dict]) -> str:
    from experiments.g6.project import write_rows

    data = "".join(bank.encoded(r) + "\n" for r in records)
    if LOCAL_PATH.search(data):
        raise ValueError("local path in portable evidence")
    expected = bank.digest(data.encode("utf8"))
    path.parent.mkdir(parents=True, exist_ok=True)
    write_rows(path, iter(records))
    if bank.file_digest(path) != expected:
        raise ValueError("unexpected exported data")
    return expected


def evaluate(name: str, raw: Path, digest: str, monitor: Path, output: Path) -> None:
    header, rows, activity = checked(name, raw, digest, monitor)
    records = list(dialogue.replay_records(name, header, rows))
    # score.align augments its index with raw predictions, which are not host decisions.
    scores = dialogue_score._metrics(name, acquire.EXTENDED, rows, bank.index(deepcopy(records)))
    filename = f"vulkan-{name}.jsonl"
    portable = output / "raw" / filename
    # Native startup logs can contain local paths. Keep the hash and export only the responses.
    exported = _write(portable, [header, *rows, {"closed": True, "count": len(rows)}])
    projection = _write(output / "decisions" / filename, records)
    metrics = {
        **header,
        "workload": "parallel-quality",
        "capture_sha256": digest,
        "portable_sha256": exported,
        "projection_sha256": projection,
        "activity": activity,
        "controls_sha256": dialogue_score.CONTROL_SHA256,
        "summary_audit_sha256": dialogue_score.AUDIT_SHA256,
        "targets_sha256": dialogue_score.MANIFESTS["targets"],
        **scores,
    }
    native.store_report(metrics, output / "metrics" / f"vulkan-{name}.json")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=vulkan_dialogue.ENGINES)
    parser.add_argument("--sha256", required=True)
    for option in ("raw", "monitor", "out"):
        parser.add_argument(f"--{option}", required=True, type=Path)
    args = parser.parse_args()
    evaluate(args.name, args.raw, args.sha256, args.monitor, args.out)


if __name__ == "__main__":
    main()
