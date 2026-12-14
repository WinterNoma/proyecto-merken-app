import os
import sys
from collections import Counter
from contextlib import contextmanager
from datetime import UTC, datetime
from threading import Barrier, Lock
from types import SimpleNamespace

import pytest

from experiments.g6 import bank
from experiments.g6.client import RunnerError

from . import protocol, width

VALID = '{"hechos":[],"intencion":[]}'
DIFFERENT = '{"hechos":[],"intencion":[{"tipo":"seguir","cita":"otra pregunta"}]}'
PRIVATE = "un detalle sintético que debe quedarse en el proceso"
DEVICE_LOG = (
    f"G6 Vulkan0 {width.vulkan.DEVICE}\n"
    "load_tensors: offloaded 8/8 layers to GPU\n"
    "load_tensors: Vulkan0 model buffer size = 22.50 MiB\n"
)


@pytest.fixture
def trial(monkeypatch, tmp_path):
    storage = tmp_path / "storage"
    storage.mkdir()
    engine = tmp_path / "engine"
    engine.mkdir()
    runner = engine / width.vulkan.EXECUTABLE
    runner.write_bytes(b"synthetic executable")
    grammar = tmp_path / "test.gbnf"
    grammar.write_text('root ::= "{}"\n', encoding="utf-8")
    output = tmp_path / "report.json"
    result = SimpleNamespace(
        calls=[],
        opened=[],
        closed=[],
        verified=[],
        transport=None,
        failed_receipt=None,
        native_failure=None,
        phase=None,
        seconds={1: 60, 2: 30, 3: 21, 4: 15, 5: 13, 6: 12},
        reverse_seconds={},
    )
    lock = Lock()
    active = set()
    catalog = {name: protocol.model_record(name) for name in width.MODELS}
    monkeypatch.setattr(width, "GRAMMAR", grammar)
    monkeypatch.setattr(width.vulkan, "verify_engine", result.verified.append)

    def no_bank(*_args):
        pytest.fail("the workload must not use a bank")

    monkeypatch.setattr(protocol, "samples", no_bank)
    monkeypatch.setattr(bank, "labels", no_bank)
    monkeypatch.setattr(bank, "turns", no_bank)

    real_run = width.run_block
    real_record = width.block_record

    def run(children, pids, requests, workers, *, reverse):
        result.phase = (workers, reverse)
        try:
            return real_run(children, pids, requests, workers, reverse=reverse)
        finally:
            result.phase = None

    def record(rows, expected, workers, direction):
        block = real_record(rows, expected, workers, direction)
        seconds = result.seconds[workers]
        if direction == "reverse":
            seconds = result.reverse_seconds.get(workers, seconds)
        return {**block, **width.counts(rows, seconds)}

    monkeypatch.setattr(width, "run_block", run)
    monkeypatch.setattr(width, "block_record", record)

    @contextmanager
    def launch(path, mode, *, model, exports, timeout_s):
        assert (path, mode, exports) == (runner, "extract", storage)
        assert timeout_s > 0
        assert os.environ[width.GRAMMAR_ENV] == str(grammar)
        name = model["id"]
        assert model == catalog[name]
        result.opened.append(name)
        pid = 100 + len(result.opened)
        occurrences = Counter()

        def request(payload):
            assert os.environ[width.GRAMMAR_ENV] == str(grammar)
            with lock:
                assert name not in active
                active.add(name)
                result.calls.append((name, payload))
            try:
                case = payload["id"]
                occurrences[case] += 1
                if (name, case) == result.transport:
                    raise RunnerError(PRIVATE)
                reply = {"output": VALID, "finish": "eog", "error": None}
                if name == width.MODELS[0]:
                    if case == "W02":
                        reply["finish"] = "limit"
                    if case == "W03":
                        reply["output"] = PRIVATE
                    if result.native_failure is not None:
                        phase, failed_case, finish = result.native_failure
                        if result.phase == phase and case == failed_case:
                            reply.update(finish=finish, error=PRIVATE)
                    if case == "W05" and occurrences[case] == 2:
                        reply["output"] = DIFFERENT
                return {**reply, "input_tokens": 20, "output_tokens": 2}
            finally:
                with lock:
                    active.remove(name)

        receipt = "wrong device" if name == result.failed_receipt else DEVICE_LOG
        try:
            yield SimpleNamespace(
                _process=SimpleNamespace(pid=pid),
                ready={"grammar_sha256": bank.file_digest(grammar), "verify_ms": 7, "load_ms": 12},
                receipt=lambda: receipt,
                request=request,
            )
        finally:
            assert not active
            assert os.environ[width.GRAMMAR_ENV] == str(grammar)
            result.closed.append(name)

    monkeypatch.setattr(width, "VulkanRunner", launch)
    result.capture = lambda **options: width.capture(runner, storage, output, **options)
    result.output = output
    result.runner = runner
    result.storage = storage
    result.catalog = catalog
    return result


