import json
import subprocess
import sys
import textwrap
import threading
import time
from pathlib import Path

import pytest

from experiments.g6.client import Runner, RunnerError

_FAKE_PROTOCOL = """
import json
import os
import sys
import time

def reply(value):
    sys.stdout.buffer.write(json.dumps(value, ensure_ascii=False).encode('utf-8') + b'\\n')
    sys.stdout.buffer.flush()

def request():
    return json.loads(sys.stdin.buffer.readline().decode('utf-8'))
"""


@pytest.fixture
def fake_runner(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    monkeypatch.chdir(tmp_path)
    monkeypatch.setenv("PYTHONDONTWRITEBYTECODE", "1")

    def install(body: str, mode: str = "rules") -> Path:
        (tmp_path / mode).write_text(_FAKE_PROTOCOL + textwrap.dedent(body), encoding="utf-8")
        return Path(sys.executable)

    return install


def _model() -> dict:
    return {
        "id": "stub",
        "root": "exports",
        "path": "con espacios/pesos ñ.gguf",
        "bytes": 123,
        "sha256": "AB" * 32,
        "template": "fixture",
        "role": "fixture",
    }


def _assert_stopped(process: subprocess.Popen) -> None:
    assert process.poll() is not None
    assert not any(
        worker.name.startswith(f"pulsys-g6-{process.pid}-") for worker in threading.enumerate()
    )


def test_rules_roundtrip_and_stderr_backpressure(fake_runner) -> None:
    executable = fake_runner(
        """
        assert len(sys.argv) == 1
        for line in sys.stdin.buffer:
            incoming = json.loads(line.decode('utf-8'))
            sys.stderr.buffer.write(b'x' * 200_000)
            sys.stderr.buffer.flush()
            reply({'id': incoming['id'], 'echo': incoming['text']})
        """
    )
    with Runner(executable, "rules", timeout_s=3) as runner:
        process = runner._process
        assert process is not None
        assert runner.ready == {}
        boundary_id = "ñ" * 64
        empty_frame = json.dumps({"id": boundary_id, "text": ""}, ensure_ascii=False)
        exact_text = "x" * (128 * 1024 - len(empty_frame.encode("utf-8")))
        with pytest.raises(ValueError, match="JSONL line limit"):
            runner.request({"id": boundary_id, "text": exact_text + "x"})
        for invalid_id in ("", "\u00a0\t", "ñ" * 65):
            with pytest.raises(ValueError, match="Request id must be non-blank"):
                runner.request({"id": invalid_id, "text": "synthetic"})
        first = runner.request({"id": "ñ-1", "text": "ángulo ☀"})
        second = runner.request({"id": boundary_id, "text": exact_text})
        assert first["echo"] == "ángulo ☀"
        assert second["id"] == boundary_id
        assert second["echo"] == exact_text
        assert first["wall_ms"] > 0
        assert second["wall_ms"] > 0
        if sys.platform == "win32":
            assert first["peak_rss_bytes"] > 0, first["peak_rss_reason"]
            assert second["peak_rss_bytes"] >= first["peak_rss_bytes"]
            assert second["peak_rss_reason"] is None
        else:
            assert second["peak_rss_bytes"] is None
            assert second["peak_rss_reason"]
    _assert_stopped(process)


@pytest.mark.parametrize(("mode", "field"), [("extract", "prompt"), ("vitals", "text")])
def test_model_startup_arguments_and_response(fake_runner, tmp_path, mode, field) -> None:
    executable = fake_runner(
        """
        reply({'ready': True, 'load_ms': 12.5, 'verify_ms': 20})
        incoming = request()
        reply({'id': incoming['id'], 'payload': incoming, 'args': sys.argv[1:]})
        sys.stdin.buffer.read()
        """,
        mode,
    )
    metadata = _model()
    with Runner(executable, mode, model=metadata, exports=tmp_path) as runner:
        assert runner.ready == {"ready": True, "load_ms": 12.5, "verify_ms": 20}
        payload = {"id": "trial", field: "ejemplo sintético"}
        response = runner.request(payload)
        assert response["payload"] == payload
        assert response["args"] == [
            str(tmp_path / metadata["path"]),
            "123",
            "ab" * 32,
        ]


def test_model_path_cannot_traverse_exports(fake_runner, tmp_path) -> None:
    model = _model() | {"path": "../external.gguf"}
    with pytest.raises(ValueError, match="relative GGUF path"):
        Runner(Path(sys.executable), "extract", model=model, exports=tmp_path)


def test_startup_requires_valid_header_and_reaps_native(fake_runner, tmp_path) -> None:
    executable = fake_runner(
        """
        reply({'ready': True, 'load_ms': True, 'verify_ms': 2})
        time.sleep(30)
        """,
        "extract",
    )
    runner = Runner(executable, "extract", model=_model(), exports=tmp_path, timeout_s=1)
    with pytest.raises(RunnerError, match="readiness header is invalid"):
        with runner:
            pytest.fail("Startup accepted an invalid header")
    assert runner._process is None
    assert all(not worker.is_alive() for worker in runner._workers)


def test_startup_timeout_reaps_native(fake_runner, tmp_path) -> None:
    executable = fake_runner("time.sleep(30)", "extract")
    runner = Runner(executable, "extract", model=_model(), exports=tmp_path, timeout_s=0.5)
    with pytest.raises(RunnerError, match="timed out reading"):
        with runner:
            pytest.fail("Startup accepted a missing header")
    assert runner._process is None
    assert all(not worker.is_alive() for worker in runner._workers)


def test_wrong_id_closes_process_and_preserves_bounded_stderr(fake_runner) -> None:
    executable = fake_runner(
        """
        request()
        sys.stderr.buffer.write(b'old-diagnostic' + b'x' * 100_000 + b'latest-diagnostic')
        sys.stderr.buffer.flush()
        reply({'id': 'other'})
        time.sleep(30)
        """
    )
    with Runner(executable, "rules", timeout_s=3) as runner:
        process = runner._process
        assert process is not None
        with pytest.raises(RunnerError, match="unexpected id") as failure:
            runner.request({"id": "expected", "text": "synthetic"})
        assert "latest-diagnostic" in str(failure.value)
        assert "old-diagnostic" not in str(failure.value)
        _assert_stopped(process)
        with pytest.raises(RunnerError, match="closed"):
            runner.request({"id": "next", "text": "synthetic"})


@pytest.mark.parametrize(
    ("body", "payload_size", "phase"),
    [("request()\ntime.sleep(30)", 1, "reading"), ("time.sleep(30)", 125_000, "sending")],
)
def test_timeout_cancels_blocking_io(fake_runner, body, payload_size, phase) -> None:
    executable = fake_runner(body)
    with Runner(executable, "rules", timeout_s=0.5) as runner:
        process = runner._process
        assert process is not None
        started = time.monotonic()
        with pytest.raises(RunnerError, match=f"timed out {phase}"):
            runner.request({"id": "first", "text": "x" * payload_size})
        assert time.monotonic() - started < 5
        _assert_stopped(process)


@pytest.mark.parametrize(
    ("reply_data", "reason"),
    [
        ("b'x' * 1_048_577", "oversized or incomplete"),
        ('b\'{"id":"first"}\'', "oversized or incomplete"),
        ('b\'{"id":"first","id":"again"}\\n\'', "Invalid UTF-8 JSONL"),
        ('b\'{"id":"first","bad":1e9999}\\n\'', "Invalid UTF-8 JSONL"),
        ("b'\\xff\\n'", "Invalid UTF-8 JSONL"),
        ("b'[]\\n'", "must be a JSON object"),
    ],
)
def test_invalid_native_output(fake_runner, reply_data, reason) -> None:
    executable = fake_runner(
        f"request()\nsys.stdout.buffer.write({reply_data})\nsys.stdout.buffer.flush()\n"
    )
    with Runner(executable, "rules", timeout_s=2) as runner:
        process = runner._process
        assert process is not None
        with pytest.raises(RunnerError, match=reason):
            runner.request({"id": "first", "text": "synthetic"})
        _assert_stopped(process)


def test_extra_output_at_shutdown_is_rejected(fake_runner) -> None:
    executable = fake_runner(
        """
        incoming = request()
        reply({'id': incoming['id']})
        sys.stdin.buffer.read()
        reply({'id': 'unrequested'})
        """
    )
    with pytest.raises(RunnerError, match="Unexpected additional line"):
        with Runner(executable, "rules", timeout_s=2) as runner:
            process = runner._process
            assert process is not None
            assert runner.request({"id": "first", "text": "synthetic"})["id"] == "first"
    _assert_stopped(process)


def test_native_error_with_matching_id_is_returned_raw(fake_runner) -> None:
    executable = fake_runner(
        """
        incoming = request()
        reply({'id': incoming['id'], 'error': {'code': 'stub'}})
        sys.stdin.buffer.read()
        """
    )
    with Runner(executable, "rules", timeout_s=2) as runner:
        result = runner.request({"id": "first", "text": "synthetic"})
        assert result["error"] == {"code": "stub"}


def test_native_exit_without_response_is_reported(fake_runner) -> None:
    executable = fake_runner(
        """
        request()
        sys.stderr.write('synthetic native error')
        sys.exit(17)
        """
    )
    with Runner(executable, "rules", timeout_s=2) as runner:
        process = runner._process
        assert process is not None
        with pytest.raises(RunnerError, match="synthetic native error"):
            runner.request({"id": "first", "text": "synthetic"})
        _assert_stopped(process)
