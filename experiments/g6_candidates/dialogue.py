"""Capture or replay the six supplementary GGUFs on the frozen G6 dialogue bank."""

import argparse
import random
import re
from collections.abc import Callable, Iterator
from itertools import groupby
from pathlib import Path
from typing import TYPE_CHECKING

from experiments.g6 import bank

from . import acquire, chats, intent_scores, protocol, trace

if TYPE_CHECKING:
    from experiments.g6.session import Transcript, Turn

SEED = 20261119
ENGINES = (acquire.FROZEN, acquire.EXTENDED)
EPISODES = 104
TURNS = 142
FIELDS = {
    "id",
    "input_sha256",
    "spec_sha256",
    "output",
    "finish",
    "input_tokens",
    "output_tokens",
    "error",
    "elapsed_ms",
    "ttft_ms",
    "last_token_ms",
    "wall_ms",
    "peak_rss_bytes",
    "peak_rss_reason",
}


def specification(name: str, engine: str) -> dict:
    """Identify the inference settings using only files in the checkout."""
    if name not in protocol.CHAT or engine not in ENGINES:
        raise ValueError("incompatible dialogue model and engine")
    config = acquire.settings(name, engine)
    key = "sources.json"
    checksum = intent_scores.RULE_MANIFESTS[key]
    _check_manifest(bank.ROOT / key, checksum)
    return {
        **config,
        "protocol": "g6-dialogue-extension-v1",
        "inputs": protocol.INPUTS,
        "sources_sha256": checksum,
        "sources": {**config["sources"], "dialogue.py": bank.file_digest(Path(__file__))},
    }


def _check_manifest(path: Path, expected: str) -> None:
    if bank.file_digest(path) != expected:
        raise ValueError(f"unexpected frozen manifest: {path.name}")


def _turn_ids(cases: list[dict]) -> list[str]:
    return [f"{case['id']}.{i}" for case in cases for i in range(1, len(case["turns"]) + 1)]


def _episodes() -> list[dict]:
    manifest = bank.BANK / "inputs.sha256.json"
    protocol.verify_manifest(manifest, protocol.INPUTS)
    cases = bank.episodes()
    if len(bank.index(cases)) != EPISODES or len(set(_turn_ids(cases))) != TURNS:
        raise ValueError("unexpected frozen dialogue coverage")
    random.Random(SEED).shuffle(cases)
    return cases


def _verify_host() -> None:
    key = "sources.json"
    manifest = bank.ROOT / key
    checksum = intent_scores.RULE_MANIFESTS[key]
    protocol.verify_manifest(manifest, checksum, base=bank.ROOT.parent)


def _spec_digest(spec: dict) -> str:
    return bank.digest(bank.encoded(spec).encode("utf8"))


def _check_rows(spec: dict, rows: list[dict], cases: list[dict]) -> None:
    name, engine = spec["name"], spec["engine"]
    expected = _spec_digest(spec)
    fields = (
        FIELDS | {"first_sample_ms", "last_sample_ms"} if engine == acquire.EXTENDED else FIELDS
    )
    for row in rows:
        if row.get("spec_sha256") != expected:
            raise ValueError("different response specification")
        if row.keys() != fields or not (
            isinstance(row["input_sha256"], str)
            and re.fullmatch(r"[0-9a-f]{64}", row["input_sha256"])
        ):
            raise ValueError("invalid physical response fields or prompt digest")
    groups = [(key, list(calls)) for key, calls in groupby(rows, key=lambda row: row["id"])]
    if [key for key, _ in groups] != _turn_ids(cases):
        raise ValueError("missing or reordered dialogue turns")
    first_turns = {f"{case['id']}.1" for case in cases}
    if any(
        len(calls) > (1 if key in first_turns else 3)
        or len({r["input_sha256"] for r in calls}) != len(calls)
        for key, calls in groups
    ):
        raise ValueError("duplicate or unexpected physical response")
    trace._generation_times(name, engine, rows)


def read_capture(path: Path, checksum: str, name: str, engine: str) -> tuple[dict, list[dict]]:
    """Verify the complete physical capture before any host or labels are loaded."""
    return _read_capture(path, checksum, name, engine, _episodes())


def _read_capture(
    path: Path, checksum: str, name: str, engine: str, cases: list[dict]
) -> tuple[dict, list[dict]]:
    data = path.read_bytes()
    if bank.digest(data) != checksum:
        raise ValueError("capture hash mismatch")
    if not data.endswith(b"\n"):
        raise ValueError("incomplete dialogue capture")
    records = [bank.decode(line) for line in data[:-1].decode("utf8").split("\n")]
    if len(records) < 3:
        raise ValueError("incomplete dialogue capture")
    header, *rows, trailer = records
    if (
        trailer != {"closed": True, "count": len(rows)}
        or trailer["closed"] is not True
        or type(trailer["count"]) is not int
    ):
        raise ValueError("incomplete dialogue capture")
    if not isinstance(header.get("start"), dict):
        raise ValueError("invalid dialogue capture start")
    trace._header(header, name, engine, expected=specification(name, engine))
    _check_rows(header["spec"], rows, cases)
    return header, rows


