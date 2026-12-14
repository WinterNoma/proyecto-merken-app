"""Untimed Spanish span probe. Inference uses no lexicon or target positions."""

import argparse
from collections import Counter
from pathlib import Path

from experiments.g6 import bank, native, stats

from . import acquire, protocol, scope, span_scores, trace

ROOT = protocol.ROOT / "span_probe"
INPUTS = "c2a95393242b8eaec19ebee1942ccdc83518892fc0b95aa5103fa1c672e9d63f"
TARGETS = "8723c832655799b3799b700d80ff89223c7d5236c220bdf1fc2213f656ed1066"
type Artifact = tuple[Path, str]


def _frozen(name: str, checksum: str) -> dict:
    payload = (ROOT / name).read_bytes()
    if bank.digest(payload) != checksum:
        raise ValueError(f"unexpected probe file: {name}")
    lines = payload.decode("utf8").removesuffix("\n").split("\n")
    return bank.index([bank.decode(line) for line in lines])


def _spec(name: str, upstream: str | None) -> dict:
    config = acquire.settings(name, acquire.CPU)
    sources = {**config["sources"], "span_check.py": bank.file_digest(Path(__file__))}
    return {
        **config,
        "protocol": "g6-novel-spans-v1",
        "sources": sources,
        "inputs": INPUTS,
        "terms": None,
        "upstream_sha256": upstream,
    }


def _heads(text: str, intervals: list) -> list[tuple[int, int] | None]:
    words = sorted(scope._word_spans(text))
    heads = []
    for start, end in intervals:
        first = next((w for w in words if w[0] < end and start < w[1]), None)
        heads.append(first if first and start <= first[0] and first[1] <= end else None)
    return heads


def _requests(spans: dict | None) -> dict:
    samples = _frozen("inputs.jsonl", INPUTS)
    requests = {}
    for key, sample in samples.items():
        request = {"id": key, "text": sample["text"]}
        if spans is not None:
            heads = _heads(sample["text"], spans[key])
            request["spans"] = [head for head in heads if head is not None]
        requests[key] = request
    return requests


def _check(name: str, requests: dict, answers: dict) -> None:
    if not isinstance(answers, dict) or list(answers) != list(requests):
        raise ValueError("missing, extra or reordered probe predictions")
    for key, response in answers.items():
        trace._validate_answers(name, requests[key], response)
        if name == "gliner" and any(a[1] > b[0] for a, b in zip(response, response[1:])):
            raise ValueError("overlapping or unordered intervals")


def infer(storage: Path, previous: Artifact | None = None) -> dict:
    spans = _read(previous) if previous else None
    name = "scope" if previous else "gliner"
    config = _spec(name, previous[1] if previous else None)
    requests = _requests(spans)
    with acquire._classifier(config, storage) as (_, predict):
        answers = {key: predict(req)["answers"] for key, req in requests.items()}
    normalized = bank.decode(bank.encoded(answers))
    _check(name, requests, normalized)
    return {"spec": config, "answers": normalized}


def _read(artifact: Artifact, *, spans: dict | None = None, upstream: str | None = None) -> dict:
    path, sha = artifact
    data = path.read_bytes()
    if bank.digest(data) != sha:
        raise ValueError("probe capture hash mismatch")
    response = bank.decode(data.decode("utf8"))
    name = "scope" if spans is not None else "gliner"
    if response.keys() != {"spec", "answers"} or response["spec"] != _spec(name, upstream):
        raise ValueError("unexpected probe configuration")
    _check(name, _requests(spans), response["answers"])
    return response["answers"]


def _align(spans: dict, predictions: dict) -> dict:
    inputs = _frozen("inputs.jsonl", INPUTS)
    aligned = {}
    for key, positions in spans.items():
        heads = _heads(inputs[key]["text"], positions)
        labels = iter(predictions[key])
        aligned[key] = [next(labels) if head is not None else None for head in heads]
    return aligned


def _summarize(spans: dict, predictions: dict, targets: dict) -> dict:
    if list(spans) != list(predictions) or list(spans) != list(targets):
        raise ValueError("misaligned probe")
    counts, joint = Counter(), Counter()
    confusion = {label: dict.fromkeys((*scope.LABELS, "missing"), 0) for label in scope.LABELS}
    for key, positions in spans.items():
        expected = {(m["start"], m["end"]): m["scope"] for m in targets[key]["mentions"]}
        observed = dict(zip(map(tuple, positions), predictions[key], strict=True))
        counts.update(span_scores._compare(list(observed), expected))
        correct = len(observed.items() & expected.items())
        joint.update(
            cases=1,
            tp=correct,
            fp=len(observed) - correct,
            fn=len(expected) - correct,
            exact=int(observed == expected),
        )
        for interval, label in expected.items():
            confusion[label][observed.get(interval, "missing")] += 1
    return {
        "spans": stats.rates(counts),
        "spans_and_scope": stats.rates(joint),
        "scope_on_exact_spans": {"correct": joint["tp"], "detected": counts["tp"]},
        "unclassifiable": sum(labels.count(None) for labels in predictions.values()),
        "confusion": confusion,
    }


def evaluate(detections: Artifact, predictions: Artifact) -> dict:
    spans = _read(detections)
    classes = _read(predictions, spans=spans, upstream=detections[1])
    aligned = _align(spans, classes)
    targets = _frozen("targets.jsonl", TARGETS)
    return {
        "targets_sha256": TARGETS,
        "detections_sha256": detections[1],
        "predictions_sha256": predictions[1],
        **_summarize(spans, aligned, targets),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--storage", type=Path)
    parser.add_argument("--spans", type=Path)
    parser.add_argument("--spans-sha256")
    parser.add_argument("--predictions", type=Path)
    parser.add_argument("--predictions-sha256")
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if bool(args.spans) != bool(args.spans_sha256) or bool(args.predictions) != bool(
        args.predictions_sha256
    ):
        parser.error("each input artifact requires its original SHA-256")
    previous = (args.spans, args.spans_sha256) if args.spans else None
    if args.storage and not args.predictions:
        result = infer(args.storage, previous)
    elif previous and args.predictions and not args.storage:
        result = evaluate(previous, (args.predictions, args.predictions_sha256))
    else:
        parser.error("use storage for prediction or both captures for scoring")
    native.store_report(result, args.out)


if __name__ == "__main__":
    main()
