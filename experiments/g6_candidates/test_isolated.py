import json
from contextlib import contextmanager
from datetime import UTC, datetime, timedelta
from functools import partial
from types import SimpleNamespace

import pytest

from experiments.g6 import bank

from . import isolated, vulkan, width

PROFILES = (
    (isolated.SMALL, "cpu"),
    (isolated.SMALL, "vulkan"),
    (isolated.LARGE, "vulkan"),
    (isolated.LARGE, "cpu"),
)
EPOCH = datetime(2026, 12, 14, 20, tzinfo=UTC)
MONOTONIC = 1_000_000_000
WALL_MS = (40, 24, 32, 60)
WARMUP_MS = 900
CPU_LOG = "G6 CPU only\nCPU_Mapped model buffer size = 23.00 MiB\n"
GPU_LOG = (
    f"G6 Vulkan0 {vulkan.DEVICE}\n"
    "load_tensors: offloaded 4/4 layers to GPU\n"
    "load_tensors: Vulkan0 model buffer size = 23.00 MiB\n"
)


def _response(key, device, wall_ms):
    row = dict(
        id=key,
        output='{"hechos":[],"intencion":[]}',
        finish="eog",
        error=None,
        input_tokens=51,
        output_tokens=21,
        first_sample_ms=5,
        last_sample_ms=10,
        ttft_ms=5,
        last_token_ms=10,
        elapsed_ms=12,
        wall_ms=wall_ms,
        peak_rss_bytes=1234,
    )
    if key == "T02":
        row.update(finish="error", error="decode_failed")
    if key == "T03":
        row.update(finish="limit", output_tokens=384)
    if key == "T04":
        row["output"] += " " if device == "vulkan" else ""
    if key == "T05" and device == "vulkan":
        row["output_tokens"] += 1
    return row


@pytest.fixture
def captures(monkeypatch, tmp_path):
    elapsed_ms = 0
    active = []
    storage = tmp_path / "storage"
    storage.mkdir()
    runtime = tmp_path / "runtime"
    runtime.mkdir()

    def monotonic():
        return MONOTONIC + elapsed_ms * 1_000_000

    monkeypatch.setattr(
        isolated,
        "time",
        SimpleNamespace(
            perf_counter_ns=monotonic,
            get_clock_info=lambda _: SimpleNamespace(implementation="QueryPerformanceCounter()"),
        ),
    )
    monkeypatch.setattr(
        width, "utc_now", lambda: (EPOCH + timedelta(milliseconds=elapsed_ms)).isoformat()
    )
    monkeypatch.setattr(isolated, "_verify_runner", lambda *_: None)

    @contextmanager
    def open_runner(device, index, launcher, mode, *, model, exports, timeout_s):
        nonlocal elapsed_ms
        assert not active
        name, expected_device = PROFILES[index]
        model_path = bank.models()[name]["path"]
        assert device == expected_device
        assert launcher.parent == runtime and mode == "extract" and timeout_s == 180
        assert model["root"] == "exports" and model["path"] == f"G6/{model_path}"
        assert exports == storage
        active.append(index)
        elapsed_ms += 30

        def respond(request):
            nonlocal elapsed_ms
            assert active == [index]
            wall_ms = WARMUP_MS if request["id"] == "T00" else WALL_MS[index]
            elapsed_ms += wall_ms
            return _response(request["id"], device, wall_ms)

        child = SimpleNamespace(
            _process=SimpleNamespace(pid=index + 1),
            ready={
                "ready": True,
                "verify_ms": 8,
                "load_ms": 12,
                "process_ready_ms": 9,
                "grammar_sha256": bank.file_digest(width.GRAMMAR),
            },
            request=respond,
            receipt=lambda: GPU_LOG,
        )
        try:
            yield child
        finally:
            child._stderr_tail = CPU_LOG.encode()
            assert active.pop() == index
            elapsed_ms += 10

    reports = []
    for index, (name, device) in enumerate(PROFILES):
        attribute = "Runner" if device == "cpu" else "VulkanRunner"
        monkeypatch.setattr(isolated, attribute, partial(open_runner, device, index))
        binary = runtime / f"{device}.exe"
        binary.touch()
        output = tmp_path / f"capture-{index}.json"
        isolated.capture(name, device, binary, storage, output)
        report = json.loads(output.read_text(encoding="utf8"))
        startup = output.with_suffix(".startup.log").read_bytes()
        assert startup == (CPU_LOG if device == "cpu" else GPU_LOG).encode()
        assert report["execution"]["startup_sha256"] == bank.digest(startup)
        reports.append(report)
        elapsed_ms += 50
    return reports


