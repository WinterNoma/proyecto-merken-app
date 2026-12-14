"""Recount a sealed matched-width run and bind its blocks to Windows GPU samples."""

import argparse
import csv
from collections import Counter, defaultdict
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

from experiments.g6 import bank, native

from . import vulkan, width
from . import vulkan_activity as pdh

GIB = 1024**3
MIN_DEDICATED_FREE = 2 * GIB
MAX_SHARED = GIB
MAX_PDH_GAP_S = 10
MAX_CLOCK_DRIFT_S = 0.010
RUNNER = Path(vulkan.EXECUTABLE).stem
DIRECTIONS = ("forward", "reverse")

type ClockOrigin = tuple[int, datetime]


@dataclass
class Block:
    width: int
    direction: str
    rows: dict
    windows: dict
    started: datetime
    ended: datetime
    stats: dict

    def active(self, pid: int, moment: datetime) -> bool:
        return any(start <= moment < end for start, end in self.windows.get(pid, ()))


def _workload_digest(hashes: dict) -> str:
    ordered = sorted((*key, value) for key, value in hashes.items())
    return bank.digest(bank.encoded(ordered).encode("utf-8"))


def _open_capture(path: Path, sha256: str) -> tuple[dict, tuple[int, ...]]:
    content = path.read_bytes()
    if not content.endswith(b"\n") or bank.digest(content) != sha256:
        raise ValueError("capture is incomplete or its SHA-256 differs")
    raw = bank.decode(content.decode("utf-8"))
    if raw.get("closed") is not True or raw.get("stage") != "close" or "failure" in raw:
        raise ValueError("capture did not close cleanly")
    allowed_widths = width.widths_for(raw.get("protocol"))
    checks = {
        "engine": vulkan.ENGINE,
        "device": vulkan.DEVICE,
        "binary_sha256": vulkan._hashes()[vulkan.EXECUTABLE],
        "grammar_sha256": bank.file_digest(width.GRAMMAR),
        "models": list(width.MODELS),
        "resident_target": len(width.MODELS),
        "cases_per_model_per_block": len(width.MEASURED),
    }
    if any(raw.get(key) != value for key, value in checks.items()):
        raise ValueError("capture differs from the matched-width protocol")
    return raw, allowed_widths


def _positive_int(value: object) -> bool:
    return type(value) is int and value > 0


def _setup(raw: dict) -> tuple[dict, dict]:
    residents = raw["residents"]
    if residents.keys() != set(width.MODELS):
        raise ValueError("captures require one resident per model")
    pids = {}
    expected = {}
    for name in width.MODELS:
        record, receipt = width.protocol.model_record(name), residents[name]
        if not (
            _positive_int(receipt["pid"])
            and _positive_int(receipt["layers"])
            and pdh._valid_digest(receipt["receipt_sha256"])
            and receipt["model_sha256"] == record["sha256"]
            and receipt["model_bytes"] == record["bytes"]
        ):
            raise ValueError("invalid resident receipt")
        pids[name] = receipt["pid"]
        for index, phrase in enumerate(width.MEASURED, 1):
            case = f"W{index:02}"
            request = width.payload(record["template"], case, phrase)
            expected[name, case] = width.protocol.fingerprint(request)
    if len(set(pids.values())) != len(pids):
        raise ValueError("resident PIDs must be distinct")
    if _workload_digest(expected) != raw["workload_sha256"]:
        raise ValueError("capture declares a different workload")
    return pids, expected


def _clocks(start: datetime, end: datetime, duration_s: float) -> None:
    if end < start or abs((end - start).total_seconds() - duration_s) > MAX_CLOCK_DRIFT_S:
        raise ValueError("inconsistent UTC and monotonic capture clocks")


def _clock_drift_s(origin: ClockOrigin, timestamp_ns: int, timestamp: datetime) -> float:
    origin_ns, origin_utc = origin
    return abs((timestamp - origin_utc).total_seconds() - (timestamp_ns - origin_ns) / 1e9)


