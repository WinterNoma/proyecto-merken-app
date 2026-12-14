"""Capture or replay the label-free G6 demonstration order probe."""

import argparse
import sys
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
from time import get_clock_info

from experiments.extraccion.contrato import cita_literal
from experiments.g6 import bank, native, prompts
from experiments.g6.project import validity
from experiments.g6_hf.capture import SIZE

from . import acquire, protocol, trace
from .report import _control_source

HISTORICAL = {
    "lfm25": (acquire.FROZEN, "c04af6adc494b2f576a67f7c4b68428800e035eff559feedc490e01c8d05eb6e"),
    "lfm3": (acquire.EXTENDED, "9e0e2c42bb18b3c1412a4df1ffcd366730eda80bc3340e16b25eac336615f90e"),
}
POSITIONS = (1, 11, 21, 31, 41, 51, 61, 71)
PROBE = "g6-example-order-1"
VARIANTS = ("original", "inverted", "no_examples")
IDENTITIES = ("example_1", "example_2", "other", "unusable")


@dataclass(frozen=True)
class Plan:
    design: dict
    config: dict
    examples: tuple[dict, dict]
    texts: list[str]
    original: list[dict]
    requests: list[tuple[str, dict]]


def _system_variants(system: str) -> tuple[dict[str, str], tuple[dict, dict]]:
    prefix, *examples = system.rsplit("\n", 4)
    marker = "Mensaje: "
    if (
        len(examples) != 4
        or marker in prefix
        or system.count(marker) != 2
        or not all(
            line.startswith(marker) and line[len(marker) :].strip() for line in examples[::2]
        )
        or not all(validity(line, rules=False)["schema"] for line in examples[1::2])
    ):
        raise ValueError("expected two complete trailing demonstration blocks")
    first_text, first_json, second_text, second_json = examples
    first, second = bank.decode(first_json), bank.decode(second_json)
    if first == second:
        raise ValueError("expected distinct demonstration objects")
    return {
        "original": system,
        "inverted": "\n".join((prefix, second_text, second_json, first_text, first_json)),
        "no_examples": prefix,
    }, (first, second)


def _variant_request(request: dict, system: str, replacement: str) -> dict:
    prompt = request["prompt"]
    if prompt.count(system) != 1:
        raise ValueError("original system must occur exactly once in the verified wrapper")
    return {**request, "prompt": prompt.replace(system, replacement, 1)}


def _plan(name: str, folder: Path, base: Path) -> Plan:
    engine, checksum = HISTORICAL[name]
    prior, samples, requests, rows = trace.checked(name, engine, folder, base, checksum)
    if len(samples) != SIZE:
        raise ValueError("expected the full contrast set in physical file order")
    systems, examples = _system_variants(prompts.SYSTEM)
    return Plan(
        design={
            "protocol": PROBE,
            "historical_sha256": checksum,
            "positions": list(POSITIONS),
            "system_sha256": {
                key: bank.digest(value.encode("utf8")) for key, value in systems.items()
            },
            "contract_sources_sha256": _control_source(),
        },
        config=prior["spec"],
        examples=examples,
        texts=[samples[position - 1]["text"] for position in POSITIONS],
        original=[rows[position - 1] for position in POSITIONS],
        requests=[
            (variant, _variant_request(requests[position - 1], prompts.SYSTEM, systems[variant]))
            for position in POSITIONS
            for variant in VARIANTS[1:]
        ],
    )


def _verify_responses(plan: Plan, rows: list[dict]) -> None:
    if len(rows) != len(plan.requests):
        raise ValueError("incomplete demonstration capture")
    for row, (variant, request) in zip(rows, plan.requests, strict=True):
        if (
            row.get("variant") != variant
            or row.get("id") != request["id"]
            or row.get("input_sha256") != protocol.fingerprint(request)
        ):
            raise ValueError("different variant, prompt fingerprint or response ID")
    trace._generation_times(plan.config["name"], plan.config["engine"], rows)


def _external(path: Path) -> Path:
    resolved = path.resolve()
    if resolved.is_relative_to(bank.ROOT.parents[1]):
        raise ValueError("keep raw responses outside the checkout")
    return resolved


def capture(name: str, folder: Path, base: Path, storage: Path, runner: Path, output: Path) -> None:
    if _external(output).is_relative_to(storage.resolve()):
        raise ValueError("keep raw responses separate from model storage")
    if sys.platform == "win32" and not get_clock_info("monotonic").implementation.startswith(
        "QueryPerformanceCounter"
    ):
        raise ValueError("capture requires a Python monotonic clock using QueryPerformanceCounter")
    plan = _plan(name, folder, base)
    config, rows = plan.config, []
    with output.open("x", encoding="utf8", newline="\n") as stream:
        with acquire._generator(config, storage, runner) as (info, predict):
            trace._header({"spec": config, "start": info}, name, config["engine"], expected=config)
            header = {"design": plan.design, "spec": config, "start": info}
            print(bank.encoded(header), file=stream, flush=True)
            print(name, "ready", flush=True)
            for variant, request in plan.requests:
                response = {
                    **predict(request),
                    "variant": variant,
                    "input_sha256": protocol.fingerprint(request),
                }
                rows.append(response)
                print(bank.encoded(response), file=stream, flush=True)
        _verify_responses(plan, rows)
        print(bank.encoded({"closed": True, "count": len(rows)}), file=stream)
    print(name, bank.file_digest(output), flush=True)


