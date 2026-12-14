"""Replay the two host paths before reading the separate mention annotations."""

import argparse
from collections import Counter
from collections.abc import Iterable
from datetime import date
from pathlib import Path
from typing import TYPE_CHECKING

from experiments.g6.bank import ROOT, decode, digest, verify_files
from experiments.g6.mobile import _checked_latency, _valid_time
from experiments.g6.native import store_report

from .capture import CANDIDATES, INPUTS, inputs, requests, specification

if TYPE_CHECKING:
    from experiments.g6.session import Episode

REFERENCE_DAY = date(2026, 12, 14)


def _episode() -> "Episode":
    from experiments.extraccion.politica import Memoria
    from experiments.g6.session import Episode

    return Episode(memory=Memoria(fecha_referencia=REFERENCE_DAY))


def replay_one(source: dict, row: dict) -> tuple[dict, dict]:
    from experiments.g6.project import admitted, validity

    _check_generation(row)
    key, text = source["id"], source["text"]
    baseline = _episode().step(key, text)
    combined = _episode().step(key, text, predict=lambda *_: row)
    if combined.trace.response is None:
        raise ValueError("missing model step")
    original = baseline.trace.rules.extraccion_json
    if (
        original != combined.trace.rules.extraccion_json
        or not validity(original, rules=True)["schema"]
    ):
        raise ValueError("inconsistent or invalid rules extraction")
    usable = not row.get("error") and row["finish"] in ("eog", "limit")
    valid = usable and validity(row["output"], rules=False)["schema"]
    model = admitted(combined.result.validacion_modelo)
    if model is not None and not valid:
        raise ValueError("invalid model response admitted")
    facts = {
        "id": key,
        "rules": decode(original)["hechos"],
        "raw": decode(row["output"])["hechos"] if valid else None,
        "admitted": model["hechos"] if model is not None else None,
    }
    effect = {
        "action_id_changed": baseline.result.accion.id != combined.result.accion.id,
        "rules_help": baseline.result.accion.id == "ayuda",
        "combined_help": combined.result.accion.id == "ayuda",
        "error": combined.result.validacion_modelo.error,
    }
    return facts, effect


def _check_generation(row: dict) -> None:
    finish, error = row["finish"], row.get("error")
    tokens = row["output_tokens"]
    if type(tokens) is not int or not 0 <= tokens <= 384 or (tokens == 0 and row["output"]):
        raise ValueError("invalid output token count")
    if finish == "limit" and tokens != 384:
        raise ValueError("inconsistent token limit")
    if finish in ("limit", "eog"):
        if error not in (None, "incomplete_output_utf8"):
            raise ValueError("inconsistent model error")
    elif finish == "timeout":
        if error != "timeout":
            raise ValueError("inconsistent timeout")
    elif finish != "error" or type(error) is not str or not error:
        raise ValueError("invalid model finish")
    if type(row["output"]) is not str:
        raise ValueError("invalid output")


def _timings(rows: list[dict]) -> dict:
    for row in rows:
        tokens = row["input_tokens"]
        if type(tokens) is not int or not 0 <= tokens <= 4096:
            raise ValueError("invalid input token count")
        if (row["finish"] in ("eog", "limit") or row["output_tokens"]) and not (
            0 < tokens <= 4096 - 384
        ):
            raise ValueError("inconsistent context size")
        first, last = row.get("ttft_ms"), row.get("last_token_ms")
        if not row["output"] and (first is not None or last is not None):
            raise ValueError("no visible text to time")
        if row["output_tokens"] == 1 and first != last:
            raise ValueError("inconsistent single-token timing")
        if row["finish"] == "timeout" and (
            not _valid_time(row.get("elapsed_ms")) or row["elapsed_ms"] < 90_000
        ):
            raise ValueError("timeout before the native deadline")
        peak = row["peak_rss_bytes"]
        if peak is not None and (type(peak) is not int or peak <= 0):
            raise ValueError("invalid memory sample")
    safe = [{**row, "error": "native_error" if row.get("error") else None} for row in rows]
    timing = _checked_latency(safe, 1)
    del timing["first_selected_id"], timing["first_selected_call"]
    return timing


