"""Bind sealed Vulkan experiment events to the matching Radeon performance samples."""

import csv
import hashlib
import io
import json
import math
import re
from datetime import UTC, datetime, timedelta
from pathlib import Path

DEVICE = "AMD Radeon RX 9070 XT"
EVENT_COLUMNS = ("utc", "elapsed_s", "idle_ticks", "total_ticks", "cpu_total_pct", "event")
PROCESS_COLUMNS = ("sample", "utc", "pid", "executable")
COUNTER_COLUMNS = ("sample", "utc", "counter", "instance", "value", "status")
SHA256 = re.compile(r"[0-9a-f]{64}")
LUID = r"luid_0x[0-9a-f]{8}_0x[0-9a-f]{8}"
PID_COMPUTE = re.compile(rf"pid_(\d+)_({LUID}_phys_\d+)_eng_\d+_engtype_compute(?: \d+)?")
EPISODE = re.compile(r"(\d+) / 104 episodes (\d+) calls")
# The parent timestamps stdout receipt after the child's ready and final reply timestamps.
RECEIPT_DELAY = timedelta(milliseconds=100)


def _utc(value: str) -> datetime:
    try:
        timestamp = datetime.fromisoformat(value)
    except (TypeError, ValueError):
        raise ValueError("expected an ISO timestamp in UTC") from None
    if timestamp.tzinfo != UTC:
        raise ValueError("expected an ISO timestamp in UTC")
    return timestamp


def _digest(content: bytes) -> str:
    return hashlib.sha256(content).hexdigest()


def _valid_digest(value: object) -> bool:
    return isinstance(value, str) and SHA256.fullmatch(value) is not None


def _execution(values: dict) -> tuple[int, datetime, datetime]:
    if values.keys() != {"pid", "layers", "log_sha256", "started_utc", "finished_utc"}:
        raise ValueError("unexpected Vulkan execution metadata")
    if any(type(values[field]) is not int or values[field] <= 0 for field in ("pid", "layers")):
        raise ValueError("expected a process ID and positive layer count")
    if not _valid_digest(values["log_sha256"]):
        raise ValueError("invalid Vulkan log digest")
    utc_values = [values[field] for field in ("started_utc", "finished_utc")]
    if any(not isinstance(value, str) or not value.endswith("+00:00") for value in utc_values):
        raise ValueError("execution requires an explicit UTC offset")
    started, finished = map(_utc, utc_values)
    if finished <= started:
        raise ValueError("expected a positive generation window")
    return values["pid"], started, finished


def _count_progress(events: list[str], name: str, expected_items: int) -> int | None:
    if expected_items == 80:
        if events != [f"{name} {count} / 80" for count in range(10, 81, 10)]:
            raise ValueError("expected ordered progress for 80 contrast items")
        return None
    if len(events) != expected_items:
        raise ValueError("expected complete progress for 104 dialogue episodes")
    calls = 0
    for position, event in enumerate(events, 1):
        fields = EPISODE.fullmatch(event.removeprefix(name + " "))
        if not event.startswith(name + " ") or fields is None or int(fields[1]) != position:
            raise ValueError("incomplete or unordered experiment progress")
        if int(fields[2]) < calls:
            raise ValueError("unordered recorded calls")
        calls = int(fields[2])
    if calls == 0:
        raise ValueError("no recorded dialogue calls")
    return calls


def _number(value: str, upper: float | None = None) -> float:
    converted = float(value)
    if not math.isfinite(converted) or converted < 0 or (upper is not None and converted > upper):
        raise ValueError("invalid nonnegative metric")
    return converted


