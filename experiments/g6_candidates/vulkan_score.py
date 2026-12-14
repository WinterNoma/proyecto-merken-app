"""Verify sealed GPU runs before replaying the existing contrast and host metrics."""

import argparse
import re
from datetime import UTC, datetime
from pathlib import Path

from experiments.g6 import bank, native
from experiments.g6_hf import capture, pair_scores, score

from . import acquire, confirmed, protocol, trace, vulkan, vulkan_activity
from .report import _control_source

SEALED = protocol.ROOT / "vulkan_contrast.sha256.json"
SEALED_SHA256 = "0802265aa9ee738afb46ccf02ce5a0b9ebc48553c7e1f7f2dd6ed4d839fd07f1"
INITIAL_SOURCE = "b53b68600c1e561968cb08b9679b6de83b7e09185eb44d9af905f97f7f6aa0a5"


def _archived(name: str, digest: str) -> bool:
    if bank.file_digest(SEALED) != SEALED_SHA256:
        raise ValueError("changed Vulkan receipt list")
    return bank.decode(SEALED.read_text(encoding="utf8")).get(name) == digest


def recorded_spec(name: str, digest: str) -> dict:
    spec = vulkan.specification(name)
    if _archived(name, digest):
        spec["protocol"] = "g6-annex-es-v1"
        del spec["sources"]["vulkan_runner.py"]
        spec["sources"]["vulkan.py"] = INITIAL_SOURCE
    return spec


def _archived_buffers(log: str) -> None:
    for kind in ("compute", "KV"):
        match = re.search(rf"Vulkan0\s+{kind} buffer size\s*=\s*(\d+(?:\.\d+)?) MiB", log)
        if not match or float(match[1]) <= 0:
            raise ValueError("missing archived Vulkan buffer evidence")


def _utc(value: str) -> datetime:
    parsed = datetime.fromisoformat(value)
    if parsed.tzinfo != UTC:
        raise ValueError("expected a UTC recording")
    return parsed


def _evidence(values: dict) -> dict:
    if values.keys() != {"log", "pid", "layers", "started_utc"}:
        raise ValueError("unexpected GPU metadata")
    if type(values["pid"]) is not int or values["pid"] <= 0:
        raise ValueError("missing GPU process identity")
    layers = vulkan.offloaded_layers(values["log"])
    if type(values["layers"]) is not int or values["layers"] != layers:
        raise ValueError("missing or inconsistent GPU layer count")
    return {
        "pid": values["pid"],
        "layers": layers,
        "log_sha256": bank.digest(values["log"].encode("utf8")),
        "started_utc": values["started_utc"],
    }


def _ordered(rows: list[dict], requests: list[dict], evidence: dict, spec: dict) -> None:
    previous = _utc(evidence["started_utc"])
    binding = bank.digest(bank.encoded(spec).encode("utf8"))
    for row, request in zip(rows, requests, strict=True):
        recorded = _utc(row["completed_utc"])
        if (
            row["id"] != request["id"]
            or row["input_sha256"] != protocol.fingerprint(request)
            or row["spec_sha256"] != binding
            or recorded <= previous
            or (recorded - previous).total_seconds() * 1000 + 0.001 < row["wall_ms"]
        ):
            raise ValueError("GPU timestamps, order or input changed")
        previous = recorded


def checked(name: str, folder: Path, raw: Path, digest: str) -> tuple:
    content = raw.read_bytes()
    if bank.digest(content) != digest or not content.endswith(b"\n"):
        raise ValueError("incomplete GPU trace or different digest")
    header, *rows, trailer = [bank.decode(line) for line in content[:-1].decode("utf8").split("\n")]
    if len(rows) != capture.SIZE or bank.encoded(trailer) != bank.encoded(
        {"closed": True, "count": capture.SIZE}
    ):
        raise ValueError("incomplete GPU run")
    device_data = header.pop("execution")
    evidence = _evidence(device_data)
    if _archived(name, digest):
        _archived_buffers(device_data["log"])
    spec = recorded_spec(name, digest)
    trace._header(header, name, acquire.EXTENDED, expected=spec)
    samples = protocol.samples(name, folder)
    requests = protocol.payloads(name, samples, folder)
    _ordered(rows, requests, evidence, spec)
    timings = trace._generation_times(name, acquire.EXTENDED, rows)
    return (
        {
            **header,
            "execution": {**evidence, "finished_utc": rows[-1]["completed_utc"]},
            "capture_sha256": digest,
            "time": timings,
        },
        samples,
        requests,
        rows,
    )


def evaluate(name: str, folder: Path, raw: Path, digest: str, monitor: Path) -> tuple[dict, dict]:
    header, samples, requests, rows = checked(name, folder, raw, digest)
    header["activity"] = vulkan_activity.verify(
        name, digest, header["execution"], raw.with_suffix(".cpu.csv"), monitor
    )
    header["workload"] = "parallel-quality"
    common = {
        "sources_sha256": _control_source(),
        "reference_day": score.REFERENCE_DAY.isoformat(),
        "targets_sha256": pair_scores.FROZEN_SHA256[pair_scores.LABELS],
    }
    predictions, effects = score.project_requests(samples, rows, requests)
    rules = {s["id"]: confirmed._observe(s) for s in samples}
    combined = {s["id"]: confirmed._observe(s, r) for s, r in zip(samples, rows, strict=True)}
    cases, _ = pair_scores._bank(folder)
    if {key: case.text for key, case in cases.items()} != {s["id"]: s["text"] for s in samples}:
        raise ValueError("unaligned dialogue cases")
    memory = {
        **common,
        "name": name,
        "engine": vulkan.ENGINE,
        "capture_sha256": digest,
        "capture_spec_sha256": bank.digest(bank.encoded(header["spec"]).encode("utf8")),
        "inputs_sha256": capture.INPUT_SHA256,
        **confirmed._compare(cases, rules, combined),
    }
    mentions = pair_scores.evaluate(folder, predictions)
    return {**header, **common, "host": effects, "mentions": mentions}, memory


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=protocol.ORIGINALS)
    parser.add_argument("--sha256", required=True)
    for option in ("bank", "raw", "out", "monitor"):
        parser.add_argument(f"--{option}", type=Path, required=True)
    args = parser.parse_args()
    contrast, memory = evaluate(args.name, args.bank, args.raw, args.sha256, args.monitor)
    for subdir, data in (("contrast", contrast), ("confirmed", memory)):
        native.store_report(data, args.out / subdir / f"{args.name}.json")


if __name__ == "__main__":
    main()
