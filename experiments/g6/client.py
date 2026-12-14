import ctypes
import json
import math
import os
import re
import subprocess
import threading
import time
from ctypes import wintypes
from pathlib import Path
from queue import Empty, SimpleQueue
from types import TracebackType
from typing import BinaryIO, Never

_PROJECT_ROOT = Path(__file__).resolve().parents[2]
_MAX_REQUEST_BYTES = 128 * 1024
_MAX_REQUEST_ID_BYTES = 128
_MAX_RESPONSE_LINE_BYTES = 1_048_576
_STDERR_TAIL_BYTES = 8_192
_SHUTDOWN_TIMEOUT_S = 2.0
_PROCESS_QUERY_LIMITED_INFORMATION = 0x1000


class RunnerError(RuntimeError):
    pass


class _ProcessMemoryCounters(ctypes.Structure):
    _fields_ = [
        ("cb", wintypes.DWORD),
        ("PageFaultCount", wintypes.DWORD),
        ("PeakWorkingSetSize", ctypes.c_size_t),
        ("WorkingSetSize", ctypes.c_size_t),
        ("QuotaPeakPagedPoolUsage", ctypes.c_size_t),
        ("QuotaPagedPoolUsage", ctypes.c_size_t),
        ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t),
        ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
        ("PagefileUsage", ctypes.c_size_t),
        ("PeakPagefileUsage", ctypes.c_size_t),
    ]


def _peak_rss(pid: int) -> tuple[int | None, str | None]:
    if os.name != "nt":
        return None, "Peak working set is available only on Windows"

    try:
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        psapi = ctypes.WinDLL("psapi", use_last_error=True)
        open_process = kernel32.OpenProcess
        open_process.argtypes = (wintypes.DWORD, wintypes.BOOL, wintypes.DWORD)
        open_process.restype = wintypes.HANDLE
        close_handle = kernel32.CloseHandle
        close_handle.argtypes = (wintypes.HANDLE,)
        close_handle.restype = wintypes.BOOL
        memory_info = psapi.GetProcessMemoryInfo
        memory_info.argtypes = (
            wintypes.HANDLE,
            ctypes.POINTER(_ProcessMemoryCounters),
            wintypes.DWORD,
        )
        memory_info.restype = wintypes.BOOL
    except (AttributeError, OSError):
        return None, "Windows process memory API is unavailable"

    handle = open_process(_PROCESS_QUERY_LIMITED_INFORMATION, False, pid)
    if not handle:
        return None, f"OpenProcess failed with Windows error {ctypes.get_last_error()}"
    try:
        counters = _ProcessMemoryCounters()
        counters.cb = ctypes.sizeof(counters)
        if not memory_info(handle, ctypes.byref(counters), counters.cb):
            return None, (
                f"GetProcessMemoryInfo failed with Windows error {ctypes.get_last_error()}"
            )
        return counters.PeakWorkingSetSize, None
    finally:
        close_handle(handle)


def _command(executable: Path, mode: str, model: dict | None, exports: Path | None) -> list[str]:
    if mode not in ("rules", "extract", "vitals"):
        raise ValueError("Unknown runner mode")
    if os.name == "nt" and executable.suffix.lower() in (".bat", ".cmd"):
        raise ValueError("Runner executable must support direct execution")
    args = [str(executable.resolve()), mode]
    if mode == "rules":
        return args
    if model is None:
        raise ValueError("This mode requires model metadata")

    if model.get("root") == "project":
        root = _PROJECT_ROOT
    elif model.get("root") == "exports" and exports is not None:
        root = exports.resolve()
    else:
        raise ValueError("Model root must identify an available project or exports root")

    location = model.get("path")
    size = model.get("bytes")
    sha256 = model.get("sha256")
    if not isinstance(location, str) or not location or "\x00" in location:
        raise ValueError("Model path must be a relative GGUF path")
    relative = Path(location)
    if relative.anchor or ".." in relative.parts or relative.suffix.lower() != ".gguf":
        raise ValueError("Model path must be a relative GGUF path")
    path = (root / relative).resolve()
    if not path.is_relative_to(root):
        raise ValueError("Model path escapes its declared root")
    if type(size) is not int or size <= 0:
        raise ValueError("Model byte count must be a positive integer")
    if not isinstance(sha256, str) or not re.fullmatch(r"[0-9a-fA-F]{64}", sha256):
        raise ValueError("Model SHA-256 must contain 64 hexadecimal digits")
    return [*args, str(path), str(size), sha256.lower()]


