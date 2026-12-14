"""Windows CPU reference for the supplemental Laya GGUF experiment."""

import http.client
import json
import os
import secrets
import socket
import subprocess
import time
from contextlib import closing
from pathlib import Path

_HOST = "127.0.0.1"
_MODEL = "Laya-Multilingual-Q8_0-embd-Q5_K.gguf"
_MAX_HTTP_BYTES = 64 * 1024
_MAX_QUESTIONS = 64
_START_TIMEOUT_S = 60.0
_REQUEST_TIMEOUT_S = 60.0
_STOP_TIMEOUT_S = 5.0


def _available_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
        listener.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        listener.bind((_HOST, 0))
        return listener.getsockname()[1]


def _owns_listener(pid: int, port: int) -> bool:
    import psutil

    server = psutil.Process(pid)
    return any(
        endpoint.status == psutil.CONN_LISTEN and endpoint.laddr == (_HOST, port)
        for endpoint in server.net_connections(kind="tcp4")
    )


def _unique_object(pairs: list[tuple[str, object]]) -> dict[str, object]:
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError("duplicate JSON field")
    return obj


def _request(
    port: int,
    method: str,
    path: str,
    *,
    timeout_s: float,
    body: bytes | None = None,
    headers: dict[str, str] | None = None,
) -> tuple[int, object]:
    with closing(http.client.HTTPConnection(_HOST, port, timeout=timeout_s)) as connection:
        try:
            connection.request(method, path, body=body, headers=headers or {})
            with connection.getresponse() as response:
                if response.status != 200:
                    return response.status, None
                raw = response.read(_MAX_HTTP_BYTES + 1)
                if len(raw) > _MAX_HTTP_BYTES:
                    raise RuntimeError("Laya native response exceeds the HTTP size limit")
            return 200, json.loads(raw.decode("utf-8"), object_pairs_hook=_unique_object)
        except (http.client.HTTPException, ValueError, RecursionError):
            raise RuntimeError("Laya native returned invalid HTTP or JSON") from None


def _answers(payload: object, questions: dict[str, dict[str, str]]) -> list[bool]:
    answers = payload.get("answers") if isinstance(payload, dict) else None
    if not isinstance(answers, dict) or answers.keys() != questions.keys():
        raise RuntimeError("Laya native requires one answer for each question")
    decisions = []
    for key in questions:
        answer = answers[key]
        if not isinstance(answer, dict) or answer.get("type") != "noul":
            raise RuntimeError("Laya native requires a noul answer for each question")
        probability = answer.get("noul")
        if type(probability) not in (int, float) or not 0 <= probability <= 1:
            raise RuntimeError("Laya native returned an invalid probability")
        decisions.append(probability > 0.5)
    return decisions


class LayaNative:
    def __init__(self, process: subprocess.Popen[bytes], port: int, api_key: str) -> None:
        self._process: subprocess.Popen[bytes] | None = process
        self._pid = process.pid
        self._port = port
        self._api_key = api_key

    @property
    def pid(self) -> int:
        return self._pid

    def _require_running(self) -> None:
        process = self._process
        if process is None:
            raise RuntimeError("Laya native is closed")
        code = process.poll()
        if code is not None:
            raise RuntimeError(f"Laya native process exited with code {code}")

    def _wait_ready(self) -> None:
        deadline = time.monotonic() + _START_TIMEOUT_S
        while (remaining_s := deadline - time.monotonic()) > 0:
            self._require_running()
            try:
                status, payload = _request(
                    self._port, "GET", "/health", timeout_s=min(1, remaining_s)
                )
            except (ConnectionError, TimeoutError):
                status, payload = 503, None
            if status == 200 and payload == {"status": "ok"}:
                self._require_running()
                if not _owns_listener(self.pid, self._port):
                    raise RuntimeError("Laya is not listening on its owned port")
                return
            if status != 503:
                raise RuntimeError(f"Laya native returned unexpected health status {status}")
            time.sleep(min(0.1, max(0, deadline - time.monotonic())))
        self._require_running()
        raise TimeoutError("Laya native did not become ready")

    def predict(self, text: str, questions: tuple[str, ...]) -> list[bool]:
        self._require_running()
        if not questions:
            return []
        if not isinstance(text, str) or any(
            not isinstance(q, str) or not q.strip() for q in questions
        ):
            raise ValueError("Laya native requires text and nonblank questions")
        if (
            len(questions) > _MAX_QUESTIONS
            or len(text) + sum(map(len, questions)) > _MAX_HTTP_BYTES
        ):
            raise ValueError("Laya native request exceeds the HTTP limits")
        keyed = {f"q{i}": {"type": "noul", "instructions": q} for i, q in enumerate(questions)}
        body = json.dumps({"state": text, "questions": keyed}, ensure_ascii=False).encode("utf-8")
        if len(body) > _MAX_HTTP_BYTES:
            raise ValueError("Laya native request exceeds the HTTP size limit")
        headers = {"Authorization": f"Bearer {self._api_key}", "Content-Type": "application/json"}
        try:
            status, payload = _request(
                self._port,
                "POST",
                "/v1/systemone",
                timeout_s=_REQUEST_TIMEOUT_S,
                body=body,
                headers=headers,
            )
        except (ConnectionError, TimeoutError):
            self._require_running()
            raise RuntimeError("Laya native request did not complete") from None
        if status != 200:
            raise RuntimeError(f"Laya native request failed with HTTP {status}")
        return _answers(payload, keyed)

    def close(self) -> None:
        process = self._process
        if process is None:
            return
        prior_exit = process.poll()
        if prior_exit is None:
            process.terminate()
        try:
            process.wait(timeout=_STOP_TIMEOUT_S)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=_STOP_TIMEOUT_S)
        self._process = None
        if prior_exit is not None:
            raise RuntimeError(f"Laya native process exited with code {prior_exit} before shutdown")


def load(folder: Path, *, threads: int, executable: Path) -> LayaNative:
    if os.name != "nt":
        raise OSError("Laya native reference requires Windows")
    if type(threads) is not int or not 1 <= threads < 2**31:
        raise ValueError("Laya native requires a positive 32-bit CPU thread count")
    model = (folder / _MODEL).resolve(strict=True)
    executable = executable.resolve(strict=True)
    port = _available_port()
    api_key = secrets.token_urlsafe(32)
    flags = (
        "-ngl 0 --offline --no-webui --cache-ram 0 "
        f"-np 1 -c 1024 -b 1024 -ub 1024 -t {threads} -tb {threads} --threads-http 1"
    ).split()
    process = subprocess.Popen(
        [str(executable), "-m", str(model), "--host", _HOST, "--port", str(port), *flags],
        cwd=executable.parent,
        env={"SystemRoot": os.environ["SystemRoot"], "LLAMA_API_KEY": api_key},
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        creationflags=subprocess.CREATE_NO_WINDOW,
        close_fds=True,
    )
    server = LayaNative(process, port, api_key)
    try:
        server._wait_ready()
    except BaseException as error:
        try:
            server.close()
        except Exception as cleanup_error:
            error.add_note(f"Laya native process cleanup failed: {type(cleanup_error).__name__}")
        raise
    return server
