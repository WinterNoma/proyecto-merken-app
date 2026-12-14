"""Capture the sealed client-turn probe on the existing b13171 Vulkan runtime."""

import argparse
import time
from datetime import datetime, timedelta
from pathlib import Path

from experiments.g6 import bank

from . import acquire, chats, isolated, protocol, trace, vulkan, vulkan_runner, vulkan_score, width

NAMES = (isolated.SMALL, "bolt")
INPUT_NAME = "probe.jsonl"
INPUT_SHA256 = "8a13ecb561cdf0cf8c01a5d2a16407c34aeae7e7ef6c8db53b6cf3e10e996239"
SIZE = 152
CLOCK = "QueryPerformanceCounter()"
ROW_FIELDS = {
    "id",
    "output",
    "finish",
    "error",
    "input_tokens",
    "output_tokens",
    "first_sample_ms",
    "last_sample_ms",
    "ttft_ms",
    "last_token_ms",
    "elapsed_ms",
    "wall_ms",
    "peak_rss_bytes",
    "peak_rss_reason",
    "input_sha256",
    "spec_sha256",
    "completed_utc",
}


def _external(path: Path) -> Path:
    resolved = path.resolve()
    if resolved.is_relative_to(bank.ROOT.parents[1]) or any(
        (parent / ".git").exists() for parent in resolved.parents
    ):
        raise ValueError("keep the intake probe outside Git checkouts")
    return resolved


def _samples(path: Path) -> list[dict]:
    source = _external(path)
    if path.name != INPUT_NAME or source.name != INPUT_NAME:
        raise ValueError("expected the sealed probe.jsonl inputs")
    content = source.read_bytes()
    if bank.digest(content) != INPUT_SHA256:
        raise ValueError("different intake input digest")
    rows = [bank.decode(line) for line in content.decode("utf8").removesuffix("\n").split("\n")]
    if len(rows) != SIZE or any(
        row.keys() != {"id", "text"}
        or row["id"] != f"T{pos:03}"
        or not isinstance(row["text"], str)
        or not row["text"].strip()
        for pos, row in enumerate(rows, 1)
    ):
        raise ValueError("different intake coverage, fields or order")
    return rows


def _model(name: str) -> dict:
    if name == "bolt":
        return protocol.model_record(name)
    if name != isolated.SMALL:
        raise ValueError("unknown intake probe model")
    model = bank.models()[name]
    if model["root"] != "project":
        raise ValueError("unexpected model root")
    return {**model, "path": "G6/" + model["path"], "root": "exports"}


def _requests(name: str, samples: list[dict]) -> list[dict]:
    if name == "bolt":
        return [{"id": s["id"], "prompt": chats.prompt(name, s["text"])} for s in samples]
    template = bank.models()[name]["template"]
    return [width.payload(template, s["id"], s["text"]) for s in samples]


def _spec(name: str, model: dict) -> dict:
    base = protocol.verify_manifest(bank.ROOT / "acquisition.sha256.json", protocol.BASE)
    sources = (chats, isolated, protocol, trace, vulkan, vulkan_runner, vulkan_score, width)
    paths = (Path(__file__), *(Path(module.__file__) for module in sources))
    return {
        "name": name,
        "protocol": "g6-vulkan-intake-probe-v1",
        "engine": vulkan.ENGINE,
        "base": base,
        "sources": {path.name: bank.file_digest(path) for path in paths},
        "inputs": INPUT_SHA256,
        "count": SIZE,
        "record_sha256": width.text_hash(bank.encoded(model)),
        "model_sha256": model["sha256"],
        "model_bytes": model["bytes"],
        "binary": vulkan._hashes()[vulkan.EXECUTABLE],
        "registry": vulkan.REGISTRY_SHA256,
        "device": vulkan.DEVICE,
        "grammar": bank.file_digest(vulkan.GRAMMAR),
        "clock": CLOCK,
    }


