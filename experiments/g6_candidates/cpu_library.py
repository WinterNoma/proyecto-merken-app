"""Measure b13171 with the Haswell CPU library as a separate timing control."""

import argparse
import csv
import io
import re
import time
from pathlib import Path

from experiments.g6 import bank, native

from . import (
    acquire,
    isolated,
    isolated_activity,
    trace,
    vulkan_activity,
    vulkan_dialogue_score,
    width,
)

PROTOCOL = "g6-isolated-b13171-haswell-v1"
LIBRARY = "ggml-cpu-haswell.dll"
LIBRARY_SHA256 = "e1be941ade1082d8b04b3aedc382348d9be19ce0d21f505c12596bc9d200670d"
REFERENCE_REPORT_SHA256 = "22deb7044f257141cf4c6a5aeddadd8146a4c86f6964da6dec1f75db99f6e3ad"
LOADED_COLUMNS = ("profile", "pid", "utc", "library", "sha256")
CPU_LIBRARY_NAME = re.compile(r"\bggml-cpu-[\w.-]+\.dll\b", re.IGNORECASE)
NAMES = (isolated.SMALL, isolated.LARGE)


def _spec(name: str) -> dict:
    original = isolated._spec(name, "cpu")
    files = {**original["files"]}
    del files["ggml-cpu-x64.dll"]
    files[LIBRARY] = LIBRARY_SHA256
    return {**original, "protocol": PROTOCOL, "files": files}


def _validate(data: dict, name: str, spec: dict) -> dict:
    warmup, rows, info = data["warmup"], data["rows"], data["start"]
    trace._header({"spec": data["spec"], "start": info}, name, acquire.EXTENDED, expected=spec)
    responses = [warmup, *rows]
    binding = width.text_hash(bank.encoded(spec))
    if (
        [row["id"] for row in responses] != [req["id"] for req in isolated._requests(name)]
        or [row["input_sha256"] for row in responses] != spec["input_sha256"]
        or any(row["spec_sha256"] != binding for row in responses)
        or warmup["finish"] != "eog"
        or warmup["error"] is not None
    ):
        raise ValueError("different warmup, request order or coverage")
    trace._generation_times(name, acquire.EXTENDED, [warmup])
    timings = trace._generation_times(name, acquire.EXTENDED, rows)
    isolated._timeline(data["execution"], "cpu", rows, warmup, info)
    return timings


def capture(name: str, runner: Path, storage: Path, out: Path) -> None:
    path = out.resolve()
    runner = runner.resolve(strict=True)
    storage = storage.resolve(strict=True)
    roots = (bank.ROOT.parents[1], storage, runner.parent)
    if any(path.is_relative_to(root) for root in roots) or any(
        (parent / ".git").exists() for parent in path.parents
    ):
        raise ValueError("keep timings separate from checkouts, models and engines")
    log_path = path.with_suffix(".startup.log")
    if path.exists() or log_path.exists() or path == log_path:
        raise FileExistsError("new output required")
    if time.get_clock_info("monotonic").implementation != "QueryPerformanceCounter()":
        raise ValueError("expected a high-resolution Windows clock")
    spec = _spec(name)
    isolated._verify_runner(runner, spec)
    result, diagnostic = isolated._run(runner, storage, spec)
    _validate(result, name, spec)
    if vulkan_dialogue_score.LOCAL_PATH.search(bank.encoded(result)):
        raise ValueError("local path in timing evidence")
    path.parent.mkdir(parents=True, exist_ok=True)
    with log_path.open("xb") as stream:
        stream.write(diagnostic.encode("utf8"))
    if bank.file_digest(log_path) != result["execution"]["startup_sha256"]:
        raise ValueError("startup diagnostic was not preserved")
    native.store_report(result, path)


def _read(path: Path) -> tuple[dict, str]:
    payload = path.read_bytes()
    if not payload.endswith(b"\n"):
        raise ValueError("partial timing capture")
    return bank.decode(payload.decode("utf8")), bank.digest(payload)