def _request_window(row: dict, pids: dict, origin: ClockOrigin) -> tuple[datetime, datetime]:
    start_ns, end_ns = row["started_ns"], row["ended_ns"]
    if not (
        _positive_int(start_ns)
        and _positive_int(end_ns)
        and end_ns > start_ns
        and _positive_int(row["pid"])
        and pids.get(row["model"]) == row["pid"]
        and pdh._valid_digest(row["input_sha256"])
        and row["finish"] in ("eog", "limit", "error")
        and all(type(row[key]) is bool for key in ("schema", "json", "timed_out"))
        and (not row["schema"] or row["json"])
    ):
        raise ValueError("invalid request trace")
    if row["finish"] != "error" and (
        not pdh._valid_digest(row["output_sha256"])
        or row["failure"] is not None
        or row["error_sha256"] is not None
        or row["timed_out"]
    ):
        raise ValueError("inconsistent successful request")
    start, end = pdh._utc(row["started_utc"]), pdh._utc(row["ended_utc"])
    _clocks(start, end, (end_ns - start_ns) / 1e9)
    drift_s = max(_clock_drift_s(origin, start_ns, start), _clock_drift_s(origin, end_ns, end))
    if drift_s > MAX_CLOCK_DRIFT_S:
        raise ValueError("request timestamp differs from the capture clock origin")
    return start, end


def _block(raw: dict, pids: dict, expected: dict, origin: ClockOrigin) -> Block:
    ceiling, direction = raw["width"], raw["direction"]
    if not _positive_int(ceiling) or direction not in DIRECTIONS:
        raise ValueError("unexpected width or direction")
    rows = sorted(raw["rows"], key=lambda row: row["started_ns"])
    if not rows:
        raise ValueError("measurement block has no requests")
    by_key, last = {}, {}
    windows = defaultdict(list)
    cases = [f"W{index:02}" for index in range(1, len(width.MEASURED) + 1)]
    if direction == "reverse":
        cases.reverse()
    for row in rows:
        pid = row["pid"]
        start, end = _request_window(row, pids, origin)
        key = row["model"], row["id"]
        if key in by_key or (pid in last and row["started_ns"] < last[pid]):
            raise ValueError("duplicate request or overlapping requests on one process")
        position = len(windows[pid])
        if position >= len(cases) or row["id"] != cases[position]:
            raise ValueError("unexpected request order within one model")
        by_key[key] = row
        windows[pid].append((start, end))
        last[pid] = row["ended_ns"]
    start = pdh._utc(rows[0]["started_utc"])
    end = max(window[-1][1] for window in windows.values())
    elapsed_ns = max(last.values()) - rows[0]["started_ns"]
    elapsed_s = elapsed_ns / 1e9
    _clocks(start, end, elapsed_s)
    occupied_ns = sum(row["ended_ns"] - row["started_ns"] for row in rows)
    digests = {key: row["input_sha256"] for key, row in by_key.items()}
    stats = {
        **width.counts(rows, elapsed_s),
        "same_workload": digests == expected,
        "workload_sha256": _workload_digest(digests),
        "started_utc": start.isoformat(),
        "ended_utc": end.isoformat(),
        "mean_in_flight": occupied_ns / elapsed_ns,
    }
    return Block(ceiling, direction, by_key, windows, start, end, stats)


def _check_sweep(raw: dict, blocks: list[Block], allowed: tuple[int, ...]) -> None:
    forward = [block for block in blocks if block.direction == "forward"]
    reverse = [block.width for block in blocks if block.direction == "reverse"]
    if (
        not forward
        or tuple(block.width for block in forward) != allowed[: len(forward)]
        or blocks[: len(forward)] != forward
    ):
        raise ValueError("unexpected order in the width sweep")
    best, stop = None, None
    repeat = []
    for block in forward:
        if stop is not None:
            raise ValueError("width sweep continued ascending after its brake")
        summary = {**block.stats, "width": block.width}
        if not summary["finish"]["error"]:
            repeat.append(block.width)
        stop = width.ascent_stop(summary, best)
        if stop is None and (best is None or summary["valid_per_min"] > best["valid_per_min"]):
            best = summary
    if (
        (len(forward) < len(allowed) and stop is None)
        or "ascent_stop" not in raw
        or stop != raw["ascent_stop"]
        or reverse != repeat[::-1]
        or reverse != raw.get("reverse_plan")
    ):
        raise ValueError("width sweep does not match its recalculated ascent and return")


