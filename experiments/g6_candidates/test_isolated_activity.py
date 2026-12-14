import pytest

from . import isolated_activity as probe
from .test_vulkan_activity import ADAPTER, artifact, at, write


def _sample(device: str):
    return {
        "spec": {"device": device},
        "execution": {"pid": 3145, "measured_utc": at(1), "last_reply_utc": at(4)},
    }


def test_rejects_another_observed_runner_during_timed_requests(tmp_path):
    *_, monitor = artifact(tmp_path)
    report = probe._activity(_sample("vulkan"), monitor)
    assert report["process_samples"] == 2 and report["positive_compute"] == 1
    assert report["peak_dedicated_bytes"] == 100 and report["peak_shared_bytes"] == 10
    with (monitor / "processes.csv").open("a", encoding="utf8", newline="") as stream:
        stream.write(f"3,{at(3)},789,g6-b13171-cpu\n")
    with pytest.raises(ValueError, match="another observed process"):
        probe._activity(_sample("vulkan"), monitor)


def test_cpu_receipt_must_not_show_gpu_compute_for_the_process(tmp_path):
    *_, monitor = artifact(tmp_path)
    write(
        monitor / "processes.csv",
        probe.pdh.PROCESS_COLUMNS,
        [(2, at(2), 3145, "g6-b13171-cpu")],
    )
    with pytest.raises(ValueError, match="GPU compute observed"):
        probe._activity(_sample("cpu"), monitor)
    write(
        monitor / "counters.csv",
        probe.pdh.COUNTER_COLUMNS,
        [(2, at(2), "processor/% processor time", "_total", 37, 0)],
    )
    assert probe._activity(_sample("cpu"), monitor) == {
        "process_samples": 1,
        "max_gap_s": 2,
        "host_cpu_pct": {"n": 1, "median": 37, "p95": 37},
    }
    counters = monitor / "counters.csv"
    with counters.open("a", encoding="utf8", newline="") as stream:
        stream.write(f"3,{at(3)},processor/% processor time,_total,56,0\n")
    with pytest.raises(ValueError, match="process receipt"):
        probe._activity(_sample("cpu"), monitor)
    with counters.open("a", encoding="utf8", newline="") as stream:
        stream.write(
            f"3,{at(3)},gpu engine/utilization percentage,"
            f"pid_3145_{ADAPTER}_eng_2_engtype_compute 0,18,0\n"
        )
    with pytest.raises(ValueError, match="GPU compute observed"):
        probe._activity(_sample("cpu"), monitor)


def test_isolated_measurement_requires_coverage_until_the_final_response(tmp_path):
    *_, monitor = artifact(tmp_path)
    sample = _sample("vulkan")
    sample["execution"]["last_reply_utc"] = at(60)
    with pytest.raises(ValueError, match="coverage gap"):
        probe._activity(sample, monitor)
