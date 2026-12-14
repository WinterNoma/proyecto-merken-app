"""Aggregate a completed supplementary trace. No individual examples are published."""

import argparse
from pathlib import Path

from experiments.g6 import bank
from experiments.g6.native import store_report
from experiments.g6_hf import pair_scores, score

from . import acquire, intent_scores, protocol, span_scores
from .trace import checked


def _control_source() -> str:
    key = "sources.json"
    digest = bank.verify_files(bank.ROOT / key, bank.ROOT.parent)
    if digest != intent_scores.RULE_MANIFESTS[key]:
        raise ValueError("historical host differs")
    return digest


def report(name: str, engine: str, folder: Path | None, path: Path, checksum: str) -> dict:
    data, samples, requests, rows = checked(name, engine, folder, path, checksum)
    by_id = {sample["id"]: row for sample, row in zip(samples, rows, strict=True)}
    if len(by_id) != len(rows):
        raise ValueError("duplicate source ID")
    if name in protocol.DECISIONS:
        verdicts = {key: row["answers"] for key, row in by_id.items()}
        return {**data, "intents": intent_scores.evaluate(verdicts)}
    if folder is None:
        raise ValueError("missing contrast sources")
    data["targets_sha256"] = pair_scores.FROZEN_SHA256[pair_scores.LABELS]
    if name in protocol.TEMPLATES:
        data["templates"] = span_scores.lists(folder, by_id)
    elif name == "gliner":
        detected = {key: [tuple(span) for span in row["answers"]] for key, row in by_id.items()}
        data["spans"] = span_scores.spans(folder, detected)
    elif name == "scope":
        proposed = {
            key: [(i, value) for (i, _), value in zip(req["spans"], row["answers"], strict=True)]
            for (key, row), req in zip(by_id.items(), requests, strict=True)
        }
        data["scope"] = span_scores.scope(folder, proposed)
    else:
        data["sources_sha256"] = _control_source()
        data["reference_day"] = score.REFERENCE_DAY.isoformat()
        predictions, effects = score.project_requests(samples, rows, requests)
        data["host"] = effects
        data["mentions"] = pair_scores.evaluate(folder, predictions)
    return data


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=(*protocol.NAMES, "intent-controls"))
    parser.add_argument(
        "--engine", choices=(acquire.CPU, acquire.NATIVE, acquire.FROZEN, acquire.EXTENDED)
    )
    parser.add_argument("--bank", type=Path)
    parser.add_argument("--raw", type=Path)
    parser.add_argument("--sha256")
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.name == "intent-controls":
        if any((args.engine, args.bank, args.raw, args.sha256)):
            parser.error("control inputs are frozen")
        result = intent_scores.controls()
    else:
        if not all((args.engine, args.raw, args.sha256)):
            parser.error("engine, raw file and hash are required")
        result = report(args.name, args.engine, args.bank, args.raw, args.sha256)
    store_report(result, args.out)


if __name__ == "__main__":
    main()
