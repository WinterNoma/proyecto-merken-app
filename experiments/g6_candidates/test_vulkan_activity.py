import csv
import hashlib
import json
from datetime import UTC, datetime, timedelta

import pytest

from . import vulkan_activity as activity

START = datetime(2026, 12, 14, 22, tzinfo=UTC)
DIGEST = "b" * 64
LUID = "luid_0x00000000_0x0000fb50"
ADAPTER = LUID + "_phys_0"
OTHER = "luid_0x00000000_0x00011b9d_phys_0"


def at(seconds):
    return (START + timedelta(seconds=seconds)).isoformat()


def write(path, header, rows):
    with path.open("w", encoding="utf-8", newline="") as file:
        writer = csv.writer(file)
        writer.writerow(header)
        writer.writerows(rows)


def artifact(tmp_path, name="test-model", count=80):
    monitor = tmp_path / "parallel"
    monitor.mkdir()
    mapping = {
        "adapters": [
            {
                "adapter": "AMD Radeon RX 9070 XT",
                "luid": LUID,
                "software": False,
                "vendor_id": "0x1002",
                "device_id": "0x7550",
            },
            {
                "adapter": "Microsoft Basic Render Driver",
                "luid": OTHER.removesuffix("_phys_0"),
                "software": True,
            },
        ]
    }
    (tmp_path / "adapter-map.json").write_text(json.dumps(mapping), encoding="utf-8")
    if count == 80:
        progress = [f"{name} {position} / 80" for position in range(10, 81, 10)]
    else:
        progress = [
            f"{name} {position} / 104 episodes {position * 2} calls" for position in range(1, 105)
        ]
    events = [f"{name} ready", *progress, f"{name} {DIGEST}", "exit 0"]
    path = tmp_path / "capture.cpu.csv"
    write(
        path,
        activity.EVENT_COLUMNS,
        [(at(index + 0.004), 1, 125, 1000, 87.5, event) for index, event in enumerate(events)],
    )
    execution = {
        "pid": 3145,
        "layers": 29,
        "log_sha256": "a" * 64,
        "started_utc": at(0),
        "finished_utc": at(len(progress)),
    }
    executable = "g6-candidates-runner" if name == "aion" else "g6-vulkan-runner"
    write(
        monitor / "processes.csv",
        activity.PROCESS_COLUMNS,
        [(2, at(2), 3145, executable), (3, at(3), 3145, executable)],
    )
    counters = [
        (
            2,
            at(2),
            "gpu engine/utilization percentage",
            f"pid_3145_{ADAPTER}_eng_2_engtype_compute 0",
            20,
            0,
        ),
        (
            2,
            at(2),
            "gpu engine/utilization percentage",
            f"pid_3145_{ADAPTER}_eng_3_engtype_compute 1",
            41,
            0,
        ),
        (
            2,
            at(2),
            "gpu engine/utilization percentage",
            f"pid_3145_{OTHER}_eng_2_engtype_compute 0",
            99,
            0,
        ),
        (
            2,
            at(2),
            "gpu engine/utilization percentage",
            f"pid_4545_{ADAPTER}_eng_2_engtype_compute 0",
            100,
            0,
        ),
        (2, at(2), "gpu process memory/dedicated usage", f"pid_3145_{ADAPTER}", 100, 0),
        (2, at(2), "gpu process memory/shared usage", f"pid_3145_{ADAPTER}", 10, 0),
        (2, at(2), "gpu adapter memory/dedicated usage", ADAPTER, 450, 0),
        (2, at(2), "gpu adapter memory/shared usage", ADAPTER, 50, 0),
        (2, at(2), "processor/% processor time", "_total", 97, 0),
        (
            3,
            at(3),
            "gpu engine/utilization percentage",
            f"pid_3145_{ADAPTER}_eng_2_engtype_compute 0",
            0,
            0,
        ),
        (
            3,
            at(3),
            "gpu engine/utilization percentage",
            f"pid_3145_{ADAPTER}_eng_3_engtype_compute 1",
            "",
            3221228486,
        ),
    ]
    write(monitor / "counters.csv", activity.COUNTER_COLUMNS, counters)
    return name, DIGEST, execution, path, monitor


@pytest.mark.parametrize(("name", "count", "calls"), [("test-model", 80, None), ("aion", 104, 208)])
def test_verifies_both_event_formats_and_live_monitor(tmp_path, name, count, calls):
    args = artifact(tmp_path, name, count)
    before = activity.verify(*args, expected_items=count)
    with (args[-1] / "counters.csv").open("ab") as file:
        file.write(f"90,{at(250)},processor/% processor time,_total,99,0\n91,".encode())
    with (args[-1] / "processes.csv").open("ab") as file:
        file.write(f"90,{at(250)},3145,unused\n91,".encode())
    assert activity.verify(*args, expected_items=count) == before
    assert before["completed_items"] == count
    assert before["recorded_dialogue_calls"] == calls
    assert before["positive_compute_samples"] == 1
    assert before["peak_compute_pct"] == 41
    assert before["peak_pid_dedicated_bytes"] == 100
    assert before["peak_pid_shared_bytes"] == 10
    assert before["peak_adapter_dedicated_bytes"] == 450
    assert before["peak_adapter_shared_bytes"] == 50
    assert before["peak_host_cpu_pct"] == 97
    assert before["events_sha256"] == hashlib.sha256(args[-2].read_bytes()).hexdigest()
    assert str(tmp_path) not in json.dumps(before)