def _encode(payload: dict, field: str) -> bytes:
    if set(payload) != {"id", field} or not all(
        isinstance(value, str) for value in payload.values()
    ):
        raise ValueError(f"Request requires string fields 'id' and '{field}'")
    request_id = payload["id"]
    if len(request_id) + len(payload[field]) > _MAX_REQUEST_BYTES:
        raise ValueError("Request exceeds the JSONL line limit")
    try:
        if not request_id.strip() or len(request_id.encode("utf-8")) > _MAX_REQUEST_ID_BYTES:
            raise ValueError("Request id must be non-blank and at most 128 UTF-8 bytes")
        line = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    except UnicodeEncodeError as error:
        raise ValueError("Request must be valid UTF-8") from error
    if len(line) > _MAX_REQUEST_BYTES:
        raise ValueError("Request exceeds the JSONL line limit")
    return line + b"\n"


def _unique_object(pairs: list[tuple[str, object]]) -> dict:
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("Duplicate JSON object key")
        result[key] = value
    return result


def _finite_float(number: str) -> float:
    value = float(number)
    if not math.isfinite(value):
        raise ValueError("Non-finite JSON number")
    return value


def _decode(line: bytes) -> dict:
    try:
        response = json.loads(
            line.decode("utf-8"),
            object_pairs_hook=_unique_object,
            parse_constant=_finite_float,
            parse_float=_finite_float,
        )
    except (ValueError, RecursionError) as error:
        raise RunnerError("Invalid UTF-8 JSONL from runner") from error
    if not isinstance(response, dict):
        raise RunnerError("Runner response must be a JSON object")
    return response


def _valid_time(value: object) -> bool:
    if type(value) is int:
        return value >= 0
    return type(value) is float and math.isfinite(value) and value >= 0