def _blocks(raw: dict, pids: dict, expected: dict, allowed_widths: tuple[int, ...]) -> list[Block]:
    previous_ns, previous_time = 0, pdh._utc(raw["started_utc"])
    if [row["model"] for row in raw["warmup"]] != list(width.MODELS):
        raise ValueError("unexpected warmup sequence")
    first = raw["warmup"][0]
    origin = first["started_ns"], pdh._utc(first["started_utc"])
    for row in raw["warmup"]:
        started, ended = _request_window(row, pids, origin)
        ready = pdh._utc(raw["residents"][row["model"]]["ready_utc"])
        if (
            row["id"] != "warmup"
            or row["finish"] == "error"
            or row["started_ns"] < previous_ns
            or started < max(previous_time, ready)
        ):
            raise ValueError("invalid warmup window")
        previous_ns, previous_time = row["ended_ns"], ended
    blocks = []
    for record in raw["blocks"]:
        block = _block(record, pids, expected, origin)
        if (
            min(row["started_ns"] for row in block.rows.values()) < previous_ns
            or block.started < previous_time
        ):
            raise ValueError("overlapping blocks")
        previous_ns = max(row["ended_ns"] for row in block.rows.values())
        previous_time = block.ended
        blocks.append(block)
    if previous_time > pdh._utc(raw["ended_utc"]):
        raise ValueError("measurement block extends past capture close")
    _check_sweep(raw, blocks, allowed_widths)
    return blocks


def _process_samples(block: Block, rows: list) -> tuple[dict, bool]:
    samples = {}
    mismatch = False
    for key, (pid_text, executable), raw in rows:
        pid = int(pid_text)
        if not block.active(pid, key[1]):
            continue
        index = key, pid
        if executable != RUNNER or index in samples:
            mismatch = True
        else:
            samples[index] = raw
    return samples, mismatch


def _compute_samples(rows: list, processes: dict, adapters: dict) -> dict:
    engines = defaultdict(dict)
    for key, (counter, instance, value, status), raw in rows:
        if counter != "gpu engine/utilization percentage" or status not in {"0", "1"}:
            continue
        match = pdh.PID_COMPUTE.fullmatch(instance)
        if match is None:
            continue
        pid, adapter = int(match[1]), match[2]
        if (key, pid) not in processes or adapter.rsplit("_phys_", 1)[0] not in adapters:
            continue
        entries = engines[adapter]
        index = key, pid, instance
        if index in entries:
            raise ValueError("duplicate compute counter")
        entries[index] = pdh._number(value, 100), raw
    return engines


def _card_samples(rows: list, adapter: str) -> dict:
    labels = {
        ("gpu adapter memory/dedicated usage", adapter): "dedicated_bytes",
        ("gpu adapter memory/shared usage", adapter): "shared_bytes",
        ("processor/% processor time", "_total"): "host_cpu_pct",
    }
    samples = defaultdict(dict)
    for key, (counter, instance, value, status), raw in rows:
        label = labels.get((counter, instance))
        if label is None or status not in {"0", "1"}:
            continue
        if label in samples[key]:
            raise ValueError("duplicate adapter or CPU counter")
        numeric = pdh._number(value, 100) if label == "host_cpu_pct" else int(value)
        if numeric < 0:
            raise ValueError("negative adapter counter")
        samples[key][label] = numeric, raw
    return samples


def _sample_peak(matched) -> int:
    return max(Counter(key for key, _ in matched).values(), default=0)


def _card_bounds(samples: dict, capacity: int, block: Block) -> dict:
    peaks = {
        label: max(
            (values[label][0] for values in samples.values() if label in values), default=None
        )
        for label in ("dedicated_bytes", "shared_bytes", "host_cpu_pct")
    }
    moments = [
        block.started,
        *(key[1] for key, values in samples.items() if len(values) == 3),
        block.ended,
    ]
    dedicated = peaks["dedicated_bytes"]
    return {
        "complete_card_cpu_samples": len(moments) - 2,
        "max_card_cpu_gap_s": max(
            (end - start).total_seconds() for start, end in zip(moments, moments[1:])
        ),
        "peak_adapter_dedicated_bytes": dedicated,
        "peak_adapter_shared_bytes": peaks["shared_bytes"],
        "peak_host_cpu_pct": peaks["host_cpu_pct"],
        "min_dedicated_headroom_bytes": capacity - dedicated if dedicated is not None else None,
    }


