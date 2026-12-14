"""Measure the same two GGUF files on b13171 with one runner at a time."""

import argparse
import os
import re
import time
from pathlib import Path

from experiments.g6 import bank, native
from experiments.g6.client import Runner

from . import acquire, protocol, trace, vulkan, vulkan_activity, vulkan_dialogue_score, width
from .vulkan_runner import VulkanRunner

SMALL, LARGE = "qwen3-06b-q4", "qwen3-17b-oficial"
ORDER = ((SMALL, "cpu"), (SMALL, "vulkan"), (LARGE, "vulkan"), (LARGE, "cpu"))
CPU_BINARY = "g6-b13171-cpu.exe"
CPU_HASH = "fe3e1e438c85e8d017394d78aa3efd3ec122ad424b6f5bf1ee140507ee8d5753"
CPU_BUFFER = re.compile(r"CPU(?:_Mapped)?\s+model buffer size\s*=\s*(\d+(?:\.\d+)?) MiB")
MESSAGES = (
    *width.MEASURED,
    "Al salir del módulo sentí náuseas y tuve que sentarme.",
    "Corrijo el registro anterior, el pulso era de setenta y tres.",
    "No me duele la cabeza. Es mi colega quien se queja del ruido.",
    "Me desperté dos veces esta noche, pero ahora me encuentro bien.",
    "¿Puedes dejar esta nota y mostrarme el resumen de hoy?",
    "No estoy seguro de que la molestia haya desaparecido del todo.",
)


def _requests(name: str) -> list[dict]:
    template = bank.models()[name]["template"]
    return [
        width.payload(template, f"T{i:02}", message)
        for i, message in enumerate((width.WARMUP[0], *MESSAGES))
    ]


def _spec(name: str, device: str) -> dict:
    if (name, device) not in ORDER:
        raise ValueError("unexpected timing probe")
    files = vulkan._hashes()
    if device == "cpu":
        del files[vulkan.EXECUTABLE], files["ggml-vulkan.dll"]
        files[CPU_BINARY] = CPU_HASH
    model = bank.models()[name]
    return {
        "protocol": "g6-isolated-b13171-v1",
        "name": name,
        "device": device,
        "model_sha256": model["sha256"],
        "model_bytes": model["bytes"],
        "grammar": bank.file_digest(width.GRAMMAR),
        "files": files,
        "input_sha256": [protocol.fingerprint(request) for request in _requests(name)],
    }


def _verify_runner(runner: Path, spec: dict) -> None:
    if spec["device"] == "vulkan":
        vulkan.verify_engine(runner)
        return
    if os.environ.get("GGML_BACKEND_PATH") or list(Path.cwd().glob("ggml-*.dll")):
        raise ValueError("unexpected local backend override")
    if runner.name != CPU_BINARY or {p.name for p in runner.parent.glob("*.dll")} != set(
        spec["files"]
    ) - {CPU_BINARY}:
        raise ValueError("unexpected CPU runtime")
    for filename, expected in spec["files"].items():
        if bank.file_digest(runner.parent / filename) != expected:
            raise ValueError(f"wrong b13171 binary: {filename}")


def _receipt(device: str, diagnostic: str) -> dict:
    if device == "vulkan":
        layers = vulkan.offloaded_layers(diagnostic)
    else:
        if (
            "G6 CPU only" not in diagnostic.splitlines()
            or "Vulkan" in diagnostic
            or not any(float(n) > 0 for n in CPU_BUFFER.findall(diagnostic))
        ):
            raise ValueError("missing exclusive CPU receipt")
        layers = 0
    return {"offloaded_layers": layers, "startup_sha256": bank.digest(diagnostic.encode("utf8"))}


def _response(child: Runner, request: dict, binding: str) -> dict:
    result = child.request(request)
    return {**result, "input_sha256": protocol.fingerprint(request), "spec_sha256": binding}


def _run(runner: Path, storage: Path, spec: dict) -> tuple[dict, str]:
    name, device = spec["name"], spec["device"]
    model = bank.models()[name]
    if model["root"] != "project":
        raise ValueError("unexpected model root")
    weight = {**model, "path": "G6/" + model["path"], "root": "exports"}
    binding = width.text_hash(bank.encoded(spec))
    factory = VulkanRunner if device == "vulkan" else Runner
    requests = _requests(name)
    observed = {"started_utc": width.utc_now(), "start_ns": time.perf_counter_ns()}
    with width.grammar_environment(width.GRAMMAR):
        with factory(runner, "extract", model=weight, exports=storage, timeout_s=180) as child:
            ready_ms = (time.perf_counter_ns() - observed["start_ns"]) / 1e6
            start = {**child.ready, "process_ready_ms": ready_ms}
            trace._header({"spec": spec, "start": start}, name, acquire.EXTENDED, expected=spec)
            if child._process is None:
                raise ValueError("runner not open")
            observed["pid"] = child._process.pid
            print(name, device, "ready", observed["pid"], flush=True)
            if device == "vulkan":
                log = child.receipt()
            warmup = _response(child, requests[0], binding)
            if warmup["finish"] != "eog" or warmup["error"] is not None:
                raise ValueError("unexpected warmup termination")
            observed["measured_utc"] = width.utc_now()
            rows = []
            for request in requests[1:]:
                rows.append(_response(child, request, binding))
                print(name, device, request["id"], rows[-1]["finish"], flush=True)
            observed["last_reply_utc"] = width.utc_now()
        if device == "cpu":
            log = child._stderr_tail.decode("utf8", errors="replace")
    observed.update(_receipt(device, log))
    observed.update(finished_utc=width.utc_now(), end_ns=time.perf_counter_ns())
    return {
        "spec": spec,
        "start": start,
        "execution": observed,
        "warmup": warmup,
        "rows": rows,
    }, log


