import os
from contextlib import contextmanager
from datetime import UTC, datetime, timedelta
from types import SimpleNamespace
from unittest.mock import Mock

import pytest

from experiments.g6 import bank

from . import protocol, vulkan

NAME = "qwen3-06b"
GRAMMAR_ENV = "PULSYS_G6_GRAMMAR"
DEVICE_LINE = "G6 Vulkan0 AMD Radeon RX 9070 XT"
BUFFER_LINE = "load_tensors: Vulkan0       model buffer size = 12.00 MiB"
OFFLOAD_LINE = "load_tensors: offloaded 4/4 layers to GPU"
COMPUTE_LINE = "llama_context: Vulkan0 compute buffer size = 10.00 MiB"
GPU_LOG = "\n".join((DEVICE_LINE, OFFLOAD_LINE, BUFFER_LINE, COMPUTE_LINE, ""))
CIVIL_START = datetime(2026, 12, 14, 10, 0, tzinfo=UTC)


@pytest.fixture
def trial(monkeypatch, tmp_path):
    engine = tmp_path / "engine"
    engine.mkdir()
    executable = engine / vulkan.EXECUTABLE
    library = engine / "ggml-vulkan.dll"
    executable.write_bytes(b"synthetic runner")
    library.write_bytes(b"synthetic library")
    manifest = {path.name: bank.file_digest(path) for path in (executable, library)}
    registry = tmp_path / "registry.json"
    registry.write_text(bank.encoded(manifest), encoding="utf8")
    grammar = tmp_path / "grammar.gbnf"
    grammar.write_text('root ::= "{}"\n', encoding="utf8")
    monkeypatch.setattr(vulkan, "REGISTRY", registry)
    monkeypatch.setattr(vulkan, "REGISTRY_SHA256", bank.file_digest(registry))
    monkeypatch.setattr(vulkan, "GRAMMAR", grammar)

    phrases = ["El reloj cambió de color.", "La esfera sigue azul."]
    samples = [{"id": f"invented-{i}", "text": text} for i, text in enumerate(phrases, 1)]
    folder = tmp_path / "inputs"
    storage = tmp_path / "storage"
    output = tmp_path / "capture.jsonl"

    def read_samples(name, path):
        assert (name, path) == (NAME, folder)
        return samples

    monkeypatch.setattr(protocol, "samples", read_samples)
    ticks = iter((10.0, 10.0625))
    monotonic_ticks = iter((0, 20_000_000, 40_000_000))
    civil_now = Mock(side_effect=(CIVIL_START, CIVIL_START, CIVIL_START - timedelta(seconds=1)))
    monkeypatch.setattr(
        vulkan, "datetime", SimpleNamespace(now=civil_now, fromisoformat=datetime.fromisoformat)
    )
    monkeypatch.setattr(
        vulkan,
        "time",
        SimpleNamespace(
            get_clock_info=lambda _: SimpleNamespace(implementation="QueryPerformanceCounter()"),
            perf_counter=lambda: next(ticks),
            monotonic_ns=lambda: next(monotonic_ticks),
        ),
    )
    ready = {
        "ready": True,
        "verify_ms": 2,
        "load_ms": 10,
        "grammar_sha256": bank.file_digest(grammar),
    }
    timing = {
        "first_sample_ms": 2,
        "last_sample_ms": 8,
        "ttft_ms": 3,
        "last_token_ms": 8,
        "elapsed_ms": 10,
        "wall_ms": 11,
    }
    child = SimpleNamespace(log=GPU_LOG, calls=[], close_error=None)

    def respond(payload):
        assert os.environ[GRAMMAR_ENV] == str(grammar)
        child.calls.append(payload)
        return {
            "id": payload["id"],
            "output": "{}",
            "output_tokens": 4,
            "input_tokens": 17,
            "error": None,
            "finish": "eog",
            "peak_rss_bytes": 4096,
            "peak_rss_reason": None,
            **timing,
        }

    @contextmanager
    def runner(path, mode, *, model, exports, timeout_s):
        assert (path, mode, model, exports) == (
            executable,
            "extract",
            protocol.model_record(NAME),
            storage,
        )
        assert timeout_s > 0
        assert os.environ[GRAMMAR_ENV] == str(grammar)
        yield SimpleNamespace(
            ready=ready,
            request=respond,
            _process=SimpleNamespace(pid=1234),
            receipt=lambda: child.log,
        )
        if child.close_error is not None:
            raise child.close_error

    monkeypatch.setattr(vulkan, "Runner", runner)
    return SimpleNamespace(
        capture=lambda: vulkan.capture(NAME, storage, executable, folder, output),
        output=output,
        child=child,
        phrases=phrases,
        ready=ready,
        timing=timing,
        manifest=manifest,
        civil_now=civil_now,
    )


