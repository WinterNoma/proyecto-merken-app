import csv
from copy import deepcopy
from datetime import datetime, timedelta
from pathlib import Path

import pytest

from experiments.g6 import bank

from . import cpu_library as control
from . import isolated, vulkan_activity, width
from .test_isolated import CPU_LOG
from .test_isolated import captures as captures
from .test_vulkan_activity import write


def _shift(execution, duration, *, monotonic=True, utc=True):
    if monotonic:
        increment = int(duration.total_seconds() * 1e9)
        for key in ("start_ns", "end_ns"):
            execution[key] += increment
    if utc:
        for key in ("started_utc", "measured_utc", "last_reply_utc", "finished_utc"):
            execution[key] = (datetime.fromisoformat(execution[key]) + duration).isoformat()


def _haswell(generic):
    result = deepcopy(generic)
    spec = result["spec"] = control._spec(result["spec"]["name"])
    binding = width.text_hash(bank.encoded(spec))
    for row in (result["warmup"], *result["rows"]):
        row["spec_sha256"] = binding
    _shift(result["execution"], timedelta(seconds=30))
    return result


def _write_capture(path, capture):
    path.write_text(bank.encoded(capture) + "\n", encoding="utf8", newline="\n")


@pytest.fixture
def artifacts(captures, monkeypatch, tmp_path):
    folder = tmp_path / "haswell"
    monitor = tmp_path / "monitor"
    reference = tmp_path / "reference"
    for directory in (folder, monitor, reference):
        directory.mkdir()
    processes, counters, loaded = [], [], []
    reference_digests = {}
    for index, (capture, (name, device)) in enumerate(
        zip(captures, isolated.ORDER, strict=True), 1
    ):
        path = reference / f"{name}-{device}.json"
        _write_capture(path, capture)
        reference_digests[path.stem] = bank.file_digest(path)
        if device == "cpu":
            data = _haswell(capture)
            path = folder / f"{name}-cpu.json"
            _write_capture(path, data)
            path.with_suffix(".startup.log").write_bytes(CPU_LOG.encode())
            execution = data["execution"]
            stamp = execution["measured_utc"]
            processes.append((index, stamp, execution["pid"], Path(isolated.CPU_BINARY).stem))
            counters.append((index, stamp, "processor/% processor time", "_total", 12, 0))
            loaded.append(
                (path.stem, execution["pid"], stamp, control.LIBRARY, control.LIBRARY_SHA256)
            )
    baseline = reference / "report.json"
    _write_capture(baseline, {"capture_sha256": reference_digests})
    monkeypatch.setattr(control, "REFERENCE_REPORT_SHA256", bank.file_digest(baseline))
    with (folder / "loaded.csv").open("w", encoding="utf-8-sig", newline="") as stream:
        writer = csv.writer(stream, quoting=csv.QUOTE_ALL)
        writer.writerow(control.LOADED_COLUMNS)
        writer.writerows(loaded)
    write(monitor / "processes.csv", vulkan_activity.PROCESS_COLUMNS, processes)
    write(monitor / "counters.csv", vulkan_activity.COUNTER_COLUMNS, counters)
    return folder, monitor, reference


def test_runtime_spec_only_replaces_cpu_library():
    generic = isolated._spec(isolated.SMALL, "cpu")
    haswell = control._spec(isolated.SMALL)
    generic_files = generic.pop("files")
    haswell_files = haswell.pop("files")
    assert haswell.pop("protocol") == "g6-isolated-b13171-haswell-v1"
    assert generic.pop("protocol") == "g6-isolated-b13171-v1"
    assert haswell == generic
    assert haswell_files.pop(control.LIBRARY) == (
        "e1be941ade1082d8b04b3aedc382348d9be19ce0d21f505c12596bc9d200670d"
    )
    generic_files.pop("ggml-cpu-x64.dll")
    assert haswell_files == generic_files


def test_capture_uses_shared_runner_and_seals_new_spec(captures, monkeypatch, tmp_path):
    result = _haswell(captures[0])
    runner = tmp_path / "runtime" / isolated.CPU_BINARY
    runner.touch()
    out = tmp_path / "evidence" / f"{isolated.SMALL}-cpu.json"

    def run(launcher, storage, spec):
        assert launcher == runner and storage == tmp_path / "storage"
        assert spec == result["spec"]
        return result, CPU_LOG

    monkeypatch.setattr(control, "time", isolated.time)
    monkeypatch.setattr(isolated, "_run", run)
    control.capture(isolated.SMALL, runner, tmp_path / "storage", out)
    assert out.with_suffix(".startup.log").read_bytes() == CPU_LOG.encode()
    assert bank.decode(out.read_text(encoding="utf8")) == result
    with pytest.raises(FileExistsError, match="new output required"):
        control.capture(isolated.SMALL, runner, tmp_path / "storage", out)


