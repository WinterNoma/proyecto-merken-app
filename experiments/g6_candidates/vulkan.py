"""Independent Vulkan capture for historical controls on the Spanish contrast set."""

import argparse
import os
import re
import time
from contextlib import contextmanager
from datetime import UTC, datetime, timedelta
from pathlib import Path

from experiments.g6 import bank

from . import acquire, protocol, trace, vulkan_runner
from .vulkan_runner import VulkanRunner as Runner

ENGINE = "vulkan-b13171"
DEVICE = "AMD Radeon RX 9070 XT"
EXECUTABLE = "g6-vulkan-runner.exe"
REGISTRY = protocol.ROOT / "vulkan.sha256.json"
REGISTRY_SHA256 = "076813e48d0669b546583e23c47b0655e6fe61bd68479f7f04ebc81fc2ef10e0"
GRAMMAR = bank.ROOT / "runner/contract.gbnf"


def _hashes() -> dict:
    if bank.file_digest(REGISTRY) != REGISTRY_SHA256:
        raise ValueError("different Vulkan distribution")
    return bank.decode(REGISTRY.read_text(encoding="utf8"))


def specification(name: str) -> dict:
    if name not in protocol.ORIGINALS:
        raise ValueError("not an outstanding contrast control")
    spec = protocol.specification(name, ENGINE)
    spec["sources"]["vulkan.py"] = bank.file_digest(Path(__file__))
    spec["sources"]["vulkan_runner.py"] = bank.file_digest(Path(vulkan_runner.__file__))
    spec["protocol"] = "g6-vulkan-contrast-v2"
    return {
        **spec,
        "binary": _hashes()[EXECUTABLE],
        "registry": REGISTRY_SHA256,
        "device": DEVICE,
        "grammar": bank.file_digest(GRAMMAR),
    }


def verify_engine(runner: Path) -> None:
    if runner.name != EXECUTABLE:
        raise ValueError("unexpected Vulkan runner")
    if os.environ.get("GGML_BACKEND_PATH") or list(Path.cwd().glob("ggml-*.dll")):
        raise ValueError("unexpected local backend override")
    protocol.verify_manifest(REGISTRY, REGISTRY_SHA256, base=runner.parent)
    libraries = {p.name for p in runner.parent.glob("*.dll")}
    if libraries != set(_hashes()) - {EXECUTABLE}:
        raise ValueError("unexpected Vulkan libraries")


def offloaded_layers(log: str) -> int:
    matches = re.findall(r"offloaded (\d+)/(\d+) layers to GPU", log)
    if len(matches) != 1 or f"G6 Vulkan0 {DEVICE}" not in log.splitlines():
        raise ValueError("expected a single Vulkan offload on the test Radeon")
    loaded, total = map(int, matches[0])
    model = re.search(r"Vulkan0\s+model buffer size\s*=\s*(\d+(?:\.\d+)?) MiB", log)
    if not loaded or loaded != total or not model or float(model[1]) <= 0:
        raise ValueError("incomplete Vulkan offload")
    return loaded


@contextmanager
def _grammar():
    key = "PULSYS_G6_GRAMMAR"
    previous = os.environ.get(key)
    try:
        os.environ[key] = str(GRAMMAR)
        yield
    finally:
        if previous is None:
            del os.environ[key]
        else:
            os.environ[key] = previous


def _start(child: Runner, started: float, spec: dict) -> dict:
    info = {"process_ready_ms": (time.perf_counter() - started) * 1000, **child.ready}
    raw = {"spec": spec, "start": info}
    trace._header(raw, spec["name"], acquire.EXTENDED, expected=spec)
    if child._process is None:
        raise RuntimeError("Vulkan process closed before capture")
    log = child.receipt()
    return {
        **raw,
        "execution": {
            "pid": child._process.pid,
            "layers": offloaded_layers(log),
            "log": log,
            "started_utc": datetime.now(UTC).isoformat(),
        },
    }


def capture(name: str, storage: Path, runner: Path, folder: Path, output: Path) -> None:
    destination = output.resolve()
    roots = (bank.ROOT.parents[1], storage.resolve(), folder.resolve(), runner.resolve().parent)
    if any(destination.is_relative_to(p) for p in roots):
        raise ValueError("keep captures outside sources, weights, engine and bank")
    if time.get_clock_info("monotonic").implementation != "QueryPerformanceCounter()":
        raise ValueError("expected high-resolution Windows clock")
    spec = specification(name)
    runner = runner.resolve(strict=True)
    verify_engine(runner)
    requests = protocol.payloads(name, protocol.samples(name, folder), folder)
    model = protocol.model_record(name)
    binding = bank.digest(bank.encoded(spec).encode("utf8"))
    with destination.open("x", encoding="utf8", newline="\n") as stream, _grammar():
        started = time.perf_counter()
        with Runner(runner, "extract", model=model, exports=storage, timeout_s=180) as child:
            header = _start(child, started, spec)
            epoch = datetime.fromisoformat(header["execution"]["started_utc"])
            origin = time.monotonic_ns()
            print(bank.encoded(header), file=stream, flush=True)
            print(name, "ready", flush=True)
            for pos, request in enumerate(requests, 1):
                response = child.request(request)
                offset = timedelta(microseconds=(time.monotonic_ns() - origin) // 1000)
                response.update(
                    input_sha256=protocol.fingerprint(request),
                    spec_sha256=binding,
                    completed_utc=(epoch + offset).isoformat(),
                )
                print(bank.encoded(response), file=stream, flush=True)
                if pos % 10 == 0 or pos == len(requests):
                    print(name, pos, "/", len(requests), flush=True)
        print(bank.encoded({"closed": True, "count": len(requests)}), file=stream)
    print(name, bank.file_digest(destination), flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=protocol.ORIGINALS)
    for option in ("storage", "runner", "bank", "out"):
        parser.add_argument(f"--{option}", type=Path, required=True)
    args = parser.parse_args()
    capture(args.name, args.storage, args.runner, args.bank, args.out)


if __name__ == "__main__":
    main()
