"""Measure a pre-staged offline CLI in the disposable PulsysLocal37 emulator."""

import argparse
import json
import os
import re
import subprocess
import threading
from contextlib import contextmanager
from pathlib import Path
from queue import Queue
from tempfile import gettempdir
from time import monotonic

from .bank import digest, encoded, file_digest, models, read_lines
from .mobile import AVD, NAME, REGISTRY, check_device, completion, messages, registered
from .variants import VARIANTS

DEVICE_PATH = "/data/local/tmp/pulsys-g6-eval"
MEMORY = re.compile(r"^(VmHWM|VmRSS|VmSwap|RssAnon|RssFile|RssShmem|Threads):\s+(\d+)", re.M)
SERIAL = "emulator-5594"


def adb(*args: str, timeout_s: float = 20) -> str:
    return (
        subprocess.run(
            ["adb", "-s", SERIAL, *args], timeout=timeout_s, capture_output=True, check=True
        )
        .stdout.decode("utf-8")
        .strip()
    )


def guest_info() -> dict:
    devices = adb("emu", "avd", "name").splitlines()
    if not devices or devices[0] != AVD or adb("shell", "getprop", "ro.boot.qemu") != "1":
        raise ValueError("unexpected AVD")
    if adb("shell", "settings", "get", "global", "airplane_mode_on") != "1":
        raise ValueError("enable airplane mode on the disposable emulator")
    connection = adb("shell", "dumpsys", "connectivity")
    if not re.search(r"(?m)^\s*Active default network:\s*none\s*$", connection):
        raise ValueError("expected no default network")
    return {
        "name": AVD,
        "api": int(adb("shell", "getprop", "ro.build.version.sdk")),
        "abi": adb("shell", "getprop", "ro.product.cpu.abi"),
        "page_bytes": int(adb("shell", "getconf", "PAGESIZE")),
        "ram_kib": int(adb("shell", "cat", "/proc/meminfo").splitlines()[0].split()[1]),
        "cpus": int(adb("shell", "getconf", "_NPROCESSORS_ONLN")),
        "airplane": True,
    }


def memory(pid: int) -> dict[str, int]:
    values = dict(MEMORY.findall(adb("shell", "cat", f"/proc/{pid}/status")))
    if not {"VmRSS", "VmHWM"} <= values.keys():
        raise ValueError("missing guest memory diagnostics")
    return {key: int(amount) for key, amount in values.items()}


def verify_device(executable: Path, library: Path, registry: Path) -> dict:
    info = guest_info()
    check_device(info)
    if executable.name not in {f"g6-{v}" for v in ("runner", *VARIANTS)}:
        raise ValueError("unknown executable")
    for local, remote, key in (
        (executable, executable.name, "runner"),
        (library, "libc++_shared.so", "cpp"),
    ):
        sha = file_digest(local)
        actual = adb("shell", "sha256sum", f"{DEVICE_PATH}/{remote}").split()
        if not actual or sha != actual[0]:
            raise ValueError(f"guest file mismatch: {remote}")
        info[key] = sha
    registered(registry, executable.name, info["runner"], info["cpp"])
    model = models()[NAME]
    remote_model = adb("shell", "sha256sum", f"{DEVICE_PATH}/model.gguf", timeout_s=120).split()
    if not remote_model or remote_model[0] != model["sha256"]:
        raise ValueError("different model")
    return {**info, "variant": executable.name, "sha256": model["sha256"]}


def _drain(stream, lines: Queue):
    try:
        while line := stream.readline(1_048_577):
            if not line.endswith(b"\n"):
                raise ValueError("invalid native line")
            lines.put(line, timeout=5)
    except (ValueError, OSError) as error:
        lines.put(error, timeout=5)
    finally:
        lines.put(None, timeout=5)


def _read(lines: Queue, seconds: int):
    item = lines.get(timeout=seconds)
    if isinstance(item, Exception):
        raise item
    if item is None:
        raise RuntimeError("unexpected emulator EOF")
    return json.loads(item)


