import csv
import json
from datetime import UTC, datetime, timedelta

import pytest

from experiments.g6 import bank

from . import protocol, vulkan, width
from . import vulkan_activity as pdh
from . import width_results as result

UTC_START = datetime(2026, 12, 14, 22, tzinfo=UTC)
LUID = "luid_0x00000000_0x0000fb50"
ADAPTER = f"{LUID}_phys_0"
FOREIGN = "luid_0x00000000_0x00011b9d_phys_0"
HASH = "a" * 64


def utc(seconds):
    return (UTC_START + timedelta(seconds=seconds)).isoformat()


def request(name, pid, case, phrase, start, record):
    content = width.payload(record["template"], case, phrase)
    return {
        "model": name,
        "pid": pid,
        "id": case,
        "input_sha256": protocol.fingerprint(content),
        "started_utc": utc(start),
        "ended_utc": utc(start + 2),
        "started_ns": start * 10**9,
        "ended_ns": (start + 2) * 10**9,
        **width.trace_result(
            {
                "output": '{"hechos":[],"intencion":[]}',
                "finish": "eog",
                "error": None,
                "input_tokens": 12,
                "output_tokens": 4,
            }
        ),
    }


def write_csv(path, header, rows):
    with path.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(header)
        writer.writerows(rows)


def write_monitor(monitor, samples):
    processes, counters = [], []
    for index, (moment, pids) in enumerate(samples.items(), 1):
        key = index, utc(moment)
        processes.extend((*key, pid, result.RUNNER) for pid in pids)
        counters.extend(
            (
                *key,
                "gpu engine/utilization percentage",
                f"pid_{pid}_{ADAPTER}_eng_2_engtype_compute 0",
                10,
                0,
            )
            for pid in pids
        )
        counters.extend(
            [
                (*key, "gpu adapter memory/dedicated usage", ADAPTER, 8 * result.GIB, 0),
                (*key, "gpu adapter memory/shared usage", ADAPTER, 1234, 0),
                (*key, "processor/% processor time", "_total", 72.1, 0),
            ]
        )
    write_csv(monitor / "processes.csv", pdh.PROCESS_COLUMNS, processes)
    write_csv(monitor / "counters.csv", pdh.COUNTER_COLUMNS, counters)


