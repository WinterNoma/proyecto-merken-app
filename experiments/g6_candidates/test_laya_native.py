import json
import os
import subprocess
from unittest.mock import MagicMock, Mock, call

import pytest

from experiments.g6_candidates import laya_native as native


def _http(status, body):
    connection = Mock()
    response = MagicMock(status=status)
    response.__enter__.return_value = response
    response.read.return_value = body
    connection.getresponse.return_value = response
    return connection, response


@pytest.fixture
def process():
    process = Mock(spec=subprocess.Popen)
    process.pid = 12345
    process.poll.return_value = None
    return process


@pytest.fixture
def start(monkeypatch, tmp_path, process):
    if os.name != "nt":
        pytest.skip("Windows launch contract")
    folder = tmp_path / "Laya weights"
    folder.mkdir()
    model = folder / native._MODEL
    model.touch()
    executable = tmp_path / "llama-server.exe"
    executable.touch()
    spawn = Mock(return_value=process)
    monkeypatch.setattr(native.subprocess, "Popen", spawn)
    monkeypatch.setattr(native, "_available_port", lambda: 52841)
    monkeypatch.setattr(native.time, "sleep", Mock())
    return folder, model, executable, spawn


def test_load_starts_only_the_owned_offline_server_and_close_waits(monkeypatch, start, process):
    folder, model, exe, spawn = start
    monkeypatch.setenv("LLAMA_ARG_HOST", "0.0.0.0")
    monkeypatch.setenv("LLAMA_API_KEY", "parent-key")
    monkeypatch.setenv("HF_TOKEN", "parent-token")
    monkeypatch.setenv("HTTPS_PROXY", "http://proxy.invalid")
    health = Mock(side_effect=[ConnectionRefusedError, (503, None), (200, {"status": "ok"})])
    monkeypatch.setattr(native, "_request", health)
    monkeypatch.setattr(
        native,
        "_owns_listener",
        lambda pid, port: pid == process.pid and port == 52841,
        raising=False,
    )

    server = native.load(folder, threads=4, executable=exe)

    assert server.pid == process.pid
    (command,) = spawn.call_args.args
    first, path, model_path, *flags = command
    assert (first, path, model_path) == (str(exe), "-m", str(model))
    assert " ".join(flags) == (
        "--host 127.0.0.1 --port 52841 -ngl 0 --offline --no-webui --cache-ram 0 "
        "-np 1 -c 1024 -b 1024 -ub 1024 -t 4 -tb 4 --threads-http 1"
    )
    options = spawn.call_args.kwargs
    key = options["env"]["LLAMA_API_KEY"]
    assert len(key) >= 32 and key != "parent-key"
    assert options == {
        "cwd": exe.parent,
        "env": {"SystemRoot": os.environ["SystemRoot"], "LLAMA_API_KEY": key},
        "stdin": subprocess.DEVNULL,
        "stdout": subprocess.DEVNULL,
        "stderr": subprocess.DEVNULL,
        "creationflags": subprocess.CREATE_NO_WINDOW,
        "close_fds": True,
    }
    assert all(probe.args == (52841, "GET", "/health") for probe in health.call_args_list)
    assert health.call_count == 3

    server.close()
    server.close()
    assert server.pid == process.pid
    assert process.method_calls[-2:] == [call.terminate(), call.wait(timeout=5.0)]
    process.terminate.assert_called_once()
    process.wait.assert_called_once()
    with pytest.raises(RuntimeError, match="closed"):
        server.predict("estado", ())


def test_late_native_exit_is_not_normal_shutdown(process):
    server = native.LayaNative(process, 52841, "session-key")
    process.poll.return_value = 2
    with pytest.raises(RuntimeError, match="exited with code 2"):
        server.close()
    server.close()
    process.terminate.assert_not_called()
    process.wait.assert_called_once_with(timeout=5.0)


def test_ready_response_must_come_from_owned_server(monkeypatch, start, process):
    folder, _, exe, _ = start
    monkeypatch.setattr(native, "_request", lambda *_args, **_opts: (200, {"status": "ok"}))
    monkeypatch.setattr(native, "_owns_listener", lambda *_: False, raising=False)
    with pytest.raises(RuntimeError, match="owned"):
        native.load(folder, threads=4, executable=exe)
    process.terminate.assert_called_once()
    process.wait.assert_called_once_with(timeout=5.0)