def test_matched_widths_use_resident_models_and_record_only_hashes(trial, monkeypatch, capsys):
    monkeypatch.setenv(width.GRAMMAR_ENV, "previous.gbnf")
    trial.capture()

    assert trial.verified == [trial.runner]
    assert trial.opened == list(width.MODELS)
    assert trial.closed == list(reversed(width.MODELS))
    assert os.environ[width.GRAMMAR_ENV] == "previous.gbnf"
    raw = trial.output.read_text(encoding="utf-8")
    assert all(
        text not in raw for text in (*width.MEASURED, *width.WARMUP, PRIVATE, "otra pregunta")
    )
    report = bank.decode(raw)
    assert report["closed"]
    assert report["protocol"] == "g6-vulkan-matched-width-1"
    assert report["ascent_stop"] is None and report["reverse_plan"] == [6, 4, 2, 1]
    assert report["binary_sha256"] == bank.file_digest(trial.runner)
    assert report["workload_sha256"]
    assert len(report["warmup"]) == len(width.MODELS)
    assert len({row["input_sha256"] for row in report["warmup"]}) == len(width.MODELS)
    assert len({row["pid"] for row in report["residents"].values()}) == len(width.MODELS)
    assert [entry["width"] for entry in report["blocks"]] == [1, 2, 4, 6, 6, 4, 2, 1]
    pids = {name: row["pid"] for name, row in report["residents"].items()}
    for name, provenance in report["residents"].items():
        assert provenance["layers"] == 8
        assert provenance["model_sha256"] == trial.catalog[name]["sha256"]
    for block in report["blocks"]:
        assert block["same_workload"] and block["workload_sha256"] == report["workload_sha256"]
        assert block["by_model"] == dict.fromkeys(width.MODELS, 6)
        assert block["finish"] == {"eog": 35, "limit": 1, "error": 0}
        assert block["timeouts"] == 0
        assert block["valid"] == 34
        assert block["valid_or_limited"] == 35
        assert block["valid_per_min"] == pytest.approx(34 * 60 / block["elapsed_s"])
        assert 1 <= block["peak_in_flight"] <= block["width"]
        assert datetime.fromisoformat(block["started_utc"]).tzinfo is UTC
        for row in block["rows"]:
            assert row["pid"] == pids[row["model"]]
        for name in width.MODELS:
            own = [row for row in block["rows"] if row["model"] == name]
            cases = [f"W{i:02}" for i in range(1, 7)]
            if block["direction"] == "reverse":
                cases.reverse()
            assert [row["id"] for row in own] == cases
            assert all(a["ended_ns"] <= b["started_ns"] for a, b in zip(own, own[1:]))
    pair = report["widths"]["2"]["versus_width_one"]["forward"]
    assert pair == {
        "compared": 36,
        "different_outputs": [[width.MODELS[0], "W05"]],
        "different_outcomes": [],
    }
    assert report["widths"]["2"]["versus_width_one"]["reverse"]["different_outputs"] == []
    assert all(len([1 for model, _ in trial.calls if model == name]) == 49 for name in width.MODELS)
    assert (
        "forward width=1 attempts=36 peak=1 elapsed_s=60.000 valid=34 "
        "valid_per_min=34.00 errors=0 limits=1 timeouts=0"
    ) in capsys.readouterr().out