@pytest.fixture
def artifact(tmp_path):
    raw = {
        "protocol": "g6-vulkan-matched-width-1",
        "engine": vulkan.ENGINE,
        "device": vulkan.DEVICE,
        "binary_sha256": vulkan._hashes()[vulkan.EXECUTABLE],
        "grammar_sha256": bank.file_digest(width.GRAMMAR),
        "models": list(width.MODELS),
        "resident_target": len(width.MODELS),
        "cases_per_model_per_block": len(width.MEASURED),
        "started_utc": utc(0),
        "closed": True,
        "stage": "close",
        "residents": {},
        "warmup": [],
        "blocks": [],
    }
    records = {name: protocol.model_record(name) for name in width.MODELS}
    for offset, (name, phrase) in enumerate(zip(width.MODELS, width.WARMUP, strict=True)):
        record = records[name]
        pid = 101 + offset
        raw["residents"][name] = {
            "pid": pid,
            "layers": 1,
            "receipt_sha256": HASH,
            "model_sha256": record["sha256"],
            "model_bytes": record["bytes"],
            "ready_utc": utc(1),
        }
        raw["warmup"].append(request(name, pid, "warmup", phrase, 2 + offset * 2, record))
    monitor = tmp_path / "parallel"
    monitor.mkdir()
    adapter_map = {
        "adapters": [
            {
                "adapter": vulkan.DEVICE,
                "luid": LUID,
                "software": False,
                "vendor_id": "0x1002",
                "device_id": "0x7550",
                "dedicated_video_bytes": 16 * result.GIB,
            }
        ],
    }
    (tmp_path / "adapter-map.json").write_text(json.dumps(adapter_map), encoding="utf-8")
    path = tmp_path / "width-matched.json"

    def build(*, width_two_reverse_overlap=2, brake=True, capture_protocol=None):
        start = 20
        samples = {}
        if capture_protocol is not None:
            raw["protocol"] = capture_protocol
        widths = width.widths_for(raw["protocol"])
        if brake:
            widths = tuple(ceiling for ceiling in widths if ceiling <= 4)
        raw["reverse_plan"] = list(reversed(widths))
        raw["ascent_stop"] = None
        sweep = [("forward", ceiling) for ceiling in widths]
        sweep.extend(("reverse", ceiling) for ceiling in reversed(widths))
        for direction, ceiling in sweep:
            models = width.MODELS if direction == "forward" else width.MODELS[::-1]
            cases = list(enumerate(width.MEASURED, 1))
            if direction == "reverse":
                cases.reverse()
            work = [(name, case, phrase) for case, phrase in cases for name in models]
            overlap = (
                width_two_reverse_overlap if ceiling == 2 and direction == "reverse" else ceiling
            )
            rows = []
            for offset, (name, case, phrase) in enumerate(work):
                spacing = 12 if brake and ceiling == 4 else 2
                moment = start + spacing * (offset // overlap)
                pid = raw["residents"][name]["pid"]
                rows.append(request(name, pid, f"W{case:02}", phrase, moment, records[name]))
                samples.setdefault(moment + 0.5, []).append(pid)
            raw["blocks"].append(
                {
                    "width": ceiling,
                    "direction": direction,
                    "rows": rows,
                    "valid_per_min": 999,
                    "peak_in_flight": 999,
                }
            )
            if brake and (direction, ceiling) == ("forward", 4):
                raw["ascent_stop"] = {
                    "reason": "valid_rate_drop",
                    "width": 4,
                    "valid_per_min": len(rows) * 60 / (moment + 2 - start),
                    "best_width": 2,
                    "best_valid_per_min": 60.0,
                    "max_drop_fraction": width.MAX_RATE_DROP,
                }
            start = moment + 3
        raw["ended_utc"] = utc(start)
        declared = sorted(
            (row["model"], row["id"], row["input_sha256"]) for row in raw["blocks"][0]["rows"]
        )
        raw["workload_sha256"] = bank.digest(bank.encoded(declared).encode())
        write_monitor(monitor, samples)
        return raw

    def analyze():
        path.write_bytes((bank.encoded(raw) + "\n").encode("utf-8"))
        return result.analyze(path, bank.file_digest(path), monitor)

    return build, analyze, path, monitor


def test_recounts_overlap_and_requires_complete_matched_blocks(artifact):
    build, analyze, path, monitor = artifact
    build()
    report = analyze()
    assert report["best_measured_width"] == report["best_eligible_width"] == 2
    assert report["expected_requests_per_block"] == 36
    assert report["widths"]["1"]["valid_per_min"] == 30
    assert report["widths"]["2"]["valid_per_min"] == 60
    block = report["widths"]["2"]["blocks"]["reverse"]
    assert block["peak_in_flight"] == block["mean_in_flight"] == 2
    assert block["gpu"]["active_processes_observed"] == 6
    assert block["gpu"]["peak_positive_compute_pids_sampled"] == 2
    assert block["gpu"]["peak_host_cpu_pct"] == pytest.approx(72.1)
    assert block["gpu"]["min_dedicated_headroom_bytes"] == 8 * result.GIB
    assert str(path.parent) not in json.dumps(report)
    with (monitor / "counters.csv").open("ab") as stream:
        stream.write(f"10000,{utc(2000)},processor/% processor time,_total,99,0\n10001,".encode())
    assert analyze() == report


@pytest.mark.parametrize("defect", ["schema", "output", "timeout", "missing_case"])
def test_rejects_a_fast_but_unmatched_block(artifact, defect):
    build, analyze, _, _ = artifact
    raw = build()
    blocks = raw["blocks"]
    reverse_two = next(
        block for block in blocks if (block["direction"], block["width"]) == ("reverse", 2)
    )
    row = reverse_two["rows"][0]
    if defect == "schema":
        row["schema"] = False
    elif defect == "output":
        row["output_sha256"] = HASH
    elif defect == "timeout":
        row.update(timed_out=True, finish="error", failure="native")
    else:
        reverse_two["rows"].pop()
    report = analyze()
    assert report["widths"]["2"]["valid_per_min"] > report["widths"]["1"]["valid_per_min"]
    assert report["widths"]["2"]["measurement_issues"]
    assert report["best_measured_width"] == report["best_eligible_width"] == 1


def test_declared_peak_cannot_override_the_actual_request_peak(artifact):
    build, analyze, _, _ = artifact
    build(width_two_reverse_overlap=1)
    report = analyze()
    assert report["widths"]["2"]["valid_per_min"] > report["widths"]["1"]["valid_per_min"]
    assert report["widths"]["2"]["blocks"]["reverse"]["peak_in_flight"] == 1
    assert report["widths"]["2"]["measurement_issues"] == ["width_not_reached"]
    assert report["best_eligible_width"] == 1


@pytest.mark.parametrize("foreign", ["executable", "adapter", "one_pid", "memory"])
def test_unverified_gpu_evidence_cannot_select_a_width(artifact, foreign):
    build, analyze, _, monitor = artifact
    build()
    if foreign == "executable":
        path = monitor / "processes.csv"
        data = path.read_text(encoding="utf-8").replace(result.RUNNER, "other-runner")
    else:
        path = monitor / "counters.csv"
        data = path.read_text(encoding="utf-8")
        if foreign == "adapter":
            data = data.replace(ADAPTER, FOREIGN)
        elif foreign == "one_pid":
            data = data.replace("pid_101_", "pid_999_")
        else:
            data = data.replace("1234,0", f"{2 * result.GIB},0")
    path.write_text(data, encoding="utf-8")
    report = analyze()
    assert report["best_measured_width"] == 2
    assert report["best_eligible_width"] is None
    evidence = report["widths"]["2"]["blocks"]["reverse"]["gpu"]
    assert not evidence["verified"] and evidence["reasons"]


def test_requires_a_closed_capture_with_the_expected_digest(artifact):
    build, analyze, path, monitor = artifact
    raw = build()
    raw["closed"] = False
    with pytest.raises(ValueError, match="did not close"):
        analyze()
    with pytest.raises(ValueError, match="SHA-256 differs"):
        result.analyze(path, HASH, monitor)


def test_rejects_an_interior_request_with_shifted_utc_but_same_duration(artifact):
    build, analyze, _, _ = artifact
    raw = build()
    row = raw["blocks"][1]["rows"][12]
    for key in ("started_utc", "ended_utc"):
        shifted = datetime.fromisoformat(row[key]) + timedelta(seconds=5)
        row[key] = shifted.isoformat()
    with pytest.raises(ValueError, match="capture clock origin"):
        analyze()


def test_rejects_reordered_cases_for_one_model_in_the_reverse_six(artifact):
    build, analyze, _, _ = artifact
    raw = build(brake=False)
    block = next(
        block for block in raw["blocks"] if (block["direction"], block["width"]) == ("reverse", 6)
    )
    first, second, *_ = [row for row in block["rows"] if row["model"] == width.MODELS[0]]
    for key in ("id", "input_sha256", "output_sha256", "input_tokens", "output_tokens"):
        first[key], second[key] = second[key], first[key]
    with pytest.raises(ValueError, match="request order"):
        analyze()


def test_rejects_a_resealed_clean_truncation_without_a_brake(artifact):
    build, analyze, _, _ = artifact
    raw = build(brake=False)
    raw["blocks"] = [block for block in raw["blocks"] if block["width"] <= 2]
    raw["reverse_plan"] = [2, 1]
    with pytest.raises(ValueError, match="width sweep"):
        analyze()


def test_accepts_a_recalculated_brake_and_requires_its_planned_return(artifact):
    build, analyze, _, _ = artifact
    raw = build()
    report = analyze()
    assert list(report["widths"]) == ["1", "2", "4"]
    assert report["widths"]["4"]["valid_per_min"] < report["widths"]["2"]["valid_per_min"]
    raw["blocks"] = [
        block for block in raw["blocks"] if (block["direction"], block["width"]) != ("reverse", 4)
    ]
    raw["reverse_plan"] = [2, 1]
    with pytest.raises(ValueError, match="width sweep"):
        analyze()


def test_v2_covers_intermediate_widths_and_rejects_a_v1_fallback(artifact):
    build, analyze, _, _ = artifact
    raw = build(brake=False, capture_protocol="g6-vulkan-matched-width-2")
    report = analyze()
    assert list(report["widths"]) == ["1", "2", "3", "4", "5", "6"]
    for ceiling in (3, 5):
        comparison = report["widths"][str(ceiling)]["blocks"]["reverse"]
        assert comparison["peak_in_flight"] == ceiling
        assert comparison["comparison_to_width_one_forward"]["compared"] == 36
    raw["protocol"] = "g6-vulkan-matched-width-1"
    with pytest.raises(ValueError, match="width sweep"):
        analyze()
