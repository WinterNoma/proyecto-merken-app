"""Acquire one set of supplementary predictions, offline, into external storage."""

import argparse
import os
import platform
import sys
from contextlib import ExitStack, contextmanager
from importlib import import_module, metadata
from pathlib import Path
from time import perf_counter, process_time

from experiments.g6 import bank
from experiments.g6.client import Runner, _peak_rss

from . import protocol

CPU = "python-cpu"
NATIVE = "llama-systemone"
FROZEN = "g6-runner"
EXTENDED = "llama-cpu"
PACKAGES = {
    "tde": ("onnxruntime",),
    "uno": ("onnxruntime",),
    "vela": ("onnxruntime",),
    "gliner": ("onnxruntime",),
    "laya-task": ("ai-edge-litert",),
    "laya-gguf": ("torch", "gguf"),
    "scope": ("torch", "transformers", "safetensors"),
    "rho": ("torch", "transformers", "safetensors"),
}


def binary(engine: str) -> str:
    if engine == FROZEN:
        return bank.decode((bank.ROOT / "windows.sha256.json").read_text(encoding="utf8"))[FROZEN]
    if engine == EXTENDED:
        return bank.decode((protocol.ROOT / "runner.json").read_text(encoding="utf8"))["sha256"]
    raise ValueError("unsupported binary")


def check_engine(name: str, engine: str) -> None:
    options = {CPU, NATIVE} if name == "laya-gguf" else {CPU}
    if name in protocol.GENERATIVE:
        if name in protocol.ORIGINALS:
            options = {FROZEN}
        elif name in protocol.TEMPLATES or name in ("lfm3", "aion"):
            options = {EXTENDED}
        else:
            options = {FROZEN, EXTENDED}
    if name not in protocol.NAMES or engine not in options:
        raise ValueError("incompatible model and engine")


def settings(name: str, engine: str) -> dict:
    check_engine(name, engine)
    config = protocol.specification(name, engine)
    if engine == NATIVE:
        config["engine_manifest"] = bank.file_digest(protocol.ROOT / "native.json")
    elif engine != CPU:
        grammar = None
        if name not in protocol.TEMPLATES:
            grammar = bank.file_digest(bank.ROOT / "runner/contract.gbnf")
        config.update(binary=binary(engine), grammar=grammar)
    return config


def _classify(model, request: dict, *, native_pid: int | None = None) -> dict:
    fields = {k: v for k, v in request.items() if k != "id"}
    wall_start, cpu_start = perf_counter(), process_time()
    answers = model.predict(**fields)
    cpu_ms = (process_time() - cpu_start) * 1000
    wall_ms = (perf_counter() - wall_start) * 1000
    memory, error = _peak_rss(native_pid if native_pid is not None else os.getpid())
    if error or not memory:
        raise RuntimeError(error or "missing peak memory")
    return {
        "id": request["id"],
        "answers": answers,
        "wall_ms": wall_ms,
        "cpu_ms": cpu_ms if native_pid is None else None,
        "peak_rss_bytes": memory,
    }


@contextmanager
def _classifier(config: dict, storage: Path):
    name = config["name"]
    if sys.platform != "win32":
        raise RuntimeError("Windows peak memory instrumentation required")
    for key in ("HF_HUB_OFFLINE", "HF_HUB_DISABLE_TELEMETRY"):
        if os.environ.get(key) != "1":
            raise ValueError(f"required offline setting {key}=1")
    versions = {pkg: metadata.version(pkg) for pkg in ("numpy", "tokenizers", *PACKAGES[name])}
    start = perf_counter()
    folder = protocol.verified_folder(storage, name)
    verified = perf_counter()
    adapter = import_module("." + protocol.module(name), package=__package__)
    with ExitStack() as stack:
        model = adapter.load(folder, threads=config["threads"])
        if hasattr(model, "close"):
            stack.callback(model.close)
        loaded = perf_counter()
        info = {
            "ready": True,
            "python": platform.python_version(),
            "packages": versions,
            "verify_ms": (verified - start) * 1000,
            "load_ms": (loaded - verified) * 1000,
        }
        yield info, lambda request: _classify(model, request)


