import csv

import pytest

from . import replay_gpu


def test_archived_windows_bytes_bind_activity_and_reproduce_both_sweeps(tmp_path):
    replay_gpu.verify()
    replay_gpu._windows_files(tmp_path)
    monitor = tmp_path / "parallel"
    records = (monitor / "processes.csv").read_bytes()
    assert b"\r\n" in records
    altered = records.replace(b"g6-vulkan-runner", b"another-runner")
    assert altered != records
    (monitor / "processes.csv").write_bytes(altered)
    with pytest.raises(ValueError, match="executable"):
        replay_gpu._capture_receipts(monitor)


def test_guard_rejects_lost_coverage_and_host_memory_pressure(tmp_path):
    source = replay_gpu.GPU / "width-sweep.guard.csv"
    with source.open(encoding="utf8", newline="") as stream:
        rows = list(csv.DictReader(stream))
    path = tmp_path / "guard.csv"
    data = replay_gpu._json(replay_gpu.GPU / "width-sweep.json")
    start, stop = data["blocks"][0]["started_utc"], data["blocks"][-1]["ended_utc"]
    capacity = int(rows[0]["free_vram_bytes"]) + int(rows[0]["dedicated_bytes"])

    def check(records):
        with path.open("w", encoding="utf8", newline="") as output:
            writer = csv.DictWriter(output, fieldnames=rows[0].keys())
            writer.writeheader()
            writer.writerows(records)
        replay_gpu._guard(path, start, stop, capacity)

    check(rows)
    with pytest.raises(ValueError, match="span"):
        check(rows[:2])
    with pytest.raises(ValueError, match="cadence"):
        check([rows[0], rows[-1]])
    monitor = replay_gpu.GPU / "quick-paired"
    adapter = replay_gpu._json(replay_gpu.GPU / "sweep-metrics.json")
    device = adapter["widths"]["1"]["blocks"]["forward"]["gpu"]["adapter_instance"]
    changed = [dict(item, sample="1") for item in rows]
    with pytest.raises(ValueError, match="sample"):
        replay_gpu._paired_guard(changed, monitor, device, 4)
    changed = [dict(rows[0], utc=rows[-1]["utc"])]
    with pytest.raises(ValueError, match="stale"):
        replay_gpu._paired_guard(changed, monitor, device, 4)
    rows[len(rows) // 2]["free_ram_bytes"] = str(3 * 1024**3 - 1)
    with pytest.raises(ValueError, match="headroom"):
        check(rows)