def test_contrast_default_rejects_dialogue_receipt(tmp_path):
    args = artifact(tmp_path, "aion", 104)
    with pytest.raises(ValueError, match="progress for 80 contrast items"):
        activity.verify(*args)


def test_dialogue_rejects_contrast_receipt(tmp_path):
    args = artifact(tmp_path)
    with pytest.raises(ValueError, match="progress for 104 dialogue episodes"):
        activity.verify(*args, expected_items=104)


def test_expected_size_must_identify_an_experiment(tmp_path):
    args = artifact(tmp_path)
    with pytest.raises(ValueError, match="expected_items must be 80"):
        activity.verify(*args, expected_items=81)


def test_dialogue_rejects_a_progress_row_with_wrong_denominator(tmp_path):
    args = artifact(tmp_path, "aion", 104)
    path = args[-2]
    path.write_bytes(path.read_bytes().replace(b"50 / 104 episodes", b"50 / 80 episodes"))
    with pytest.raises(ValueError, match="unordered experiment progress"):
        activity.verify(*args, expected_items=104)


@pytest.mark.parametrize(
    ("original", "tampered", "reason"),
    [
        ("test-model ready", "other ready", "ready"),
        ("test-model 20 / 80", "test-model 10 / 80", "progress"),
        ("test-model 30 / 80", "test-model 30 / 104", "progress"),
        ("test-model 80 / 80", "other 80 / 80", "progress"),
        (DIGEST, "c" * 64, "closing digest"),
        ("exit 0", "exit 1", "exit"),
    ],
)
def test_rejects_changed_event_receipt(tmp_path, original, tampered, reason):
    args = artifact(tmp_path)
    path = args[-2]
    path.write_bytes(path.read_bytes().replace(original.encode(), tampered.encode()))
    with pytest.raises(ValueError, match=reason):
        activity.verify(*args)


@pytest.mark.parametrize(
    ("receipt", "reason"),
    [({"started_utc": at(-1)}, "GPU start"), ({"finished_utc": at(7.5)}, "GPU finish")],
)
def test_rejects_events_unbound_in_time(tmp_path, receipt, reason):
    args = artifact(tmp_path)
    args[2].update(receipt)
    with pytest.raises(ValueError, match=reason):
        activity.verify(*args)


@pytest.mark.parametrize(
    ("path", "needle", "replacement", "failure"),
    [
        ("processes.csv", "3145,g6-vulkan-runner", "3145,other", "wrong executable"),
        ("processes.csv", "3145,g6-vulkan-runner", "9934,g6-vulkan-runner", "positive compute"),
        ("counters.csv", f"pid_3145_{ADAPTER}_eng_", f"pid_3145_{OTHER}_eng_", "positive compute"),
        (
            "counters.csv",
            "processor/% processor time",
            "uncounted metric",
            "missing GPU memory or host CPU",
        ),
    ],
)
def test_rejects_wrong_process_adapter_or_missing_counter(
    tmp_path, path, needle, replacement, failure
):
    args = artifact(tmp_path)
    file = args[-1] / path
    file.write_bytes(file.read_bytes().replace(needle.encode(), replacement.encode()))
    with pytest.raises(ValueError, match=failure):
        activity.verify(*args)


def test_rejects_partial_monitor_row_inside_generation(tmp_path):
    args = artifact(tmp_path)
    with (args[-1] / "counters.csv").open("ab") as file:
        file.write(f"90,{at(250)},processor/% processor time,_total,99,0\n".encode())
        file.write(f"4,{at(4)},gpu".encode())
    with pytest.raises(ValueError, match="partial monitor row"):
        activity.verify(*args)


def test_rejects_reused_sample_number_at_different_time(tmp_path):
    args = artifact(tmp_path)
    path = args[-1] / "counters.csv"
    original = f"3,{at(3)},gpu".encode()
    replacement = f"2,{at(3)},gpu".encode()
    path.write_bytes(path.read_bytes().replace(original, replacement))
    with pytest.raises(ValueError, match="unordered monitor samples"):
        activity.verify(*args)


def test_digest_changes_when_selected_rows_change(tmp_path):
    args = artifact(tmp_path)
    before = activity.verify(*args)
    path = args[-1] / "counters.csv"
    path.write_bytes(
        path.read_bytes().replace(b"_engtype_compute 1,41,0", b"_engtype_compute 1,31,0")
    )
    after = activity.verify(*args)
    assert after["monitor_rows_sha256"] != before["monitor_rows_sha256"]
    assert after["peak_compute_pct"] == 31