def test_calibration_cli_adds_widths_three_and_five_without_reloading(trial, monkeypatch):
    monkeypatch.setattr(
        sys,
        "argv",
        [
            "width",
            "--runner",
            str(trial.runner),
            "--storage",
            str(trial.storage),
            "--out",
            str(trial.output),
            "--all-widths",
        ],
    )
    width.main()

    report = bank.decode(trial.output.read_text(encoding="utf-8"))
    assert report["protocol"] == "g6-vulkan-matched-width-2"
    assert report["closed"] and report["ascent_stop"] is None
    series = [1, 2, 3, 4, 5, 6]
    assert [block["width"] for block in report["blocks"]] == series + series[::-1]
    assert report["reverse_plan"] == series[::-1]
    assert list(report["widths"]) == list(map(str, series))
    assert all(
        entry["blocks"] == 2 and entry["same_workload"] for entry in report["widths"].values()
    )
    assert len({block["workload_sha256"] for block in report["blocks"]}) == 1
    assert trial.opened == list(width.MODELS) and trial.closed == list(reversed(width.MODELS))
    assert len(trial.calls) == 438


def test_widths_for_recognizes_only_the_two_protocols():
    assert width.widths_for("g6-vulkan-matched-width-1") == (1, 2, 4, 6)
    assert width.widths_for("g6-vulkan-matched-width-2") == (1, 2, 3, 4, 5, 6)
    with pytest.raises(ValueError, match="unknown matched-width protocol"):
        width.widths_for("g6-vulkan-matched-width-3")


@pytest.mark.parametrize("workers", width.WIDTHS)
def test_peak_uses_overlapping_request_intervals(workers):
    start_group = Barrier(workers)
    finish_group = Barrier(workers)

    def child(name):
        def request(_payload):
            if name in width.MODELS[:workers]:
                start_group.wait(3)
                finish_group.wait(3)
            return {
                "output": VALID,
                "finish": "eog",
                "error": None,
                "input_tokens": 1,
                "output_tokens": 1,
            }

        return SimpleNamespace(request=request)

    children = {name: child(name) for name in width.MODELS}
    pids = dict(zip(width.MODELS, range(20, 26), strict=True))
    requests = {name: [{"id": "X", "prompt": PRIVATE}] for name in width.MODELS}
    rows = width.run_block(children, pids, requests, workers, reverse=False)
    assert len(rows) == len(width.MODELS)
    assert width.in_flight_peak(rows) == workers


def test_transport_failure_retains_incomplete_workload_and_closes_all_children(trial, monkeypatch):
    monkeypatch.delenv(width.GRAMMAR_ENV, raising=False)
    trial.transport = (width.MODELS[0], "W01")
    with pytest.raises(RunnerError, match="matched workload"):
        trial.capture()
    assert trial.closed == list(reversed(width.MODELS))
    assert width.GRAMMAR_ENV not in os.environ
    raw = trial.output.read_text(encoding="utf-8")
    assert PRIVATE not in raw
    report = bank.decode(raw)
    assert report["closed"] is False and report["stage"] == "measure/forward/1"
    [block] = report["blocks"]
    assert block["same_workload"] is False and block["workload_sha256"] != report["workload_sha256"]
    [row] = block["rows"]
    assert (row["finish"], row["failure"], row["output_sha256"]) == ("error", "transport", None)


def test_wrong_gpu_receipt_closes_started_children_before_inference(trial):
    trial.failed_receipt = width.MODELS[2]
    with pytest.raises(ValueError, match="Radeon"):
        trial.capture()
    assert trial.closed == list(reversed(width.MODELS[:3]))
    assert trial.calls == []
    report = bank.decode(trial.output.read_text(encoding="utf-8"))
    assert report["closed"] is False and report["stage"] == f"load/{width.MODELS[2]}"


