"""Parallel Vulkan dialogue runs, kept separate from the sealed CPU trajectories."""

import argparse
import os
import re
import time
from datetime import UTC, datetime
from pathlib import Path

from experiments.g6 import bank

from . import acquire, dialogue, intent_scores, protocol, trace, vulkan_runner

TARGET = "AMD Radeon RX 9070 XT"
ENGINES = {
    "aion": (
        "vulkan-b12531-aion",
        "g6-candidates-runner.exe",
        "vulkan_aion.sha256.json",
        "35bd46b3ca5fd0e284f5e92a0be1db92feba36b94b58b56494187b1eb549d61b",
    ),
    "bolt": (
        "vulkan-b13171",
        "g6-vulkan-runner.exe",
        "vulkan.sha256.json",
        "076813e48d0669b546583e23c47b0655e6fe61bd68479f7f04ebc81fc2ef10e0",
    ),
}


def specification(name: str) -> dict:
    engine, executable, registry, pin = ENGINES[name]
    path = protocol.ROOT / registry
    dialogue._check_manifest(path, pin)
    files = bank.decode(path.read_text(encoding="utf8"))
    spec = protocol.specification(name, engine)
    for module in (dialogue, vulkan_runner):
        code = Path(module.__file__)
        spec["sources"][code.name] = bank.file_digest(code)
    spec["sources"]["vulkan_dialogue.py"] = bank.file_digest(Path(__file__))
    return {
        **spec,
        "protocol": "g6-vulkan-dialogue-v1",
        "binary": files[executable],
        "registry": pin,
        "device": TARGET,
        "grammar": bank.file_digest(bank.ROOT / "runner/contract.gbnf"),
        "inputs": protocol.INPUTS,
        "sources_sha256": intent_scores.RULE_MANIFESTS["sources.json"],
    }


def verify_runner(name: str, runner: Path) -> None:
    _, executable, registry, checksum = ENGINES[name]
    path = protocol.ROOT / registry
    protocol.verify_manifest(path, checksum, base=runner.parent)
    files = bank.decode(path.read_text(encoding="utf8"))
    libraries = {p.name for p in runner.parent.glob("*.dll")}
    if runner.name != executable or libraries != set(files) - {executable}:
        raise ValueError("different GPU runtime")
    if os.environ.get("GGML_BACKEND_PATH") or list(Path.cwd().glob("ggml-*.dll")):
        raise ValueError("unexpected backend search path")


def layer_count(name: str, log: str) -> int:
    prefix = "selected Vulkan0: " if name == "aion" else "G6 Vulkan0 "
    counts = re.findall(r"offloaded (\d+)/(\d+) layers to GPU", log)
    if len(counts) != 1 or prefix + TARGET not in log.splitlines():
        raise ValueError("missing or ambiguous Radeon device")
    a, b = map(int, counts[0])
    model = re.search(r"Vulkan0\s+model buffer size\s*=\s*(\d+(?:\.\d+)?) MiB", log)
    if not a or a != b or not model or float(model[1]) <= 0:
        raise ValueError("incomplete Radeon layer receipt")
    return a


def _capture(child, started, spec, stream) -> int:
    from experiments.g6.capture import TraceFile

    name = spec["name"]
    start = {"process_ready_ms": (time.perf_counter() - started) * 1000, **child.ready}
    header = {"spec": spec, "start": start}
    trace._header(header, name, acquire.EXTENDED, expected=spec)
    if child._process is None:
        raise RuntimeError("GPU runner not open")
    log = child.receipt()
    header["execution"] = {
        "pid": child._process.pid,
        "started_utc": datetime.now(UTC).isoformat(),
        "layers": layer_count(name, log),
        "log": log,
    }
    recording = TraceFile({**spec, "mode": "extract"}, starts=[start], sink=stream)
    binding = dialogue._spec_digest(spec)
    recording.emit(header)
    print(name, "ready", flush=True)
    recording.send = lambda req: {**child.request(req), "spec_sha256": binding}
    for pos, _ in enumerate(dialogue._trials(name, dialogue._episodes(), recording.response), 1):
        print(
            name, pos, "/", dialogue.EPISODES, "episodes", len(recording.rows), "calls", flush=True
        )
    recording.require_complete()
    return len(recording.rows)


def capture(name: str, storage: Path, runner: Path, output: Path) -> None:
    destination = output.resolve()
    runner = runner.resolve(strict=True)
    roots = (bank.ROOT.parents[1], storage.resolve(), runner.parent)
    if any(destination.is_relative_to(p) for p in roots):
        raise ValueError("keep capture separate from sources and weights")
    if time.get_clock_info("monotonic").implementation != "QueryPerformanceCounter()":
        raise ValueError("requires a Windows high-resolution clock")
    dialogue._verify_host()
    spec = specification(name)
    verify_runner(name, runner)
    model = protocol.model_record(name)
    key = "PULSYS_G6_GRAMMAR"
    previous = os.environ.get(key)
    os.environ[key] = str(bank.ROOT / "runner/contract.gbnf")
    try:
        with destination.open("x", encoding="utf8", newline="\n") as stream:
            started = time.perf_counter()
            with vulkan_runner.VulkanRunner(
                runner, "extract", model=model, exports=storage, timeout_s=180
            ) as child:
                count = _capture(child, started, spec, stream)
            print(bank.encoded({"closed": True, "count": count}), file=stream)
    finally:
        if previous is None:
            del os.environ[key]
        else:
            os.environ[key] = previous
    print(name, bank.file_digest(destination), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=ENGINES)
    for key in ("storage", "runner", "out"):
        parser.add_argument(f"--{key}", required=True, type=Path)
    args = parser.parse_args()
    capture(args.name, args.storage, args.runner, args.out)