def _timeline(observed: dict, device: str, rows: list[dict], warmup: dict, start: dict) -> None:
    times = [
        vulkan_activity._utc(observed[key])
        for key in ("started_utc", "measured_utc", "last_reply_utc", "finished_utc")
    ]
    start_ns, end_ns = observed["start_ns"], observed["end_ns"]
    if (
        any(type(v) is not int or v <= 0 for v in (start_ns, end_ns, observed["pid"]))
        or start_ns >= end_ns
        or not times[0] < times[1] < times[2] <= times[3]
        or abs((end_ns - start_ns) / 1e9 - (times[3] - times[0]).total_seconds()) > 0.010
    ):
        raise ValueError("inconsistent probe clock")
    setup = start["process_ready_ms"] + warmup["wall_ms"]
    if (
        setup > (times[1] - times[0]).total_seconds() * 1000 + 0.01
        or sum(r["wall_ms"] for r in rows) > (times[2] - times[1]).total_seconds() * 1000 + 0.01
    ):
        raise ValueError("timing window shorter than requests")
    layers = observed["offloaded_layers"]
    if (
        type(layers) is not int
        or (layers <= 0 if device == "vulkan" else layers != 0)
        or not vulkan_activity._valid_digest(observed["startup_sha256"])
    ):
        raise ValueError("inconsistent device receipt")


def validate(data: dict, name: str, device: str) -> dict:
    warmup, rows, info = data["warmup"], data["rows"], data["start"]
    trace._header(
        {"spec": data["spec"], "start": info}, name, acquire.EXTENDED, expected=_spec(name, device)
    )
    responses = [warmup, *rows]
    binding = width.text_hash(bank.encoded(data["spec"]))
    if (
        [r["id"] for r in responses] != [req["id"] for req in _requests(name)]
        or [r["input_sha256"] for r in responses] != data["spec"]["input_sha256"]
        or any(r["spec_sha256"] != binding for r in responses)
        or warmup["finish"] != "eog"
        or warmup["error"] is not None
    ):
        raise ValueError("different warmup, request order or coverage")
    trace._generation_times(name, acquire.EXTENDED, [warmup])
    timings = trace._generation_times(name, acquire.EXTENDED, rows)
    _timeline(data["execution"], device, rows, warmup, info)
    return timings


def capture(name: str, device: str, runner: Path, storage: Path, out: Path) -> None:
    path = out.resolve()
    runner = runner.resolve(strict=True)
    storage = storage.resolve(strict=True)
    roots = (bank.ROOT.parents[1], storage, runner.parent)
    if any(path.is_relative_to(p) for p in roots) or any(
        (p / ".git").exists() for p in path.parents
    ):
        raise ValueError("keep timings separate from checkouts, models and engines")
    log_path = path.with_suffix(".startup.log")
    if path.exists() or log_path.exists() or path == log_path:
        raise FileExistsError("new output required")
    if time.get_clock_info("monotonic").implementation != "QueryPerformanceCounter()":
        raise ValueError("expected a high-resolution Windows clock")
    spec = _spec(name, device)
    _verify_runner(runner, spec)
    result, diagnostic = _run(runner, storage, spec)
    validate(result, name, device)
    if vulkan_dialogue_score.LOCAL_PATH.search(bank.encoded(result)):
        raise ValueError("local path in timing evidence")
    path.parent.mkdir(parents=True, exist_ok=True)
    with log_path.open("xb") as stream:
        stream.write(diagnostic.encode("utf8"))
    if bank.file_digest(log_path) != result["execution"]["startup_sha256"]:
        raise ValueError("startup diagnostic was not preserved")
    native.store_report(result, path)


def _equal_work(name: str, rows: dict) -> tuple[list[str], dict]:
    identical = []
    same_length = []
    for cpu, gpu in zip(rows[name, "cpu"], rows[name, "vulkan"], strict=True):
        if cpu["input_tokens"] != gpu["input_tokens"]:
            raise ValueError("token count differs across backends")
        if (
            cpu["finish"] == gpu["finish"] == "eog"
            and cpu["error"] is gpu["error"] is None
            and cpu["output"] == gpu["output"]
        ):
            identical.append(cpu["id"])
            if cpu["output_tokens"] == gpu["output_tokens"]:
                same_length.append(cpu["id"])
    result = {"ids": same_length}
    for device in ("cpu", "vulkan"):
        paired = [r for r in rows[name, device] if r["id"] in same_length]
        result[device] = (
            trace._generation_times(name, acquire.EXTENDED, paired) if paired else {"attempts": 0}
        )
    return identical, result


def compare(captures: list[dict]) -> dict:
    device_times = {}
    rows = {}
    previous = None
    for data, (name, device) in zip(captures, ORDER, strict=True):
        times = validate(data, name, device)
        execution = data["execution"]
        if previous and (
            execution["start_ns"] <= previous["end_ns"]
            or vulkan_activity._utc(execution["started_utc"])
            <= vulkan_activity._utc(previous["finished_utc"])
        ):
            raise ValueError("overlapping timing trials")
        previous = execution
        device_times.setdefault(name, {})[device] = times
        rows[name, device] = data["rows"]
    agreement, equal = {}, {}
    for name in (SMALL, LARGE):
        agreement[name], equal[name] = _equal_work(name, rows)
    return {"timings": device_times, "byte_identical_normal_ends": agreement, "equal_work": equal}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=(SMALL, LARGE))
    parser.add_argument("device", choices=("cpu", "vulkan"))
    for flag in ("runner", "storage", "out"):
        parser.add_argument(f"--{flag}", required=True, type=Path)
    args = parser.parse_args()
    capture(args.name, args.device, args.runner, args.storage, args.out)


if __name__ == "__main__":
    main()
