"""Measure complete first-turn dialogue on Windows with the Android trial order."""

import argparse
import re
import sys
from dataclasses import asdict
from pathlib import Path
from time import perf_counter_ns

from experiments.extraccion.alarmas import cargar_catalogo

from .bank import ROOT, decode, digest, file_digest, index, models, turns
from .capture import signature
from .client import Runner
from .mobile import BUILDS, NAME, _checked_latency, messages
from .native import open_records, store_report
from .prompts import prompt
from .session import Episode, Predictor, Transcript, Turn
from .stats import timing

COMPARABLE = ("input_sha256", "input_tokens", "output_tokens", "finish", "error", "output")
DIRECT = ("wall_ms", "elapsed_ms", "ttft_ms", "last_token_ms", "peak_rss_bytes", "peak_rss_reason")
BASELINE = "g6-runner"
WINDOWS_REGISTRY = ROOT / "windows.sha256.json"
WINDOWS_VARIANTS = tuple(name.removeprefix("g6-") for name in BUILDS if name != BASELINE)


def _build(variant: str | None, binary: str) -> tuple[str, str]:
    if variant is None:
        return BASELINE, binary
    if variant not in WINDOWS_VARIANTS:
        raise ValueError(f"unknown Windows variant {variant}")
    registered = decode(WINDOWS_REGISTRY.read_text(encoding="utf-8"))
    if registered.keys() != BUILDS.keys():
        raise ValueError("wrong Windows executable registry keys")
    if not all(
        isinstance(sha, str) and re.fullmatch(r"[0-9a-f]{64}", sha) for sha in registered.values()
    ):
        raise ValueError("invalid SHA-256 in Windows executable registry")
    if len(set(registered.values())) != len(registered):
        raise ValueError("duplicate SHA-256 in Windows executable registry")
    name = f"g6-{variant}"
    if binary != registered[name]:
        raise ValueError(f"runner SHA-256 differs from the registration for {name}")
    return name, registered[BASELINE]


def _reference(raw: Path, expected: dict[str, str], binary: str) -> tuple[dict, dict]:
    capture = raw / f"{NAME}.jsonl"
    capture_sha = file_digest(capture)
    starts, rows = open_records(raw, NAME)
    if file_digest(capture) != capture_sha:
        raise ValueError("original desktop capture changed during validation")
    if any(start["binary"] != binary for start in starts):
        raise ValueError("runner differs from the original desktop capture")
    selected = index([row for row in rows if row["id"] in expected])
    if selected.keys() != expected.keys():
        raise ValueError("missing desktop trials")
    for key, formatted in expected.items():
        if selected[key]["input_sha256"] != digest(formatted.encode("utf-8")):
            raise ValueError(f"original desktop prompt differs for {key}")
    return {"capture_sha256": capture_sha, "starts": starts}, selected


def _preload_catalog() -> dict:
    sources = decode((ROOT / "sources.json").read_text(encoding="utf-8"))
    cargar_catalogo.cache_clear()
    started = perf_counter_ns()
    catalog = cargar_catalogo()
    load_ms = (perf_counter_ns() - started) / 1_000_000
    if catalog.sha256 != sources["asistente-piloto/fichas.json"]:
        cargar_catalogo.cache_clear()
        raise ValueError("preloaded catalogue differs from the verified source")
    return {"version": catalog.version, "sha256": catalog.sha256, "load_ms": load_ms}


def _timed_step(key: str, text: str, predict: Predictor | None = None) -> tuple[Turn, dict]:
    start = perf_counter_ns()
    turn = Episode().step(key, text, predict=predict)
    total_ms = (perf_counter_ns() - start) / 1_000_000
    return turn, {"id": key, "total_ms": total_ms, "r7_host_ms": turn.host_us / 1000}


def _rules_turn(key: str, text: str) -> dict:
    turn, costs = _timed_step(key, text)
    if turn.trace.response is not None:
        raise RuntimeError(f"rules unexpectedly requested inference for {key}")
    return costs


def _q4_turn(key: str, text: str, template: str, runner: Runner, reference: dict) -> dict:
    sent = []

    def predict(turn_id: str, message: str, history: Transcript) -> dict:
        formatted = prompt(template, message, history)
        sent.append((turn_id, history, formatted))
        return runner.request({"id": turn_id, "prompt": formatted})

    turn, costs = _timed_step(key, text, predict)
    if len(sent) != 1 or sent[0][:2] != (key, ()) or turn.trace.response is None:
        raise RuntimeError(f"expected one first-turn inference for {key}")
    current = {**turn.trace.response, "input_sha256": digest(sent[0][2].encode("utf-8"))}
    fields = ("id", *COMPARABLE, *DIRECT)
    if missing := set(fields) - current.keys():
        raise ValueError(f"native fields {', '.join(sorted(missing))} missing for {key}")
    original = {field: reference[field] for field in COMPARABLE}
    different = [
        field
        for field, value in original.items()
        if type(current[field]) is not type(value) or current[field] != value
    ]
    return {
        **costs,
        "predictor_ms": turn.trace.inference_ns / 1_000_000,
        "r7_error": turn.result.validacion_modelo.error,
        "native": {field: current[field] for field in fields},
        "original": original,
        "different": different,
    }


def _summary(rows: list[dict], *fields: str) -> dict:
    return {field: timing(row[field] for row in rows) for field in fields}


def measure(executable: Path, raw: Path, *, variant: str | None = None) -> dict:
    spec = signature(NAME)
    model = models()[NAME]
    expected = messages()
    texts = turns()
    binary = file_digest(executable)
    name, original_binary = _build(variant, binary)
    origin, reference = _reference(raw, expected, original_binary)
    catalog = _preload_catalog()

    rules = [_rules_turn(key, texts[key]) for key in expected]
    started = perf_counter_ns()
    with Runner(executable, spec["mode"], model=model) as runner:
        startup = {
            "binary": binary,
            "process_ready_ms": (perf_counter_ns() - started) / 1_000_000,
            **runner.ready,
        }
        q4 = [
            _q4_turn(key, texts[key], model["template"], runner, reference[key]) for key in expected
        ]

    return {
        "schema": 1,
        "platform": sys.platform,
        "signature": spec,
        "order": list(expected),
        "reference": origin,
        "catalog": catalog,
        "rules": {"time": _summary(rules, "total_ms", "r7_host_ms"), "turns": rules},
        "q4": {
            "startup": startup,
            "settings": {"name": name, **asdict(BUILDS[name])},
            "time": {
                **_summary(q4, "total_ms", "r7_host_ms", "predictor_ms"),
                "direct": _checked_latency([row["native"] for row in q4], first_position=1),
            },
            "turns": q4,
            "different": {row["id"]: row["different"] for row in q4 if row["different"]},
        },
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runner", type=Path, required=True)
    parser.add_argument("--raw", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--variant", choices=WINDOWS_VARIANTS)
    args = parser.parse_args()
    if args.out.exists():
        raise FileExistsError(args.out)
    store_report(measure(args.runner, args.raw, variant=args.variant), args.out)


if __name__ == "__main__":
    main()