def _offset(epoch: datetime, origin: int) -> str:
    elapsed_us = (time.monotonic_ns() - origin) // 1000
    return (epoch + timedelta(microseconds=elapsed_us)).isoformat()


def capture(name: str, storage: Path, runner: Path, inputs: Path, out: Path) -> None:
    destination = _external(out)
    runner = runner.resolve(strict=True)
    storage = storage.resolve(strict=True)
    if destination == inputs.resolve() or any(
        destination.is_relative_to(root) for root in (storage, runner.parent)
    ):
        raise ValueError("keep captures separate from inputs, weights and engine")
    if time.get_clock_info("monotonic").implementation != CLOCK:
        raise ValueError("expected high-resolution Windows clock")
    model = _model(name)
    requests = _requests(name, _samples(inputs))
    spec = _spec(name, model)
    binding = width.text_hash(bank.encoded(spec))
    vulkan.verify_engine(runner)
    with destination.open("x", encoding="utf8", newline="\n") as stream, vulkan._grammar():
        started = time.perf_counter()
        with vulkan_runner.VulkanRunner(
            runner, "extract", model=model, exports=storage, timeout_s=180
        ) as child:
            header = vulkan._start(child, started, spec)
            epoch = vulkan_score._utc(header["execution"]["started_utc"])
            origin = time.monotonic_ns()
            print(bank.encoded(header), file=stream, flush=True)
            print(name, "ready", header["execution"]["pid"], flush=True)
            for pos, request in enumerate(requests, 1):
                row = isolated._response(child, request, binding)
                row["completed_utc"] = _offset(epoch, origin)
                print(bank.encoded(row), file=stream, flush=True)
                if pos % 20 == 0 or pos == SIZE:
                    print(name, pos, "/", SIZE, flush=True)
        trailer = {"closed": True, "count": SIZE, "finished_utc": _offset(epoch, origin)}
        print(bank.encoded(trailer), file=stream)
    print(name, bank.file_digest(destination), flush=True)


def checked(name: str, inputs: Path, raw: Path, digest: str) -> tuple[dict, list[dict], list[dict]]:
    model = _model(name)
    samples = _samples(inputs)
    content = _external(raw).read_bytes()
    if bank.digest(content) != digest or not content.endswith(b"\n"):
        raise ValueError("incomplete intake capture or different digest")
    records = [bank.decode(line) for line in content[:-1].decode("utf8").split("\n")]
    if len(records) != SIZE + 2:
        raise ValueError("incomplete intake capture")
    header, *rows, trailer = records
    if (
        trailer.keys() != {"closed", "count", "finished_utc"}
        or trailer["closed"] is not True
        or type(trailer["count"]) is not int
        or trailer["count"] != SIZE
    ):
        raise ValueError("incomplete intake closure")
    if header.keys() != {"spec", "start", "execution"} or any(
        row.keys() != ROW_FIELDS for row in rows
    ):
        raise ValueError("unexpected intake capture fields")
    spec = _spec(name, model)
    execution = vulkan_score._evidence(header.pop("execution"))
    trace._header(header, name, acquire.EXTENDED, expected=spec)
    requests = _requests(name, samples)
    timings = trace._generation_times(name, acquire.EXTENDED, rows)
    vulkan_score._ordered(rows, requests, execution, spec)
    finished = trailer["finished_utc"]
    if vulkan_score._utc(finished) < vulkan_score._utc(rows[-1]["completed_utc"]):
        raise ValueError("intake process closed before the last response")
    return (
        {
            "spec": spec,
            "execution": {**execution, "finished_utc": finished},
            "capture_sha256": digest,
            "time": timings,
        },
        samples,
        rows,
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=NAMES)
    for option in ("runner", "storage", "inputs", "out"):
        parser.add_argument(f"--{option}", type=Path, required=True)
    args = parser.parse_args()
    capture(args.name, args.storage, args.runner, args.inputs, args.out)


if __name__ == "__main__":
    main()