def test_report_recalculates_distinct_equal_work_and_activity(artifacts):
    folder, _, reference = artifacts
    result = control.report(*artifacts, verify_startup=True)
    assert result["protocol"] == control.PROTOCOL
    assert result["reference_report_sha256"] == bank.file_digest(reference / "report.json")
    loaded = folder / "loaded.csv"
    payload = loaded.read_bytes()
    assert b"\r\n" in payload
    normalized = payload.replace(b"\r\n", b"\n")
    assert result["loaded_csv_sha256"] == bank.digest(normalized)
    loaded.write_bytes(normalized)
    assert control.report(*artifacts, verify_startup=True) == result
    for record, source in (("capture_sha256", folder), ("reference_capture_sha256", reference)):
        assert result[record] == {
            path.stem: bank.file_digest(path) for path in source.glob("qwen3-*.json")
        }
    for name in control.NAMES:
        assert result["activity"][f"{name}-cpu"]["process_samples"] == 1
        assert result["timings"][name]["attempts"] == 12
        gpu = result["comparisons"][name]["vs_vulkan"]
        generic = result["comparisons"][name]["vs_cpu_generic"]
        assert "T04" not in gpu["byte_identical_normal_ends"]
        assert "T05" in gpu["byte_identical_normal_ends"]
        assert gpu["equal_work"]["vulkan"]["attempts"] == 8
        assert gpu["equal_work"]["cpu_haswell"]["attempts"] == 8
        assert generic["equal_work"]["cpu_generic"]["attempts"] == 10
        assert generic["equal_work"]["cpu_haswell"]["attempts"] == 10


@pytest.mark.parametrize("clock", ["monotonic", "utc"])
@pytest.mark.parametrize("name", control.NAMES)
def test_report_rejects_overlap_with_previous_trial_on_either_clock(artifacts, name, clock):
    folder, _, reference = artifacts
    current_path = folder / f"{name}-cpu.json"
    if name == isolated.SMALL:
        previous_path = reference / f"{isolated.LARGE}-cpu.json"
    else:
        previous_path = folder / f"{isolated.SMALL}-cpu.json"
    previous = bank.decode(previous_path.read_text(encoding="utf8"))["execution"]
    capture = bank.decode(current_path.read_text(encoding="utf8"))
    current = capture["execution"]
    if clock == "monotonic":
        offset = timedelta(microseconds=(previous["end_ns"] - current["start_ns"]) / 1000 - 1000)
    else:
        offset = (
            datetime.fromisoformat(previous["finished_utc"])
            - datetime.fromisoformat(current["started_utc"])
            - timedelta(milliseconds=1)
        )
    _shift(current, offset, monotonic=clock == "monotonic", utc=clock == "utc")
    _write_capture(current_path, capture)
    with pytest.raises(ValueError, match="overlapping or reordered"):
        control.report(*artifacts, verify_startup=False)


def test_report_rejects_mixed_library_binding(artifacts):
    folder, _, reference = artifacts
    path = folder / f"{isolated.SMALL}-cpu.json"
    data = bank.decode(path.read_text(encoding="utf8"))
    generic = bank.decode((reference / path.name).read_text(encoding="utf8"))
    data["rows"][0] = generic["rows"][0]
    _write_capture(path, data)
    with pytest.raises(ValueError, match="request order or coverage"):
        control.report(*artifacts, verify_startup=False)


def test_report_can_recheck_startup_log_integrity(artifacts):
    folder, _, _ = artifacts
    path = folder / f"{isolated.SMALL}-cpu.startup.log"
    path.write_bytes((CPU_LOG + "extra line\n").encode())
    control.report(*artifacts, verify_startup=False)
    with pytest.raises(ValueError, match="different native startup receipt"):
        control.report(*artifacts, verify_startup=True)


@pytest.mark.parametrize(
    ("column", "wrong"),
    [
        ("pid", "9999"),
        ("library", "ggml-cpu-x64.dll"),
        ("sha256", "f" * 64),
        ("utc", "2026-12-14T00:00:00+00:00"),
        ("profile", f"{isolated.LARGE}-cpu"),
    ],
)
def test_report_requires_loaded_library_proof_for_the_correct_trial(artifacts, column, wrong):
    folder, _, _ = artifacts
    path = folder / "loaded.csv"
    with path.open(encoding="utf-8-sig", newline="") as stream:
        header, *rows = csv.reader(stream)
    rows[0][header.index(column)] = wrong
    write(path, header, rows)
    with pytest.raises(ValueError, match="different loaded-library receipt"):
        control.report(*artifacts, verify_startup=False)


def test_report_requires_both_loaded_library_receipts(artifacts):
    folder, _, _ = artifacts
    path = folder / "loaded.csv"
    header, first, _ = path.read_bytes().splitlines(keepends=True)
    path.write_bytes(header + first)
    with pytest.raises(ValueError, match="one loaded-library receipt per model"):
        control.report(*artifacts, verify_startup=False)


@pytest.mark.parametrize(
    ("changed", "failure"),
    [
        ("report.json", "different historical report SHA-256"),
        (f"{isolated.SMALL}-cpu.json", "different historical capture SHA-256"),
    ],
)
def test_report_requires_exact_historical_artifacts(artifacts, changed, failure):
    _, _, reference = artifacts
    path = reference / changed
    path.write_bytes(path.read_bytes() + b"\n")
    with pytest.raises(ValueError, match=failure):
        control.report(*artifacts, verify_startup=False)


def test_report_rejects_an_explicitly_contradictory_startup_library(artifacts):
    folder, _, _ = artifacts
    path = folder / f"{isolated.SMALL}-cpu.json"
    data = bank.decode(path.read_text(encoding="utf8"))
    log = (CPU_LOG + "loaded GGML-CPU-X64.DLL\n").encode()
    data["execution"]["startup_sha256"] = bank.digest(log)
    _write_capture(path, data)
    path.with_suffix(".startup.log").write_bytes(log)
    with pytest.raises(ValueError, match="startup diagnostic names another CPU library"):
        control.report(*artifacts, verify_startup=True)