def _check_header(header: dict, name: str) -> None:
    if set(header) != {"spec", "start"} or header["spec"] != specification(name):
        raise ValueError("different engine or model")
    info = header["start"]
    fields = {"process_ready_ms", "load_ms", "verify_ms"}
    if set(info) != fields | {"ready"} or info["ready"] is not True:
        raise ValueError("invalid runner header")
    _check_ready_times(info)


def _check_ready_times(info: dict) -> None:
    if not all(_valid_time(info[key]) for key in ("process_ready_ms", "load_ms", "verify_ms")):
        raise ValueError("invalid runner timing")
    if info["process_ready_ms"] + 0.001 < info["verify_ms"] + info["load_ms"]:
        raise ValueError("process ready before verification and load completed")


def _read_capture(path: Path, checksum: str, name: str) -> tuple[dict, list[dict]]:
    data = path.read_bytes()
    if digest(data) != checksum:
        raise ValueError("capture hash mismatch")
    header, *rows, end = [
        decode(line) for line in data.decode("utf-8").removesuffix("\n").split("\n")
    ]
    _check_header(header, name)
    if end != {"closed": True, "count": len(rows)} or end["closed"] is not True:
        raise ValueError("capture did not close successfully")
    return header, rows


def project(samples: list[dict], rows: list[dict], template: str) -> tuple[list[dict], dict]:
    return project_requests(samples, rows, requests(samples, template))


def project_requests(
    samples: list[dict], rows: list[dict], messages: Iterable[dict]
) -> tuple[list[dict], dict]:
    predictions = []
    effects = Counter()
    errors = Counter()
    for source, payload, row in zip(samples, messages, rows, strict=True):
        expected = digest(payload["prompt"].encode("utf-8"))
        if row["id"] != payload["id"] or row["input_sha256"] != expected:
            raise ValueError("wrong input, order or response ID")
        facts, effect = replay_one(source, row)
        predictions.append(facts)
        error = effect.pop("error")
        if error:
            errors[error] += 1
        effects.update(effect)
    return predictions, {**effects, "validation_errors": dict(errors)}


def _prepare(samples: list[dict], path: Path, name: str, checksum: str) -> tuple[list[dict], dict]:
    header, rows = _read_capture(path, checksum, name)
    predictions, effects = project(samples, rows, header["spec"]["template"])
    return predictions, {
        **header,
        "capture_sha256": checksum,
        "time": _timings(rows),
        "host": effects,
    }


def report(bank: Path, raw: Path, hashes: dict[str, str]) -> dict:
    sources = verify_files(ROOT / "sources.json", ROOT.parent)
    if sources != "b3d57004a4e96f2cb0b4c643bd73d9bf4b8eee60b1439e5e50729ce4f5109a33":
        raise ValueError("historical host differs")
    samples = inputs(bank / INPUTS)
    if hashes.keys() != set(CANDIDATES):
        raise ValueError("both model hashes required")
    projections = {
        name: _prepare(samples, raw / f"{name}.jsonl", name, hashes[name]) for name in CANDIDATES
    }

    from .pair_scores import evaluate

    trials = {}
    for name, (predictions, findings) in projections.items():
        trials[name] = {**findings, "mentions": evaluate(bank, predictions)}
    primary, other = CANDIDATES
    if trials[primary]["mentions"]["rules"] != trials[other]["mentions"]["rules"]:
        raise ValueError("independent rules runs disagree")
    return {
        "sources_sha256": sources,
        "reference_day": REFERENCE_DAY.isoformat(),
        "models": trials,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bank", required=True, type=Path)
    parser.add_argument("--raw", required=True, type=Path)
    parser.add_argument("--primary-sha256", required=True)
    parser.add_argument("--large-sha256", required=True)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    hashes = dict(zip(CANDIDATES, [args.primary_sha256, args.large_sha256], strict=True))
    store_report(report(args.bank, args.raw, hashes), args.out)


if __name__ == "__main__":
    main()
