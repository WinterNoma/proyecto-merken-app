"""Post hoc Rho1 order and batch-size check on six synthetic messages."""

import argparse
import math
import os
from dataclasses import asdict
from itertools import combinations
from pathlib import Path

from experiments.g6 import bank, native

from . import acquire, protocol, rho, trace

_RECEIPT = "7e1824c31d9bdaa0f5f9445d00e60cec73b52c5c90f0394efaae6b480393ec4d"
_START = {
    "W01": "Enséñame mi pulso.",
    "W02": "Quiero leer el resumen y ver mi pulso.",
    "W03": "Ya he leído el resumen.",
}
_TURNS = ("A01.1", "C01.1", "I13.2")
_QUESTIONS = {f"Q{i}": text for i, text in enumerate(protocol.QUESTIONS, 1)}
_MODES = ("normal", "reversed", "single")
_METRICS = ("yes_logit", "no_logit", "p_yes", "margin")


def _reference() -> tuple[dict, dict]:
    path = protocol.ROOT / "results/intents/raw/rho.jsonl"
    _, samples, _, rows = trace.checked("rho", acquire.CPU, None, path, _RECEIPT)
    selected = {
        sample["id"]: (sample["text"], row["answers"])
        for sample, row in zip(samples, rows, strict=True)
        if sample["id"] in _TURNS
    }
    if selected.keys() != set(_TURNS) or len(set(_QUESTIONS.values())) != 6:
        raise ValueError("Unexpected Rho1 control cases or questions")
    cases = {**_START, **{key: selected[key][0] for key in _TURNS}}
    archived = {
        f"{key}/{qid}": answer
        for key in _TURNS
        for qid, answer in zip(_QUESTIONS, selected[key][1], strict=True)
    }
    return cases, archived


class _Observer(rho.RhoDecision):
    def _scores(self, states, prompts):
        scores = super()._scores(states, prompts)
        self.batches.append(scores.tolist())
        return scores

    def observe(self, text: str, order: tuple[str, ...]) -> dict:
        self.batches = []
        answers = self.predict(text, tuple(_QUESTIONS[qid] for qid in order))
        (logits,) = self.batches
        return {
            qid: [yes, no, answer]
            for qid, (yes, no), answer in zip(order, logits, answers, strict=True)
        }


def _capture(model: _Observer, cases: dict) -> dict:
    # Reverse the rows to isolate position effects. Singles remove the other rows and padding.
    normal = tuple(_QUESTIONS)
    groups = ((normal,), (normal[::-1],), tuple((q,) for q in normal))
    values = {mode: {} for mode in _MODES}
    for key, text in cases.items():
        for mode, batches in zip(_MODES, groups, strict=True):
            for batch in batches:
                for qid, result in model.observe(text, batch).items():
                    values[mode][f"{key}/{qid}"] = result
    return {"calibration": asdict(model.calibration), "values": values}


def _calibrate(policy: rho._Calibration, row: list) -> dict:
    yes, no, answer = row
    if not all(type(x) is float and math.isfinite(x) for x in (yes, no)):
        raise ValueError("Expected two finite Rho1 logits")
    if policy.answer(yes, no) is not answer:
        raise ValueError("Verdict differs from calibrated logits")
    ratio = math.exp(-abs(yes / policy.temperature - no / policy.temperature))
    high, low = 1 / (1 + ratio), ratio / (1 + ratio)
    return {
        "yes_logit": yes,
        "no_logit": no,
        "p_yes": high if yes >= no else low,
        "margin": high - low,
        "answer": answer,
    }


def _changes(left: dict, right: dict) -> dict:
    changed = [key for key, answer in left.items() if answer is not right[key]]
    abstentions = [key for key in changed if left[key] is None or right[key] is None]
    return {
        "compared": len(left),
        "changed_answers": changed,
        "changed_abstentions": abstentions,
        "flipped_yes_no": [key for key in changed if key not in abstentions],
    }


def _report(raw: dict, cases: dict, archived: dict) -> dict:
    policy = rho._Calibration(**raw["calibration"])
    keys = [f"{key}/{qid}" for key in cases for qid in _QUESTIONS]
    values = raw["values"]
    if (
        len(keys) != 36
        or len(archived) != 18
        or values.keys() != set(_MODES)
        or any(rows.keys() != set(keys) for rows in values.values())
    ):
        raise ValueError("Incomplete Rho1 control coverage")
    scores = {mode: {key: _calibrate(policy, values[mode][key]) for key in keys} for mode in _MODES}
    answers = {
        mode: {key: item["answer"] for key, item in rows.items()} for mode, rows in scores.items()
    }
    comparisons = {}
    for first, second in combinations(_MODES, 2):
        delta = {
            field: max(abs(scores[first][k][field] - scores[second][k][field]) for k in keys)
            for field in _METRICS
        }
        if not all(map(math.isfinite, delta.values())):
            raise ValueError("Non-finite Rho1 difference")
        comparisons[f"{first}_vs_{second}"] = {
            "max_abs_difference": delta,
            **_changes(answers[first], answers[second]),
        }
    return {
        "capture_sha256": _RECEIPT,
        "cases_sha256": native.response_id(cases),
        "questions_sha256": native.response_id(_QUESTIONS),
        "calibration": asdict(policy),
        "archived_answers": archived,
        "scores": scores,
        "summary": {
            "between_modes": comparisons,
            "archived_vs_mode": {mode: _changes(archived, answers[mode]) for mode in _MODES},
        },
    }


def run(storage: Path) -> dict:
    cases, archived = _reference()
    folder = protocol.verified_folder(storage, "rho")
    loaded = rho.load(folder, threads=4)
    observed = _Observer(
        loaded.tokenizer, loaded.model, loaded.query, loaded.option, loaded.calibration
    )
    return _report(_capture(observed, cases), cases, archived)


def replay(path: Path) -> dict:
    saved = bank.decode(path.read_text(encoding="utf-8"))
    values = {
        mode: {key: [r["yes_logit"], r["no_logit"], r["answer"]] for key, r in rows.items()}
        for mode, rows in saved["scores"].items()
    }
    rebuilt = _report({"calibration": saved["calibration"], "values": values}, *_reference())
    if native.response_id(rebuilt) != native.response_id(saved):
        raise ValueError("Rho1 report differs from recomputed values")
    return rebuilt["summary"]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--storage", type=Path)
    source.add_argument("--replay", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    os.environ.update(HF_HUB_OFFLINE="1", HF_HUB_DISABLE_TELEMETRY="1")
    native.store_report(replay(args.replay) if args.replay else run(args.storage), args.out)