def _loaded_digest(path: Path, captures: dict) -> str:
    payload = path.read_bytes().replace(b"\r\n", b"\n")
    rows = csv.reader(io.StringIO(payload.decode("utf-8-sig"), newline=""), strict=True)
    if tuple(next(rows, ())) != LOADED_COLUMNS:
        raise ValueError("unexpected loaded-library CSV columns")
    receipts = list(rows)
    if len(receipts) != len(NAMES):
        raise ValueError("expected one loaded-library receipt per model")
    for name, fields in zip(NAMES, receipts, strict=True):
        if len(fields) != len(LOADED_COLUMNS):
            raise ValueError("unexpected loaded-library receipt columns")
        profile, pid, utc, library, sha256 = fields
        data = captures[name]
        execution = data["execution"]
        if (
            profile != f"{name}-cpu"
            or pid != str(execution["pid"])
            or library != LIBRARY
            or sha256 != data["spec"]["files"][LIBRARY]
            or not vulkan_activity._utc(execution["started_utc"])
            <= vulkan_activity._utc(utc)
            <= vulkan_activity._utc(execution["measured_utc"])
        ):
            raise ValueError("different loaded-library receipt")
    return bank.digest(payload)


def _verify_startup(path: Path, execution: dict) -> None:
    log = path.with_suffix(".startup.log").read_bytes().decode("utf8")
    if any(library.lower() != LIBRARY for library in CPU_LIBRARY_NAME.findall(log)):
        raise ValueError("startup diagnostic names another CPU library")
    receipt = isolated._receipt("cpu", log)
    if any(execution[key] != value for key, value in receipt.items()):
        raise ValueError("different native startup receipt")


def _check_order(previous: dict, current: dict) -> None:
    if current["start_ns"] <= previous["end_ns"] or vulkan_activity._utc(
        current["started_utc"]
    ) <= vulkan_activity._utc(previous["finished_utc"]):
        raise ValueError("overlapping or reordered timing trials")


def _comparison(name: str, control: dict, reference: dict, reference_label: str) -> dict:
    rows = {(name, "cpu"): control["rows"], (name, "vulkan"): reference["rows"]}
    identical, equal = isolated._equal_work(name, rows)
    return {
        "byte_identical_normal_ends": identical,
        "equal_work": {
            "ids": equal["ids"],
            "cpu_haswell": equal["cpu"],
            reference_label: equal["vulkan"],
        },
    }


def report(folder: Path, monitor: Path, reference: Path, *, verify_startup: bool) -> dict:
    baseline, baseline_digest = _read(reference / "report.json")
    if baseline_digest != REFERENCE_REPORT_SHA256:
        raise ValueError("different historical report SHA-256")
    references, reference_digests = {}, {}
    for name, device in isolated.ORDER:
        tag = f"{name}-{device}"
        references[name, device], reference_digests[tag] = _read(reference / f"{tag}.json")
    if baseline["capture_sha256"] != reference_digests:
        raise ValueError("different historical capture SHA-256")
    previous = references[isolated.ORDER[-1]]["execution"]
    captures, digests = {}, {}
    for name in NAMES:
        tag = f"{name}-cpu"
        path = folder / f"{tag}.json"
        data, digests[tag] = _read(path)
        captures[name] = data
        execution = data["execution"]
        _check_order(previous, execution)
        previous = execution
        if verify_startup:
            _verify_startup(path, execution)
    loaded_digest = _loaded_digest(folder / "loaded.csv", captures)
    isolated.compare(list(references.values()))
    timings, activity, comparisons = {}, {}, {}
    for name, data in captures.items():
        tag = f"{name}-cpu"
        timings[name] = _validate(data, name, _spec(name))
        activity[tag] = isolated_activity._activity(data, monitor)
        comparisons[name] = {
            f"vs_{label}": _comparison(name, data, references[name, device], label)
            for device, label in (("vulkan", "vulkan"), ("cpu", "cpu_generic"))
        }
    return {
        "protocol": PROTOCOL,
        "capture_sha256": digests,
        "reference_capture_sha256": reference_digests,
        "reference_report_sha256": baseline_digest,
        "loaded_csv_sha256": loaded_digest,
        "activity": activity,
        "timings": timings,
        "comparisons": comparisons,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=NAMES)
    for flag in ("runner", "storage", "out"):
        parser.add_argument(f"--{flag}", required=True, type=Path)
    args = parser.parse_args()
    capture(args.name, args.runner, args.storage, args.out)


if __name__ == "__main__":
    main()