class Runner:
    def __init__(
        self,
        executable: Path,
        mode: str,
        *,
        model: dict | None = None,
        exports: Path | None = None,
        timeout_s: float = 110.0,
    ) -> None:
        if not math.isfinite(timeout_s) or not 0 < timeout_s <= threading.TIMEOUT_MAX:
            raise ValueError("Timeout must be a positive, supported duration")
        self._args = _command(executable, mode, model, exports)
        self._mode = mode
        self._timeout_s = timeout_s
        self._process: subprocess.Popen[bytes] | None = None
        self._started = False
        self._request_lock = threading.Lock()
        self._writes: SimpleQueue[bytes | None] = SimpleQueue()
        self._write_results: SimpleQueue[OSError | None] = SimpleQueue()
        self._stdout_changed = threading.Condition()
        self._awaiting_line = mode != "rules"
        self._stdout_line: bytes | None = None
        self._stdout_error: RunnerError | None = None
        self._stdout_eof = False
        self._stderr_tail = bytearray()
        self._workers: list[threading.Thread] = []
        self.ready: dict = {}

    def __enter__(self) -> "Runner":
        if self._started:
            raise RunnerError("Runner can only be opened once")
        self._started = True
        try:
            process = subprocess.Popen(
                self._args,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                shell=False,
            )
        except OSError as error:
            raise RunnerError(f"Could not start runner: {error}") from error
        self._process = process
        try:
            self._start_workers(process)
            if self._mode != "rules":
                header = self._receive(time.monotonic() + self._timeout_s)
                if (
                    header.get("ready") is not True
                    or "id" in header
                    or not all(_valid_time(header.get(field)) for field in ("load_ms", "verify_ms"))
                ):
                    raise RunnerError("Runner readiness header is invalid")
                self.ready = header
            return self
        except RunnerError as error:
            self._abort(error)
        except BaseException:
            self._shutdown(graceful=False)
            raise

    def __exit__(
        self,
        exc_type: type[BaseException] | None,
        _exc_value: BaseException | None,
        _traceback: TracebackType | None,
    ) -> None:
        if self._process is None:
            return
        returncode, timed_out = self._shutdown(graceful=exc_type is None)
        if exc_type is not None:
            return
        if timed_out:
            raise self._diagnostic("Runner timed out during shutdown", returncode)
        if self._stdout_error is not None:
            raise self._diagnostic(str(self._stdout_error), returncode)
        if returncode != 0:
            raise self._diagnostic("Runner exited unsuccessfully", returncode)

    def request(self, payload: dict) -> dict:
        if not self._request_lock.acquire(blocking=False):
            raise RunnerError("Runner accepts one request at a time")
        try:
            process = self._process
            if process is None:
                raise RunnerError("Runner is closed")
            field = "prompt" if self._mode == "extract" else "text"
            line = _encode(payload, field)
            request_id = payload["id"]
            try:
                self._expect_line()
                started = time.monotonic()
                deadline = started + self._timeout_s
                self._send(line, deadline)
                result = self._receive(deadline)
                if result.get("id") != request_id or "ready" in result:
                    raise RunnerError("Runner response has an unexpected id or header")
                wall_ms = (time.monotonic() - started) * 1000
                rss_bytes, rss_reason = _peak_rss(process.pid)
                result.update(
                    wall_ms=wall_ms,
                    peak_rss_bytes=rss_bytes,
                    peak_rss_reason=rss_reason,
                )
                return result
            except RunnerError as error:
                self._abort(error)
            except BaseException:
                self._shutdown(graceful=False)
                raise
        finally:
            self._request_lock.release()

    def _start_workers(self, process: subprocess.Popen[bytes]) -> None:
        for name, action, stream in (
            ("stdin", self._write_stdin, process.stdin),
            ("stdout", self._read_stdout, process.stdout),
            ("stderr", self._drain_stderr, process.stderr),
        ):
            if stream is None:
                raise RunnerError(f"Runner {name} pipe was unavailable")
            worker = threading.Thread(
                target=action, args=(stream,), name=f"pulsys-g6-{process.pid}-{name}"
            )
            worker.start()
            self._workers.append(worker)

    def _write_stdin(self, stream: BinaryIO) -> None:
        try:
            with stream:
                while (line := self._writes.get()) is not None:
                    try:
                        stream.write(line)
                        stream.flush()
                    except OSError as error:
                        self._write_results.put(error)
                        return
                    self._write_results.put(None)
        except OSError as error:
            self._write_results.put(error)

    def _read_stdout(self, stream: BinaryIO) -> None:
        try:
            while line := stream.readline(_MAX_RESPONSE_LINE_BYTES + 1):
                with self._stdout_changed:
                    if len(line) > _MAX_RESPONSE_LINE_BYTES or not line.endswith(b"\n"):
                        raise RunnerError("Runner stdout has an oversized or incomplete line")
                    if not self._awaiting_line:
                        raise RunnerError("Unexpected additional line on runner stdout")
                    self._stdout_line = line
                    self._awaiting_line = False
                    self._stdout_changed.notify_all()
        except (OSError, RunnerError) as error:
            self._fail_stdout(RunnerError(str(error)))
        finally:
            with self._stdout_changed:
                self._stdout_eof = True
                self._stdout_changed.notify_all()

    def _drain_stderr(self, stream: BinaryIO) -> None:
        try:
            while chunk := os.read(stream.fileno(), _STDERR_TAIL_BYTES):
                self._stderr_tail.extend(chunk)
                del self._stderr_tail[:-_STDERR_TAIL_BYTES]
        except OSError as error:
            self._fail_stdout(RunnerError(f"Could not drain runner stderr: {error}"))

    def _fail_stdout(self, error: RunnerError) -> None:
        with self._stdout_changed:
            if self._stdout_error is None:
                self._stdout_error = error
            self._stdout_changed.notify_all()

    def _expect_line(self) -> None:
        with self._stdout_changed:
            if self._stdout_error is not None:
                raise self._stdout_error
            if self._stdout_eof:
                raise RunnerError("Runner stdout closed before request")
            self._awaiting_line = True

    def _send(self, line: bytes, deadline: float) -> None:
        self._writes.put(line)
        try:
            error = self._write_results.get(timeout=max(0, deadline - time.monotonic()))
        except Empty as error:
            raise RunnerError("Runner timed out sending a request") from error
        if error is not None:
            raise RunnerError(f"Could not send to runner: {error}") from error
        if time.monotonic() > deadline:
            raise RunnerError("Runner timed out sending a request")

    def _receive(self, deadline: float) -> dict:
        with self._stdout_changed:
            signalled = self._stdout_changed.wait_for(
                lambda: (
                    self._stdout_line is not None
                    or self._stdout_error is not None
                    or self._stdout_eof
                ),
                timeout=max(0, deadline - time.monotonic()),
            )
            if not signalled or time.monotonic() > deadline:
                raise RunnerError("Runner timed out reading a response")
            if self._stdout_error is not None:
                raise self._stdout_error
            line, self._stdout_line = self._stdout_line, None
            if line is None:
                raise RunnerError("Runner stdout closed before a complete response")
        return _decode(line)

    def _abort(self, error: RunnerError) -> Never:
        returncode, _ = self._shutdown(graceful=False)
        raise self._diagnostic(str(error), returncode) from error

    def _shutdown(self, *, graceful: bool) -> tuple[int | None, bool]:
        process, self._process = self._process, None
        if process is None:
            return None, False
        self._writes.put(None)
        timed_out = False
        if not graceful:
            process.kill()
        try:
            returncode = process.wait(timeout=_SHUTDOWN_TIMEOUT_S)
        except subprocess.TimeoutExpired:
            timed_out = True
            process.kill()
            returncode = process.wait()
        for worker in self._workers:
            worker.join()
        for stream in (process.stdin, process.stdout, process.stderr):
            if stream is not None:
                stream.close()
        return returncode, timed_out

    def _diagnostic(self, message: str, returncode: int | None) -> RunnerError:
        tail = self._stderr_tail.decode("utf-8", errors="replace").strip()
        return RunnerError(f"{message} (native exit {returncode})\n{tail}".rstrip())