def _telemetry(block: Block, process_rows: list, counter_rows: list, adapters: dict) -> dict:
    processes, mismatch = _process_samples(block, process_rows)
    engines = _compute_samples(counter_rows, processes, adapters)
    positives = {
        adapter: {(key, pid) for (key, pid, _), (value, _) in entries.items() if value > 0}
        for adapter, entries in engines.items()
        if any(value > 0 for value, _ in entries.values())
    }
    visibility = {
        "active_processes_observed": len({pid for _, pid in processes}),
        "peak_active_processes_sampled": _sample_peak(processes),
    }
    reasons = ["wrong_or_duplicate_executable"] if mismatch else []
    if len(positives) != 1:
        return {
            **visibility,
            "verified": False,
            "reasons": [*reasons, "missing_or_ambiguous_radeon_compute"],
        }
    adapter, positive = next(iter(positives.items()))
    capacity = adapters[adapter.rsplit("_phys_", 1)[0]].get("dedicated_video_bytes")
    if not _positive_int(capacity):
        raise ValueError("adapter capacity is missing")
    card = _card_samples(counter_rows, adapter)
    bounds = _card_bounds(card, capacity, block)
    by_pid = Counter(pid for _, pid in positive)
    if by_pid.keys() != block.windows.keys():
        reasons.append("missing_active_compute_pids")
    if not bounds["complete_card_cpu_samples"] or bounds["max_card_cpu_gap_s"] > MAX_PDH_GAP_S:
        reasons.append("insufficient_memory_or_cpu_samples")
    headroom = bounds["min_dedicated_headroom_bytes"]
    shared = bounds["peak_adapter_shared_bytes"]
    if (headroom is not None and headroom < MIN_DEDICATED_FREE) or (
        shared is not None and shared > MAX_SHARED
    ):
        reasons.append("sampled_memory_limit_exceeded")
    selected = {raw for _, raw in engines[adapter].values()}
    selected.update(raw for values in card.values() for _, raw in values.values())
    return {
        **visibility,
        **bounds,
        "adapter_instance": adapter,
        "dedicated_capacity_bytes": capacity,
        "compute_positive_samples_by_pid": dict(sorted(by_pid.items())),
        "peak_positive_compute_pids_sampled": _sample_peak(positive),
        "monitor_rows_sha256": pdh._sample_digest(processes, selected, counter_rows),
        "verified": not reasons,
        "reasons": reasons,
    }


def _monitor(monitor: Path, blocks: list[Block]) -> tuple[str | None, list[dict]]:
    try:
        adapters, digest = pdh._adapter_map(monitor.parent / "adapter-map.json")
        start, end = blocks[0].started, blocks[-1].ended
        processes = list(
            pdh._monitor_rows(monitor / "processes.csv", pdh.PROCESS_COLUMNS, start, end)
        )
        counters = list(
            pdh._monitor_rows(monitor / "counters.csv", pdh.COUNTER_COLUMNS, start, end)
        )
    except (OSError, ValueError, csv.Error, KeyError, TypeError):
        return None, [
            {"verified": False, "reasons": ["missing_or_invalid_monitor"]} for _ in blocks
        ]
    evidence = []
    for block in blocks:
        try:
            process_rows, counter_rows = (
                [row for row in rows if block.started <= row[0][1] < block.ended]
                for rows in (processes, counters)
            )
            evidence.append(_telemetry(block, process_rows, counter_rows, adapters))
        except (ValueError, KeyError, TypeError):
            evidence.append({"verified": False, "reasons": ["invalid_block_counters"]})
    return digest, evidence


