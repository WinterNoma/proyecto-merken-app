"""Reconcile isolated b13171 captures with external process and Radeon samples."""

import argparse
from pathlib import Path

from experiments.g6 import bank, native, stats

from . import isolated, vulkan, vulkan_dialogue_score, width_results
from . import vulkan_activity as pdh


def _coverage(execution: dict, processes: dict, counters: list) -> dict:
    cpu = {}
    for key, (label, instance, value, status), _ in counters:
        if label != "processor/% processor time" or instance != "_total":
            continue
        if key not in processes or key in cpu:
            raise ValueError("missing or duplicate process receipt for a CPU reading")
        if status in ("0", "1"):
            cpu[key] = pdh._number(value, 100)
    if not cpu:
        raise ValueError("missing CPU samples")
    stamps = [
        pdh._utc(execution["measured_utc"]),
        *(t for _, t in cpu),
        pdh._utc(execution["last_reply_utc"]),
    ]
    gap = max((b - a).total_seconds() for a, b in zip(stamps, stamps[1:]))
    if gap > width_results.MAX_PDH_GAP_S:
        raise ValueError("too long a coverage gap for the measurement")
    return {
        "process_samples": len(processes),
        "max_gap_s": gap,
        "host_cpu_pct": stats.timing(cpu.values()),
    }


def _process(execution: dict, monitor: Path, device: str) -> tuple[dict, list]:
    start = pdh._utc(execution["measured_utc"])
    end = pdh._utc(execution["last_reply_utc"])
    binary = vulkan.EXECUTABLE if device == "vulkan" else isolated.CPU_BINARY
    pid = execution["pid"]
    observed = list(pdh._monitor_rows(monitor / "processes.csv", pdh.PROCESS_COLUMNS, start, end))
    if not observed or any(fields != [str(pid), Path(binary).stem] for _, fields, _ in observed):
        raise ValueError("missing runner or another observed process during measurement")
    selected = {key: raw for key, _, raw in observed}
    if len(observed) != len(selected):
        raise ValueError("duplicate process samples")
    counters = list(pdh._monitor_rows(monitor / "counters.csv", pdh.COUNTER_COLUMNS, start, end))
    return selected, counters


def _activity(data: dict, monitor: Path) -> dict:
    execution, device = data["execution"], data["spec"]["device"]
    processes, counters = _process(execution, monitor, device)
    pid = execution["pid"]
    if device == "cpu":
        for _, (counter, instance, value, status), _ in counters:
            match = pdh.PID_COMPUTE.fullmatch(instance)
            if (
                match
                and int(match[1]) == pid
                and counter == "gpu engine/utilization percentage"
                and status in {"0", "1"}
                and pdh._number(value, 100) > 0
            ):
                raise ValueError("GPU compute observed on CPU runner")
        return _coverage(execution, processes, counters)
    result = _coverage(execution, processes, counters)
    adapters, _ = pdh._adapter_map(monitor.parent / "adapter-map.json")
    adapter, compute = pdh._compute_rows(counters, processes, adapters, pid)
    samples = pdh._metrics(counters, processes, adapter, pid)
    return {
        **result,
        "adapter": adapter,
        "positive_compute": len({key for (key, _), (v, _) in compute.items() if v > 0}),
        "peak_dedicated_bytes": max(v for v, _ in samples["pid_dedicated_bytes"].values()),
        "peak_shared_bytes": max(v for v, _ in samples["pid_shared_bytes"].values()),
    }


def report(folder: Path, monitor: Path, *, verify_startup: bool) -> dict:
    captures = []
    digests = {}
    for name, device in isolated.ORDER:
        tag = f"{name}-{device}"
        path = folder / f"{tag}.json"
        payload = path.read_bytes()
        if not payload.endswith(b"\n"):
            raise ValueError("partial timing capture")
        data = bank.decode(payload.decode("utf8"))
        if verify_startup:
            log = path.with_suffix(".startup.log").read_bytes().decode("utf8")
            receipt = isolated._receipt(device, log)
            if any(data["execution"][key] != value for key, value in receipt.items()):
                raise ValueError("different native startup receipt")
        captures.append(data)
        digests[tag] = bank.digest(payload)
    results = isolated.compare(captures)
    activity = {tag: _activity(data, monitor) for tag, data in zip(digests, captures, strict=True)}
    return {"capture_sha256": digests, "activity": activity, **results}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    for flag in ("folder", "monitor", "out"):
        parser.add_argument(f"--{flag}", type=Path, required=True)
    args = parser.parse_args()
    data = report(args.folder, args.monitor, verify_startup=True)
    if vulkan_dialogue_score.LOCAL_PATH.search(bank.encoded(data)):
        raise ValueError("unexpected local path in report")
    native.store_report(data, args.out)


if __name__ == "__main__":
    main()