def _read_capture(plan: Plan, path: Path, checksum: str) -> list[dict]:
    payload = _external(path).read_bytes()
    if bank.digest(payload) != checksum:
        raise ValueError("capture hash mismatch")
    records = [bank.decode(line) for line in payload.decode("utf8").removesuffix("\n").split("\n")]
    if len(records) < 2:
        raise ValueError("incomplete demonstration capture")
    header, *rows, trailer = records
    if (
        trailer != {"closed": True, "count": len(plan.requests)}
        or trailer["closed"] is not True
        or type(trailer["count"]) is not int
    ):
        raise ValueError("incomplete demonstration capture")
    if bank.encoded(header.pop("design", None)) != bank.encoded(plan.design):
        raise ValueError("different demonstration design")
    config = plan.config
    trace._header(header, config["name"], config["engine"], expected=config)
    _verify_responses(plan, rows)
    return rows


def _observe(rows: list[dict], texts: list[str], examples: tuple[dict, dict]) -> tuple[dict, list]:
    stops = Counter(row["finish"] for row in rows)
    metrics = {
        "attempts": len(rows),
        "stop_eog": stops["eog"],
        "stop_limit": stops["limit"],
        "stop_timeout": stops["timeout"],
        "stop_error": stops["error"],
        "responses_with_error": sum(bool(row.get("error")) for row in rows),
        "schema_valid": 0,
        "usable_schema_valid": 0,
        "exact_example_1": 0,
        "exact_example_2": 0,
        "fact_quotes_present": 0,
        "fact_quotes_absent": 0,
        "absent_fact_quotes_matching_an_example": 0,
    }
    example_quotes = {fact["cita"] for example in examples for fact in example["hechos"]}
    identities = []
    for row, text in zip(rows, texts, strict=True):
        schema = validity(row["output"], rules=False)["schema"]
        metrics["schema_valid"] += schema
        if not schema or row.get("error") or row["finish"] not in ("eog", "limit"):
            identities.append("unusable")
            continue
        metrics["usable_schema_valid"] += 1
        obj = bank.decode(row["output"])
        identity = next(
            (key for key, example in zip(IDENTITIES[:2], examples, strict=True) if obj == example),
            "other",
        )
        identities.append(identity)
        if identity != "other":
            metrics[f"exact_{identity}"] += 1
        quotes = [fact["cita"] for fact in obj["hechos"]]
        absent = [quote for quote in quotes if not cita_literal(quote, text)]
        metrics["fact_quotes_present"] += len(quotes) - len(absent)
        metrics["fact_quotes_absent"] += len(absent)
        metrics["absent_fact_quotes_matching_an_example"] += sum(
            q in example_quotes for q in absent
        )
    return metrics, identities


def replay(name: str, folder: Path, base: Path, raw: Path, checksum: str) -> dict:
    plan = _plan(name, folder, base)
    rows = _read_capture(plan, raw, checksum)
    by_variant = {"original": plan.original}
    by_variant.update({key: [row for row in rows if row["variant"] == key] for key in VARIANTS[1:]})
    observations = {
        key: _observe(value, plan.texts, plan.examples) for key, value in by_variant.items()
    }
    transitions = Counter(
        zip(observations["original"][1], observations["inverted"][1], strict=True)
    )
    return {
        **plan.design,
        "model": name,
        "capture_sha256": checksum,
        "engine": plan.config["engine"],
        "engine_sha256": plan.config["binary"],
        "model_record_sha256": plan.config["record_sha256"],
        "inputs_sha256": plan.config["inputs"],
        "variants": {key: value[0] for key, value in observations.items()},
        "inversion_identity_transitions": {
            before: {after: transitions[before, after] for after in IDENTITIES}
            for before in IDENTITIES
        },
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest="mode", required=True)
    for mode in ("capture", "replay"):
        command = modes.add_parser(mode)
        command.add_argument("name", choices=HISTORICAL)
        command.add_argument("--bank", type=Path, required=True)
        command.add_argument("--base", type=Path, required=True)
        command.add_argument("--out", type=Path, required=True)
        if mode == "capture":
            command.add_argument("--storage", type=Path, required=True)
            command.add_argument("--runner", type=Path, required=True)
        else:
            command.add_argument("--raw", type=Path, required=True)
            command.add_argument("--sha256", required=True)
    args = parser.parse_args()
    if args.mode == "capture":
        capture(args.name, args.bank, args.base, args.storage, args.runner, args.out)
    else:
        native.store_report(
            replay(args.name, args.bank, args.base, args.raw, args.sha256), args.out
        )


if __name__ == "__main__":
    main()