def _events(
    name: str,
    digest: str,
    path: Path,
    started: datetime,
    finished: datetime,
    expected_items: int,
) -> tuple[dict, datetime]:
    content = path.read_bytes()
    if not content.endswith(b"\n"):
        raise ValueError("incomplete experiment CSV")
    with io.StringIO(content.decode("utf-8-sig"), newline="") as source:
        reader = csv.reader(source, strict=True)
        if tuple(next(reader, ())) != EVENT_COLUMNS:
            raise ValueError("unexpected experiment CSV columns")
        times = []
        events = []
        for utc, elapsed, idle, total, cpu, event in reader:
            moment = _utc(utc)
            if times and moment <= times[-1]:
                raise ValueError("unordered experiment timestamps")
            _number(elapsed)
            if not 0 <= int(idle) <= int(total):
                raise ValueError("invalid experiment CPU ticks")
            _number(cpu, 100)
            times.append(moment)
            events.append(event)
    if len(events) < 4 or events[0] != f"{name} ready":
        raise ValueError("missing ready event")
    if events[-2:] != [f"{name} {digest}", "exit 0"]:
        raise ValueError("unexpected closing digest or exit")
    calls = _count_progress(events[1:-2], name, expected_items)
    ready, last_progress = times[0], times[-3]
    if not started <= ready <= started + RECEIPT_DELAY:
        raise ValueError("ready is outside the recorded GPU start")
    if not times[-4] < finished <= last_progress <= finished + RECEIPT_DELAY:
        raise ValueError("final progress is outside the recorded GPU finish")
    return {
        "events_sha256": _digest(content),
        "completed_items": expected_items,
        "recorded_dialogue_calls": calls,
        "ready_utc": ready.isoformat(),
        "final_progress_utc": last_progress.isoformat(),
        "closed_utc": times[-1].isoformat(),
    }, ready


def _adapter_map(path: Path) -> tuple[dict[str, dict], str]:
    original = path.read_bytes()
    records = json.loads(original.decode("utf-8-sig"))["adapters"]
    available = {}
    seen = set()
    for adapter in records:
        luid = adapter["luid"].lower()
        if not re.fullmatch(LUID, luid) or luid in seen:
            raise ValueError("invalid or duplicate adapter LUID")
        seen.add(luid)
        if (
            adapter["adapter"] == DEVICE
            and adapter["software"] is False
            and adapter["vendor_id"] == "0x1002"
            and adapter["device_id"] == "0x7550"
        ):
            available[luid] = adapter
    if not available:
        raise ValueError("Radeon missing from DXGI adapter map")
    return available, _digest(original)


def _row(raw: bytes) -> list[str]:
    return next(csv.reader([raw.decode("utf-8")], strict=True))


def _monitor_rows(path: Path, columns: tuple[str, ...], start: datetime, finish: datetime):
    with path.open("rb") as source:
        if tuple(_row(source.readline())) != columns:
            raise ValueError("unexpected monitor CSV columns")
        previous_time = None
        previous_sample = None
        for raw in source:
            fields = raw.split(b",", 2)
            if not raw.endswith(b"\n"):
                partial_time = (
                    _utc(fields[1].decode("ascii")) if len(fields) == 3 else previous_time
                )
                if partial_time is None or partial_time <= finish:
                    raise ValueError("partial monitor row may overlap generation")
                break
            if len(fields) < 3:
                raise ValueError("missing monitor timestamp")
            timestamp = _utc(fields[1].decode("ascii"))
            previous_time = timestamp
            if not start <= timestamp <= finish:
                continue
            row = _row(raw)
            if len(row) != len(columns):
                raise ValueError("incomplete monitor row in generation")
            sample = int(row[0])
            if sample <= 0:
                raise ValueError("invalid monitor sample number")
            key = (sample, timestamp)
            if previous_sample is not None and key != previous_sample:
                if sample <= previous_sample[0] or timestamp <= previous_sample[1]:
                    raise ValueError("unordered monitor samples in generation")
            previous_sample = key
            yield key, row[2:], raw


def _process_samples(monitor: Path, pid: int, runner: str, start: datetime, finish: datetime):
    samples = {}
    path = monitor / "processes.csv"
    for key, (recorded_pid, executable), raw in _monitor_rows(path, PROCESS_COLUMNS, start, finish):
        if int(recorded_pid) != pid:
            continue
        if executable != runner or key in samples:
            raise ValueError("wrong executable or duplicate process sample")
        samples[key] = raw
    return samples


def _compute_rows(rows: list, process_samples: dict, adapters: dict, pid: int) -> tuple[str, dict]:
    available = {}
    for key, (counter, instance, value, status), raw in rows:
        if counter != "gpu engine/utilization percentage" or status not in {"0", "1"}:
            continue
        match = PID_COMPUTE.fullmatch(instance)
        if match is None or int(match[1]) != pid or key not in process_samples:
            continue
        adapter = match[2]
        if adapter.rsplit("_phys_", 1)[0] not in adapters:
            continue
        percent = _number(value, 100)
        entries = available.setdefault(adapter, {})
        entry = (key, instance)
        if entry in entries:
            raise ValueError("duplicate GPU engine sample")
        entries[entry] = (percent, raw)
    active = [
        adapter for adapter, entries in available.items() if any(v > 0 for v, _ in entries.values())
    ]
    if len(active) != 1:
        raise ValueError("expected positive compute activity on one mapped Radeon")
    adapter = active[0]
    return adapter, available[adapter]