def _verify_ggml(exe: Path) -> Path:
    files = bank.decode((protocol.ROOT / "native.json").read_text(encoding="utf8"))["files"]
    executable = exe.resolve(strict=True)
    folder = executable.parent
    if executable.name != "llama-server.exe":
        raise ValueError("expected the reference executable")
    actual = {
        p.name: bank.file_digest(p)
        for p in folder.iterdir()
        if p.suffix.lower() in (".dll", ".exe")
    }
    if actual != files:
        raise ValueError("reference binary or libraries differ")
    return executable


@contextmanager
def _systemone(config: dict, storage: Path, exe: Path):
    from . import laya_native

    started = perf_counter()
    exe = _verify_ggml(exe)
    folder = protocol.verified_folder(storage, config["name"])
    verified = perf_counter()
    model = laya_native.load(folder, threads=config["threads"], executable=exe)
    try:
        yield (
            {
                "ready": True,
                "psutil": metadata.version("psutil"),
                "verify_ms": (verified - started) * 1000,
                "load_ms": (perf_counter() - verified) * 1000,
            },
            lambda req: _classify(model, req, native_pid=model.pid),
        )
    except BaseException as error:
        try:
            model.close()
        except Exception as cleanup:
            error.add_note(f"Reference cleanup also failed: {type(cleanup).__name__}")
        raise
    else:
        model.close()


@contextmanager
def _generator(config: dict, storage: Path, exe: Path):
    if bank.file_digest(exe) != config["binary"]:
        raise ValueError("runner hash mismatch")
    key = "PULSYS_G6_GRAMMAR"
    previous = os.environ.pop(key, None)
    try:
        if config["engine"] == EXTENDED and config["grammar"]:
            os.environ[key] = str(bank.ROOT / "runner/contract.gbnf")
        model = protocol.model_record(config["name"])
        started = perf_counter()
        with Runner(exe, "extract", model=model, exports=storage, timeout_s=180) as child:
            if config["engine"] == EXTENDED and (
                "grammar_sha256" not in child.ready
                or child.ready["grammar_sha256"] != config["grammar"]
            ):
                raise ValueError("loaded grammar mismatch")
            info = {"process_ready_ms": (perf_counter() - started) * 1000, **child.ready}
            yield info, child.request
    finally:
        if previous is not None:
            os.environ[key] = previous
        else:
            os.environ.pop(key, None)


def capture(
    name: str, engine: str, storage: Path, folder: Path | None, output: Path, runner: Path | None
) -> None:
    if output.resolve().is_relative_to(bank.ROOT.parents[1]):
        raise ValueError("keep traces outside the checkout")
    if output.resolve().is_relative_to(storage.resolve()):
        raise ValueError("keep traces separate from model storage")
    if (engine == CPU) != (runner is None):
        raise ValueError("only GGUF needs an executable")
    config = settings(name, engine)
    requests = protocol.payloads(name, protocol.samples(name, folder), folder)
    if runner is None:
        factory = _classifier(config, storage)
    elif engine == NATIVE:
        factory = _systemone(config, storage, runner)
    else:
        factory = _generator(config, storage, runner)
    with output.open("x", encoding="utf8", newline="\n") as stream:
        with factory as (info, predict):
            print(bank.encoded({"spec": config, "start": info}), file=stream, flush=True)
            print(name, "ready", flush=True)
            for pos, request in enumerate(requests, 1):
                signature = protocol.fingerprint(request)
                response = predict(request)
                response["input_sha256"] = signature
                print(bank.encoded(response), file=stream, flush=True)
                if pos % 10 == 0 or pos == len(requests):
                    print(name, pos, "/", len(requests), flush=True)
        print(bank.encoded({"closed": True, "count": len(requests)}), file=stream)
    print(name, bank.file_digest(output), flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=protocol.NAMES)
    parser.add_argument("--engine", required=True, choices=(CPU, NATIVE, FROZEN, EXTENDED))
    parser.add_argument("--storage", type=Path, required=True)
    parser.add_argument("--bank", type=Path)
    parser.add_argument("--runner", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    capture(args.name, args.engine, args.storage, args.bank, args.out, args.runner)


if __name__ == "__main__":
    main()
