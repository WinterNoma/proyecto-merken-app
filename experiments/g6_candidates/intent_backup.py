"""Post hoc intent-only fallback on completed Spanish captures, without model calls."""

import argparse
from pathlib import Path

from experiments.g6 import bank, native

from . import acquire, dialogue_score, intent_scores, protocol, trace


def baseline() -> intent_scores.Predictions:
    path = dialogue_score.CONTROLS
    if bank.file_digest(path) != dialogue_score.CONTROL_SHA256:
        raise ValueError("different frozen rule decisions")
    controls = bank.index(bank.read_lines(path))
    texts, _ = intent_scores._inputs()
    return {key: intent_scores._intent_vector(controls[key]["raw"]["intencion"]) for key in texts}


def _combine(rules: intent_scores.Predictions, model: intent_scores.Predictions) -> tuple:
    if rules.keys() != model.keys():
        raise ValueError("incomplete intent predictions")
    consult = {key for key, requests in rules.items() if not any(requests)}
    selected = {key: model[key] if key in consult else rules[key] for key in rules}
    return selected, len(consult)


def evaluate(name: str, engine: str, raw: Path, digest: str) -> dict:
    if name not in protocol.DECISIONS:
        raise ValueError("expected an intent classifier")
    _, samples, _, rows = trace.checked(name, engine, None, raw, digest)
    proposed = {sample["id"]: row["answers"] for sample, row in zip(samples, rows, strict=True)}
    selected, calls = _combine(baseline(), proposed)
    return {
        "name": name,
        "engine": engine,
        "controls_sha256": dialogue_score.CONTROL_SHA256,
        "capture_sha256": digest,
        "turns_requiring_model": calls,
        "turns_preserving_rules": len(selected) - calls,
        "intents": intent_scores.evaluate(selected),
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=protocol.DECISIONS)
    parser.add_argument("--engine", choices=(acquire.CPU, acquire.NATIVE), required=True)
    parser.add_argument("--raw", type=Path, required=True)
    parser.add_argument("--sha256", required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    native.store_report(evaluate(args.name, args.engine, args.raw, args.sha256), args.out)