def _metrics(rows: list, samples: dict, adapter: str, pid: int) -> dict:
    labels = {
        ("gpu process memory/dedicated usage", f"pid_{pid}_{adapter}"): "pid_dedicated_bytes",
        ("gpu process memory/shared usage", f"pid_{pid}_{adapter}"): "pid_shared_bytes",
        ("gpu adapter memory/dedicated usage", adapter): "adapter_dedicated_bytes",
        ("gpu adapter memory/shared usage", adapter): "adapter_shared_bytes",
        ("processor/% processor time", "_total"): "host_cpu_pct",
    }
    metrics = {}
    for key, (counter, instance, value, status), raw in rows:
        label = labels.get((counter, instance))
        if label is None or status not in {"0", "1"}:
            continue
        if label.startswith("pid_") and key not in samples:
            continue
        entries = metrics.setdefault(label, {})
        if key in entries:
            raise ValueError("duplicate GPU memory or CPU sample")
        numeric = _number(value, 100) if label == "host_cpu_pct" else int(value)
        if numeric < 0:
            raise ValueError("negative GPU memory sample")
        entries[key] = (numeric, raw)
    if len(metrics) != len(labels):
        raise ValueError("missing GPU memory or host CPU samples")
    return metrics


def _sample_digest(processes: dict, counters: set[bytes], ordered_rows: list) -> str:
    digest = hashlib.sha256(b"processes.csv\n")
    for raw in processes.values():
        digest.update(raw)
    digest.update(b"counters.csv\n")
    for _, _, raw in ordered_rows:
        if raw in counters:
            digest.update(raw)
    return digest.hexdigest()


def verify(
    name: str,
    digest: str,
    execution: dict,
    intervals: Path,
    monitor: Path,
    *,
    expected_items: int = 80,
) -> dict:
    """Verify closed stdout events and process-matched Windows Radeon counter samples."""
    if not isinstance(name, str) or not re.fullmatch(r"[a-z0-9][a-z0-9-]*", name):
        raise ValueError("invalid experiment name")
    if not _valid_digest(digest):
        raise ValueError("invalid capture digest")
    if type(expected_items) is not int or expected_items not in (80, 104):
        raise ValueError("expected_items must be 80 contrasts or 104 dialogue episodes")
    pid, started, finished = _execution(execution)
    events, ready = _events(name, digest, intervals, started, finished, expected_items)
    adapters, map_digest = _adapter_map(monitor.parent / "adapter-map.json")
    runner = "g6-candidates-runner" if name == "aion" else "g6-vulkan-runner"
    samples = _process_samples(monitor, pid, runner, ready, finished)
    rows = list(_monitor_rows(monitor / "counters.csv", COUNTER_COLUMNS, ready, finished))
    adapter, compute = _compute_rows(rows, samples, adapters, pid)
    metrics = _metrics(rows, samples, adapter, pid)
    positive = {key for (key, _), (percent, _) in compute.items() if percent > 0}
    selected = {raw for _, raw in compute.values()}
    selected.update(raw for entries in metrics.values() for _, raw in entries.values())
    return {
        "name": name,
        "capture_sha256": digest,
        **execution,
        **events,
        "executable": runner,
        "adapter": DEVICE,
        "adapter_instance": adapter,
        "adapter_map_sha256": map_digest,
        "monitor_rows_sha256": _sample_digest(samples, selected, rows),
        "process_samples": len(samples),
        "positive_compute_samples": len(positive),
        "first_positive_compute_utc": min(moment for _, moment in positive).isoformat(),
        "last_positive_compute_utc": max(moment for _, moment in positive).isoformat(),
        "peak_compute_pct": max(percent for percent, _ in compute.values()),
        "peak_pid_dedicated_bytes": max(v for v, _ in metrics["pid_dedicated_bytes"].values()),
        "peak_pid_shared_bytes": max(v for v, _ in metrics["pid_shared_bytes"].values()),
        "peak_adapter_dedicated_bytes": max(
            v for v, _ in metrics["adapter_dedicated_bytes"].values()
        ),
        "peak_adapter_shared_bytes": max(v for v, _ in metrics["adapter_shared_bytes"].values()),
        "peak_host_cpu_pct": max(v for v, _ in metrics["host_cpu_pct"].values()),
    }
