"""Compare the same twenty first-turn prompts across local processes."""

import argparse
import math
import re
from dataclasses import asdict
from pathlib import Path

from .bank import BANK, ROOT, decode, digest, encoded, models, read_lines, turns, verify_files
from .native import open_records, store_report
from .prompts import prompt
from .stats import latency
from .variants import VARIANTS, Variant

NAME = "qwen3-06b-q4"
AVD = "PulsysLocal37"
DEVICE = {"name": AVD, "api": 37, "abi": "x86_64", "page_bytes": 16384, "cpus": 2, "airplane": True}
REGISTRY = ROOT / "android.sha256.json"
BASELINE_BINARY = "a0684107ec0109af5bbfe6de563fda31daf2f858fc19e784d4c03d5ba0ccb981"
BUILDS = {"g6-runner": Variant(4, 4096), **{f"g6-{v}": spec for v, spec in VARIANTS.items()}}


def check_device(info: dict) -> None:
    if any(info.get(k) != v for k, v in DEVICE.items()) or info.get("airplane") is not True:
        raise ValueError("different test environment")


def registered(registry: Path, name: str, binary: str, library: str) -> dict:
    binaries = decode(registry.read_text(encoding="utf-8"))
    if binaries.keys() != {*BUILDS, "libc++_shared.so"} or len(set(binaries.values())) != len(
        binaries
    ):
        raise ValueError("incomplete or ambiguous executable registry")
    if not all(re.fullmatch(r"[a-f0-9]{64}", sha) for sha in binaries.values()):
        raise ValueError("invalid executable registry")
    if name not in BUILDS or binary != binaries[name] or library != binaries["libc++_shared.so"]:
        raise ValueError("unregistered variant or library")
    return {"name": name, **asdict(BUILDS[name])}


def _environment(engine: dict, registry: Path) -> dict:
    check_device(engine)
    if engine["sha256"] != models()[NAME]["sha256"]:
        raise ValueError("different Android weights")
    if engine.get("ready") is not True:
        raise ValueError("failed startup")
    name = engine.get("variant")
    if name is None and engine["runner"] == BASELINE_BINARY:
        name = "g6-runner"
    return registered(registry, name, engine["runner"], engine["cpp"])


def completion(records: list[dict]) -> dict:
    return {"exit": 0, "eof": True, "records_sha256": digest(encoded(records).encode())}


def _valid_time(value) -> bool:
    return type(value) in (int, float) and math.isfinite(value) and value >= 0


def _checked_latency(rows: list[dict], first_position: int) -> dict:
    for row in rows:
        elapsed, wall = row.get("elapsed_ms"), row.get("wall_ms")
        if not (_valid_time(elapsed) and _valid_time(wall) and 0 < elapsed <= wall):
            raise ValueError(f"missing or inconsistent timing: {row['id']}")
        start, end = row.get("ttft_ms"), row.get("last_token_ms")
        if not row["output"] and start is None and end is None:
            continue
        if not (_valid_time(start) and _valid_time(end) and start <= end <= elapsed):
            raise ValueError(f"missing or inconsistent token timing: {row['id']}")
    metrics = latency(rows)
    return {
        **metrics,
        "first_selected_id": rows[0]["id"],
        "first_selected_call": first_position,
    }


def _peak(row: dict) -> int:
    rss = row["guest_kib"].get("VmRSS")
    peak = row["guest_kib"].get("VmHWM")
    if type(peak) is not int or type(rss) is not int or not 0 < rss <= peak:
        raise ValueError("missing or inconsistent guest memory")
    return peak


def messages() -> dict[str, str]:
    verify_files(ROOT / "acquisition.sha256.json", ROOT)
    verify_files(BANK / "inputs.sha256.json", BANK)
    inputs = turns()
    template = models()[NAME]["template"]
    keys = [f"{batch}{i:02}.1" for i in range(1, 5) for batch in "NSIAE"]
    return {key: prompt(template, inputs[key]) for key in keys}


def compare(raw: Path, android: Path, registry: Path = REGISTRY) -> dict:
    records = read_lines(android)
    if len(records) < 3 or records[-1] != completion(records[:-1]):
        raise ValueError("incomplete process or modified Android trace")
    engine, *rows = records[:-1]
    desktop_starts, pc = open_records(raw, NAME)
    settings = _environment(engine, registry)
    texts = messages()
    if [row["id"] for row in rows] != list(texts):
        raise ValueError("missing, duplicate or reordered Android trials")
    selected = [row for row in pc if row["id"] in texts]
    if len(selected) != len(texts) or {r["id"] for r in selected} != set(texts):
        raise ValueError("missing or duplicate desktop trials")
    index = {row["id"]: row for row in selected}
    differences = {}
    for guest in rows:
        key = guest["id"]
        host = index[key]
        if any(r["input_sha256"] != digest(texts[key].encode()) for r in (host, guest)):
            raise ValueError(f"prompt differs: {key}")
        mismatch = [
            field
            for field in ("input_tokens", "output_tokens", "finish", "error", "output")
            if guest[field] != host[field]
        ]
        if mismatch:
            differences[key] = mismatch
    return {
        "same_weights": engine["sha256"],
        "paired": len(selected),
        "different": differences,
        "android": {
            "startup": engine,
            "settings": settings,
            "time": _checked_latency(rows, 1),
            "max_observed_vm_hwm_kib": max(map(_peak, rows)),
        },
        "desktop": {
            "startup": desktop_starts,
            "time": _checked_latency(selected, pc.index(selected[0]) + 1),
        },
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--raw", type=Path, required=True)
    parser.add_argument("--android", type=Path, nargs="+", required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--registry", type=Path, default=REGISTRY)
    args = parser.parse_args()
    for source in args.android:
        store_report(compare(args.raw, source, args.registry), args.out / f"{source.stem}.json")