def test_startup_timeout_cleans_up_without_replacing_the_error(monkeypatch, start, process):
    folder, _, exe, _ = start
    monkeypatch.setattr(native.time, "monotonic", Mock(side_effect=[0, 61]))
    process.wait.side_effect = subprocess.TimeoutExpired("server", 5)

    with pytest.raises(TimeoutError, match="did not become ready") as error:
        native.load(folder, threads=4, executable=exe)

    assert error.value.__notes__ == ["Laya native process cleanup failed: TimeoutExpired"]
    assert process.method_calls[-4:] == [
        call.terminate(),
        call.wait(timeout=5.0),
        call.kill(),
        call.wait(timeout=5.0),
    ]


def test_child_exit_during_health_is_detected_and_reaped(monkeypatch, start, process):
    folder, _, exe, _ = start
    process.poll.side_effect = [None, 2, 2]
    monkeypatch.setattr(native, "_request", lambda *_args, **_opts: (200, {"status": "ok"}))

    with pytest.raises(RuntimeError, match="exited with code 2"):
        native.load(folder, threads=4, executable=exe)

    process.terminate.assert_not_called()
    process.wait.assert_called_once_with(timeout=5.0)


def test_prediction_posts_independent_questions_and_checks_the_threshold(monkeypatch, process):
    payload = json.dumps(
        {
            "answers": {
                "q2": {"type": "noul", "noul": 0.49},
                "q1": {"type": "noul", "noul": 0.5},
                "q0": {"type": "noul", "noul": 0.51},
            }
        }
    ).encode()
    connection, response = _http(200, payload)
    http = Mock(return_value=connection)
    monkeypatch.setattr(native.http.client, "HTTPConnection", http)
    server = native.LayaNative(process, 52841, "session-key")

    assert server.predict("Sí, por favor", ("¿Té?", "¿Café?", "¿Agua?")) == [True, False, False]
    assert server.predict("Sin preguntas", ()) == []
    http.assert_called_once_with("127.0.0.1", 52841, timeout=60.0)
    request = connection.request.call_args
    assert request.args == ("POST", "/v1/systemone")
    assert request.kwargs["headers"] == {
        "Content-Type": "application/json",
        "Authorization": "Bearer session-key",
    }
    assert json.loads(request.kwargs["body"]) == {
        "state": "Sí, por favor",
        "questions": {
            "q0": {"type": "noul", "instructions": "¿Té?"},
            "q1": {"type": "noul", "instructions": "¿Café?"},
            "q2": {"type": "noul", "instructions": "¿Agua?"},
        },
    }
    response.read.assert_called_once_with(native._MAX_HTTP_BYTES + 1)
    connection.close.assert_called_once()


@pytest.mark.parametrize(
    ("status", "body", "error"),
    [
        (307, b"unused", "HTTP 307"),
        (200, b"a" * (native._MAX_HTTP_BYTES + 1), "size limit"),
        (200, b'{"answers":{"q0":{},"q0":{}}}', "invalid HTTP or JSON"),
        (200, b'{"answers":{"q1":{}}}', "one answer for each question"),
        (200, b'{"answers":{"q0":{"type":"score","noul":0.8}}}', "requires a noul answer"),
        (200, b'{"answers":{"q0":{"type":"noul","noul":true}}}', "invalid probability"),
        (200, b'{"answers":{"q0":{"type":"noul","noul":1.2}}}', "invalid probability"),
        (200, b'{"answers":{"q0":{"type":"noul","noul":1e1000}}}', "invalid probability"),
        (200, b'{"answers":{"q0":{"type":"noul","noul":NaN}}}', "invalid probability"),
    ],
    ids=["redirect", "size", "duplicate", "wrong-key", "wrong-type", "bool", "range", "inf", "nan"],
)
def test_response_failures_close_the_connection(monkeypatch, process, status, body, error):
    connection, response = _http(status, body)
    http = Mock(return_value=connection)
    monkeypatch.setattr(native.http.client, "HTTPConnection", http)

    with pytest.raises(RuntimeError, match=error):
        native.LayaNative(process, 52841, "session-key").predict("estado", ("¿Té?",))

    if status != 200:
        response.read.assert_not_called()
    http.assert_called_once()
    connection.close.assert_called_once()


@pytest.mark.parametrize(
    ("text", "questions", "error"),
    [
        ("estado", ("  ",), "nonblank"),
        ("estado", ("¿Té?",) * (native._MAX_QUESTIONS + 1), "HTTP limits"),
        ("é" * (native._MAX_HTTP_BYTES // 2), ("¿Té?",), "HTTP size limit"),
    ],
    ids=["blank-question", "question-count", "utf8-size"],
)
def test_request_limits_apply_before_http(monkeypatch, process, text, questions, error):
    http = Mock()
    monkeypatch.setattr(native, "_request", http)
    with pytest.raises(ValueError, match=error):
        native.LayaNative(process, 52841, "session-key").predict(text, questions)
    http.assert_not_called()