def test_capture_binds_gpu_receipt_and_ordered_responses(trial, monkeypatch, capsys):
    monkeypatch.delenv(GRAMMAR_ENV, raising=False)
    trial.capture()

    header, *responses, trailer = bank.read_lines(trial.output)
    assert header["spec"] == vulkan.specification(NAME)
    assert header["spec"]["binary"] == trial.manifest[vulkan.EXECUTABLE]
    assert header["start"] == {"process_ready_ms": 62.5, **trial.ready}
    execution = header["execution"]
    assert (execution["pid"], execution["layers"], execution["log"]) == (1234, 4, GPU_LOG)
    spec_digest = bank.digest(bank.encoded(header["spec"]).encode("utf8"))
    assert [response["id"] for response in responses] == ["P001", "P002"]
    assert trailer == {"closed": True, "count": 2}
    completed_times = []
    for response, request, phrase in zip(responses, trial.child.calls, trial.phrases, strict=True):
        assert request.keys() == {"id", "prompt"}
        assert phrase in request["prompt"]
        assert response["id"] == request["id"]
        assert response["input_sha256"] == bank.digest(request["prompt"].encode("utf8"))
        assert response["spec_sha256"] == spec_digest
        assert {key: response[key] for key in trial.timing} == trial.timing
        completed_times.append(datetime.fromisoformat(response["completed_utc"]))
    started = datetime.fromisoformat(execution["started_utc"])
    assert started == CIVIL_START
    assert completed_times == [started + timedelta(milliseconds=ms) for ms in (20, 40)]
    trial.civil_now.assert_called_once_with(UTC)
    assert bank.file_digest(trial.output) in capsys.readouterr().out
    assert GRAMMAR_ENV not in os.environ


@pytest.mark.parametrize(
    ("log", "diagnostic"),
    (
        ("", "test Radeon"),
        (GPU_LOG.replace(DEVICE_LINE, "G6 Vulkan0 Different GPU"), "test Radeon"),
        (GPU_LOG.replace(OFFLOAD_LINE, "offloaded 3/4 layers to GPU"), "incomplete"),
        (GPU_LOG.replace(BUFFER_LINE, "load_tensors: CPU model buffer"), "incomplete"),
        (GPU_LOG.replace("12.00 MiB", "0.00 MiB"), "incomplete"),
        (GPU_LOG + OFFLOAD_LINE + "\n", "single Vulkan offload"),
    ),
    ids=(
        "no-evidence",
        "wrong-device",
        "partial",
        "cpu-buffer",
        "zero-buffer",
        "ambiguous-offload",
    ),
)
def test_rejects_insufficient_gpu_evidence_before_any_request(trial, log, diagnostic):
    trial.child.log = log

    with pytest.raises(ValueError, match=diagnostic):
        trial.capture()

    assert trial.child.calls == []
    assert trial.output.read_bytes() == b""


def test_runner_shutdown_failure_keeps_partial_capture_and_restores_grammar(trial, monkeypatch):
    monkeypatch.setenv(GRAMMAR_ENV, "previous.gbnf")
    trial.child.close_error = RuntimeError("runner shutdown failed")

    with pytest.raises(RuntimeError, match="runner shutdown failed"):
        trial.capture()

    header, *responses = bank.read_lines(trial.output)
    assert header["execution"]["layers"] == 4
    assert [response["id"] for response in responses] == ["P001", "P002"]
    assert all("closed" not in response for response in responses)
    assert os.environ[GRAMMAR_ENV] == "previous.gbnf"