@pytest.mark.parametrize(
    ("finish", "reason"), [("timeout", "native_timeout"), ("error", "native_error")]
)
def test_engine_failure_at_width_four_blocks_six_and_reverses_stable_widths(trial, finish, reason):
    trial.native_failure = ((4, False), "W04", finish)
    trial.capture()

    report = bank.decode(trial.output.read_text(encoding="utf-8"))
    assert report["closed"] is True
    assert [(b["direction"], b["width"]) for b in report["blocks"]] == [
        ("forward", 1),
        ("forward", 2),
        ("forward", 4),
        ("reverse", 2),
        ("reverse", 1),
    ]
    assert report["ascent_stop"] == {
        "reason": reason,
        "width": 4,
        "errors": 1,
        "timeouts": int(finish == "timeout"),
    }
    assert report["reverse_plan"] == [2, 1]
    assert trial.closed == list(reversed(width.MODELS))


def test_calibration_stops_at_timeout_in_new_width(trial):
    trial.native_failure = ((3, False), "W04", "timeout")
    trial.capture(all_widths=True)

    report = bank.decode(trial.output.read_text(encoding="utf-8"))
    assert [(b["direction"], b["width"]) for b in report["blocks"]] == [
        ("forward", 1),
        ("forward", 2),
        ("forward", 3),
        ("reverse", 2),
        ("reverse", 1),
    ]
    assert (
        report["ascent_stop"]["width"] == 3 and report["ascent_stop"]["reason"] == "native_timeout"
    )


def test_drop_vs_best_prior_blocks_six_and_allows_recovery_in_reverse(trial):
    trial.seconds.update({2: 63, 4: 69})
    trial.reverse_seconds[4] = 25
    trial.capture()

    report = bank.decode(trial.output.read_text(encoding="utf-8"))
    stop = report["ascent_stop"]
    assert stop["reason"] == "valid_rate_drop" and stop["width"] == 4
    assert stop["best_width"] == 1 and stop["best_valid_per_min"] == 34
    assert report["reverse_plan"] == [4, 2, 1]
    assert "6" not in report["widths"]
    assert report["widths"]["4"]["blocks"] == 2
    recovered = next(b for b in report["blocks"] if (b["direction"], b["width"]) == ("reverse", 4))
    assert recovered["valid_per_min"] > stop["best_valid_per_min"]


def test_drop_must_exceed_ten_percent_to_stop_ascent():
    best = {"width": 1, "valid_per_min": 100.0}
    comparison = {"width": 2, "finish": {"error": 0}, "valid_per_min": 90.0}
    assert width.ascent_stop(comparison, best) is None
    stop = width.ascent_stop({**comparison, "valid_per_min": 89.99}, best)
    assert stop is not None and stop["reason"] == "valid_rate_drop"


@pytest.mark.parametrize("finish", ["timeout", "error"])
def test_native_warmup_failure_closes_all_residents_before_measurement(trial, finish):
    trial.native_failure = (None, "warmup", finish)
    with pytest.raises(RunnerError, match="warmup failed"):
        trial.capture()
    report = bank.decode(trial.output.read_text(encoding="utf-8"))
    assert report["closed"] is False and report["stage"] == f"warmup/{width.MODELS[0]}"
    assert report["blocks"] == []
    [warmup] = report["warmup"]
    assert (warmup["failure"], warmup["timed_out"]) == ("native", finish == "timeout")
    assert trial.closed == list(reversed(width.MODELS))


def test_capture_rejects_existing_output_and_retains_bytes(trial):
    trial.output.write_text(PRIVATE, encoding="utf-8")
    with pytest.raises(FileExistsError):
        trial.capture()
    assert trial.output.read_text(encoding="utf-8") == PRIVATE
    assert trial.opened == []


def test_capture_rejects_output_in_another_checkout(trial, tmp_path):
    checkout = tmp_path / "other-checkout"
    checkout.mkdir()
    (checkout / ".git").write_text("gitdir: elsewhere\n", encoding="utf-8")
    with pytest.raises(ValueError, match="outside Git"):
        width.capture(trial.runner, trial.storage, checkout / "width.json")
    assert trial.opened == []