def test_compares_only_measured_normal_ends_from_all_four_profiles(captures):
    report = isolated.compare(captures)
    assert set(report["timings"]) == {isolated.SMALL, isolated.LARGE}
    expected_identical = ["T01", *(f"T{i:02}" for i in range(5, 13))]
    for index, (name, device) in enumerate(PROFILES):
        evidence = captures[index]
        timing = report["timings"][name][device]
        assert evidence["start"]["process_ready_ms"] == 30
        assert evidence["warmup"]["id"] == "T00"
        assert evidence["warmup"]["wall_ms"] == WARMUP_MS
        assert timing["attempts"] == 12
        assert timing["first_wall_ms"] == timing["wall_ms"]["median"] == WALL_MS[index]
        assert timing["finish"] == {"eog": 10, "limit": 1, "error": 1}
        assert report["byte_identical_normal_ends"][name] == expected_identical


def test_equal_work_excludes_identical_text_with_different_token_counts(captures):
    report = isolated.compare(captures)
    expected_ids = ["T01", *(f"T{i:02}" for i in range(6, 13))]
    for name in (isolated.SMALL, isolated.LARGE):
        assert "T05" in report["byte_identical_normal_ends"][name]
        matched = report["equal_work"][name]
        assert matched["ids"] == expected_ids
        assert matched["cpu"]["attempts"] == matched["vulkan"]["attempts"] == len(expected_ids)


def test_rejects_rows_mixed_between_profiles_even_with_matching_input(captures):
    captures[0]["rows"][0] = captures[1]["rows"][0]
    with pytest.raises(ValueError, match="request order or coverage"):
        isolated.compare(captures)


def test_rejects_reordered_cases(captures):
    captures[0]["rows"].reverse()
    with pytest.raises(ValueError, match="request order or coverage"):
        isolated.compare(captures)


def test_rejects_reordered_backend_profiles(captures):
    captures[0], captures[1] = captures[1], captures[0]
    with pytest.raises(ValueError, match="candidate setup"):
        isolated.compare(captures)


def test_rejects_wrong_backend_receipt(captures):
    captures[1]["execution"]["offloaded_layers"] = 0
    with pytest.raises(ValueError, match="device receipt"):
        isolated.compare(captures)


@pytest.mark.parametrize("clock", ["monotonic", "utc"])
def test_rejects_overlapping_trials_on_either_clock(captures, clock):
    previous, current = [capture["execution"] for capture in captures[:2]]
    if clock == "monotonic":
        shift = current["start_ns"] - previous["end_ns"] + 1_000_000
        for key in ("start_ns", "end_ns"):
            current[key] -= shift
    else:
        shift = timedelta(milliseconds=51)
        for key in ("started_utc", "measured_utc", "last_reply_utc", "finished_utc"):
            current[key] = (datetime.fromisoformat(current[key]) - shift).isoformat()
    with pytest.raises(ValueError, match="overlapping timing trials"):
        isolated.compare(captures)


def test_rejects_disagreement_about_token_count_for_same_prompt(captures):
    captures[1]["rows"][0]["input_tokens"] += 1
    with pytest.raises(ValueError, match="token count differs across backends"):
        isolated.compare(captures)