def _measure(stream, lines, started, metadata, report):
    pid = _read(lines, 45)
    if type(pid) is not int or pid <= 0:
        raise ValueError("expected positive process id")
    ready = _read(lines, 180)
    if ready.get("ready") is not True:
        raise RuntimeError("model failed to load")
    startup = {
        **metadata,
        "ready_wall_ms": (monotonic() - started) * 1000,
        "initial_kib": memory(pid),
        **ready,
    }
    print(encoded(startup), file=report, flush=True)
    for key, message in messages().items():
        request = encoded({"id": key, "prompt": message}).encode("utf-8") + b"\n"
        if len(request) > 8192:
            raise ValueError("ADB request is too large")
        tick = monotonic()
        stream.write(request)
        stream.flush()
        row = _read(lines, 150)
        wall = (monotonic() - tick) * 1000
        if row["id"] != key:
            raise ValueError("misaligned response")
        row.update(wall_ms=wall, input_sha256=digest(message.encode()), guest_kib=memory(pid))
        print(encoded(row), file=report, flush=True)
        print(
            key,
            row["finish"],
            row["output_tokens"],
            round(row["elapsed_ms"]),
            row["guest_kib"]["VmHWM"],
            flush=True,
        )
    stream.close()


@contextmanager
def _exclusive_avd():
    path = Path(gettempdir()) / f"pulsys-g6-{SERIAL}.lock"
    with path.open("a+b") as handle:
        handle.seek(0)
        try:
            if os.name == "nt":
                import msvcrt

                msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl

                fcntl.flock(handle.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as error:
            raise RuntimeError("AVD capture already in progress") from error
        yield


def _require_idle():
    lines = adb("shell", "ps", "-A", "-o", "NAME").splitlines()
    if not lines or lines[0].strip() != "NAME":
        raise RuntimeError("cannot verify guest process state")
    if any(line.strip().startswith("g6-") for line in lines[1:]):
        raise RuntimeError("guest process still running, do not reuse AVD")


def run_guest(executable: Path, library: Path, output: Path, registry: Path = REGISTRY):
    with _exclusive_avd():
        metadata = verify_device(executable, library, registry)
        _require_idle()
        try:
            _capture(executable, output, metadata)
        finally:
            _require_idle()
        footer = completion(read_lines(output))
        with output.open("a", encoding="utf-8", newline="\n") as report:
            print(encoded(footer), file=report)


def _capture(executable: Path, output: Path, metadata: dict):
    model = models()[NAME]
    if type(model["bytes"]) is not int or not re.fullmatch(r"[0-9a-f]{64}", model["sha256"]):
        raise ValueError("invalid model metadata")
    command = (
        f"cd {DEVICE_PATH} && export LD_LIBRARY_PATH={DEVICE_PATH} && echo $$ && "
        f"exec ./{executable.name} extract {DEVICE_PATH}/model.gguf {model['bytes']} {model['sha256']}"
    )
    lines = Queue(maxsize=8)
    with output.open("x", encoding="utf-8", newline="\n") as report:
        started = monotonic()
        with subprocess.Popen(
            ["adb", "-s", SERIAL, "shell", "-T", command],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
        ) as process:
            reader = threading.Thread(target=_drain, args=(process.stdout, lines), daemon=True)
            reader.start()
            try:
                _measure(process.stdin, lines, started, metadata, report)
                if process.wait(timeout=20) != 0:
                    raise RuntimeError("emulator process failed")
                if lines.get(timeout=8) is not None:
                    raise ValueError("unexpected additional output")
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait(timeout=10)
                reader.join(timeout=8)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--executable", type=Path, required=True)
    parser.add_argument("--library", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--registry", type=Path, default=REGISTRY)
    args = parser.parse_args()
    run_guest(args.executable, args.library, args.out, args.registry)