def _trials(
    name: str, cases: list[dict], respond: Callable[[str, str], dict]
) -> Iterator[list[dict[str, "Turn"]]]:
    from experiments.g6.session import compare

    def predict(key: str, text: str, history: "Transcript") -> dict:
        return respond(key, chats.prompt(name, text, history=history))

    for case in cases:
        yield compare(case, predict)


def _check_output(path: Path) -> None:
    if path.suffix.lower() != ".jsonl":
        raise ValueError("expected a JSONL output file")


def capture(name: str, engine: str, storage: Path, runner: Path, output: Path) -> None:
    _check_output(output)
    if output.resolve().is_relative_to(bank.ROOT.parents[1]):
        raise ValueError("keep traces outside the checkout")
    if output.resolve().is_relative_to(storage.resolve()):
        raise ValueError("keep traces separate from model storage")
    spec = specification(name, engine)
    cases = _episodes()
    _verify_host()

    from experiments.g6.capture import TraceFile

    with output.open("x", encoding="utf8", newline="\n") as stream:
        recording = TraceFile({**spec, "mode": "extract"}, sink=stream)
        with acquire._generator(spec, storage, runner) as (info, generate):
            header = {"spec": spec, "start": info}
            trace._header(header, name, engine, expected=spec)
            recording.starts.append(info)
            digest = _spec_digest(spec)

            def predict(request: dict) -> dict:
                return {**generate(request), "spec_sha256": digest}

            recording.send = predict
            recording.emit(header)
            for pos, _ in enumerate(_trials(name, cases, recording.response), 1):
                if pos == 1 or pos % 5 == 0 or pos == len(cases):
                    print(
                        name,
                        pos,
                        "/",
                        len(cases),
                        "episodes",
                        len(recording.rows),
                        "calls",
                        flush=True,
                    )
            recording.require_complete()
            _check_rows(spec, list(recording.rows.values()), cases)
        recording.emit({"closed": True, "count": len(recording.rows)})
    print(name, bank.file_digest(output), flush=True)


def _decisions(trials: Iterator[list[dict[str, "Turn"]]]) -> Iterator[dict]:
    from experiments.g6.project import admitted, decision, validity

    for trial in trials:
        for steps in trial:
            fixed = steps["fixed"]
            prediction = fixed.trace.response
            if prediction is None:
                raise ValueError("missing unconditional prediction")
            yield {
                "id": fixed.trace.key,
                **validity(prediction["output"], rules=False),
                "admitted": admitted(fixed.result.validacion_modelo),
                **{name: decision(steps[name]) for name in ("fixed", "own", "backup")},
            }


def replay_records(name: str, header: dict, rows: list[dict]) -> Iterator[dict]:
    cases = _episodes()
    _verify_host()

    from experiments.g6.capture import TraceFile

    recording = TraceFile(header["spec"], starts=[header["start"]])
    for row in rows:
        recording.add(row)
    physical_order = iter(recording.rows)

    def respond(key: str, content: str) -> dict:
        previous = len(recording.used)
        row = recording.response(key, content)
        if len(recording.used) != previous and next(physical_order, None) != (
            key,
            row["input_sha256"],
        ):
            raise ValueError("different physical prompt order on replay")
        return row

    yield from _decisions(_trials(name, cases, respond))
    recording.require_complete()


def replay(name: str, engine: str, raw: Path, checksum: str, output: Path) -> None:
    _check_output(output)
    header, rows = read_capture(raw, checksum, name, engine)
    records = list(replay_records(name, header, rows))

    from experiments.g6.project import write_rows

    write_rows(output, iter(records))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=protocol.CHAT)
    parser.add_argument("--engine", choices=ENGINES, required=True)
    parser.add_argument("--storage", type=Path)
    parser.add_argument("--runner", type=Path)
    parser.add_argument("--raw", type=Path)
    parser.add_argument("--sha256")
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.raw is not None or args.sha256 is not None:
        if not args.raw or not args.sha256 or args.storage is not None or args.runner is not None:
            parser.error("replay requires --raw and --sha256")
        replay(args.name, args.engine, args.raw, args.sha256, args.out)
    else:
        if args.storage is None or args.runner is None:
            parser.error("capture requires --storage and --runner")
        capture(args.name, args.engine, args.storage, args.runner, args.out)


if __name__ == "__main__":
    main()