def _matches(block: Block, reference: Block) -> dict:
    matched = block.rows.keys() & reference.rows.keys()
    return {
        "compared": len(matched),
        "different_output_hashes": sum(
            block.rows[key]["output_sha256"] != reference.rows[key]["output_sha256"]
            for key in matched
        ),
        "different_outcomes": sum(
            any(
                block.rows[key][field] != reference.rows[key][field]
                for field in ("finish", "json", "schema")
            )
            for key in matched
        ),
    }


def _widths(blocks: list[Block], monitor: list[dict]) -> dict:
    grouped = {value: {} for value in sorted({block.width for block in blocks})}
    for block, evidence in zip(blocks, monitor, strict=True):
        stats = block.stats
        differences = _matches(block, blocks[0])
        checks = {
            "different_or_incomplete_workload": not stats["same_workload"],
            "error_or_timeout": stats["finish"]["error"] or stats["timeouts"],
            "width_not_reached": stats["peak_in_flight"] != block.width,
            "no_valid_requests": stats["valid"] == 0,
            "different_output_or_outcome_vs_one": differences["different_output_hashes"]
            or differences["different_outcomes"],
        }
        grouped[block.width][block.direction] = {
            **stats,
            "comparison_to_width_one_forward": differences,
            "measurement_issues": [issue for issue, failed in checks.items() if failed],
            "gpu": evidence,
        }
    results = {}
    for ceiling, entries in grouped.items():
        paired = entries.keys() == set(DIRECTIONS)
        count = sum(block["valid"] for block in entries.values())
        elapsed = sum(block["elapsed_s"] for block in entries.values())
        errors = {reason for block in entries.values() for reason in block["measurement_issues"]}
        if not paired:
            errors.add("missing_direction")
        results[ceiling] = {
            "blocks": entries,
            "elapsed_s": elapsed,
            "valid": count,
            "valid_per_min": count * 60 / elapsed,
            "measurement_issues": sorted(errors),
            "gpu_verified": paired and all(block["gpu"]["verified"] for block in entries.values()),
        }
    return results


def _best(results: dict, *, verified: bool) -> int | None:
    baseline = results[1]
    if baseline["measurement_issues"] or (verified and not baseline["gpu_verified"]):
        return None
    eligible = [1]
    for ceiling, result in results.items():
        if (
            ceiling == 1
            or result["measurement_issues"]
            or (verified and not result["gpu_verified"])
        ):
            continue
        if all(
            result["blocks"][direction]["valid_per_min"]
            > baseline["blocks"][direction]["valid_per_min"]
            for direction in DIRECTIONS
        ):
            eligible.append(ceiling)
    return max(eligible, key=lambda ceiling: (results[ceiling]["valid_per_min"], -ceiling))


def analyze(raw_path: Path, sha256: str, monitor: Path) -> dict:
    sha256 = sha256.lower()
    raw, allowed_widths = _open_capture(raw_path, sha256)
    pids, planned = _setup(raw)
    blocks = _blocks(raw, pids, planned, allowed_widths)
    map_digest, evidence = _monitor(monitor, blocks)
    results = _widths(blocks, evidence)
    return {
        "protocol": "g6-vulkan-matched-width-results-1",
        "capture_sha256": sha256,
        "adapter_map_sha256": map_digest,
        "device": vulkan.DEVICE,
        "engine": vulkan.ENGINE,
        "binary_sha256": raw["binary_sha256"],
        "workload_sha256": raw["workload_sha256"],
        "expected_requests_per_block": len(planned),
        "resident_model_pids": pids,
        "limits": {
            "min_dedicated_headroom_bytes": MIN_DEDICATED_FREE,
            "max_shared_bytes": MAX_SHARED,
            "max_card_cpu_sample_gap_s": MAX_PDH_GAP_S,
        },
        "best_measured_width": _best(results, verified=False),
        "best_eligible_width": _best(results, verified=True),
        "widths": {str(value): record for value, record in results.items()},
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    for option in ("raw", "monitor", "out"):
        parser.add_argument(f"--{option}", type=Path, required=True)
    parser.add_argument("--sha256", required=True)
    args = parser.parse_args()
    native.store_report(analyze(args.raw, args.sha256, args.monitor), args.out)


if __name__ == "__main__":
    main()
