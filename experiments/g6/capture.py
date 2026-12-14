"""Acquire deterministic predictions with the isolated CLI, without reading any target values."""

import argparse
import random
from collections.abc import Callable, Iterator
from contextlib import contextmanager
from dataclasses import dataclass, field
from pathlib import Path
from time import perf_counter
from typing import TextIO

from .bank import (
    BANK,
    ROOT,
    digest,
    encoded,
    episodes,
    file_digest,
    models,
    read_lines,
    verify_files,
)
from .client import Runner
from .prompts import prompt
from .session import Transcript, compare

NATIVE = {"rules": None, "vitals": "granite-350m"}
SEED = 20261119


def signature(name: str) -> dict:
    model = NATIVE.get(name, name)
    catalog = models()
    if model is not None and model not in catalog:
        raise ValueError("unknown model")
    return {
        "schema": 1,
        "name": name,
        "model": catalog[model]["sha256"] if model else None,
        "mode": name if name in NATIVE else "extract",
        "inputs": verify_files(BANK / "inputs.sha256.json", BANK),
        "sources": verify_files(ROOT / "sources.json", ROOT.parent),
        "setup": verify_files(ROOT / "acquisition.sha256.json", ROOT),
        "seed": SEED,
    }


@dataclass
class TraceFile:
    spec: dict
    rows: dict[tuple[str, str], dict] = field(default_factory=dict)
    starts: list[dict] = field(default_factory=list)
    used: set[tuple[str, str]] = field(default_factory=set)
    send: Callable[[dict], dict] | None = None
    sink: TextIO | None = None

    def add(self, row: dict) -> None:
        key = row["id"], row["input_sha256"]
        if key in self.rows:
            raise ValueError(f"duplicate capture {key}")
        self.rows[key] = row

    def load(self, file: Path) -> None:
        lines = read_lines(file)
        if not lines or lines[0] != self.spec:
            raise ValueError(f"capture does not match settings: {file.name}")
        for row in lines[1:]:
            if "start" in row:
                self.starts.append(row["start"])
            else:
                self.add(row)

    def emit(self, row: dict) -> None:
        if self.sink is None:
            raise RuntimeError("capture is read-only")
        print(encoded(row), file=self.sink, flush=True)

    def response(self, key: str, content: str) -> dict:
        checksum = digest(content.encode("utf-8"))
        request = key, checksum
        if request not in self.rows:
            if self.send is None:
                raise ValueError(f"missing capture {request}")
            kind = "prompt" if self.spec["mode"] == "extract" else "text"
            row = self.send({"id": key, kind: content})
            if row.get("id") != key:
                raise ValueError("unexpected response id")
            row["input_sha256"] = checksum
            self.add(row)
            self.emit(row)
        self.used.add(request)
        return self.rows[request]

    def require_complete(self) -> None:
        if not self.starts or not self.used or self.used != self.rows.keys():
            raise ValueError("incomplete or inconsistent trace")


def collect_dialogue(trace: TraceFile, *, progress: bool = False) -> Iterator[list[dict]]:
    template = models()[trace.spec["name"]]["template"]

    def predict(key: str, text: str, history: Transcript) -> dict:
        return trace.response(key, prompt(template, text, history))

    cases = episodes()
    random.Random(SEED).shuffle(cases)
    for i, case in enumerate(cases, 1):
        yield compare(case, predict)
        if progress and (i == 1 or i % 5 == 0 or i == len(cases)):
            print(
                trace.spec["name"],
                i,
                "/",
                len(cases),
                "episodes",
                len(trace.used),
                "calls",
                flush=True,
            )


def collect_vitals(trace: TraceFile) -> dict[str, dict]:
    return {
        f"{case['id']}.1": trace.response(f"{case['id']}.1", case["turns"][0]["text"])
        for case in episodes("V")
    }


@contextmanager
def capture(
    name: str, executable: Path, exports: Path | None, output: Path, *, resume: bool
) -> Iterator[TraceFile]:
    trace = TraceFile(signature(name))
    path = output / f"{name}.jsonl"
    if path.exists() and resume:
        trace.load(path)
    model = models().get(NATIVE.get(name, name))
    binary = file_digest(executable)
    if any(start["binary"] != binary for start in trace.starts):
        raise ValueError("different runner on restart")
    started = perf_counter()
    with Runner(executable, trace.spec["mode"], model=model, exports=exports) as runner:
        start = {
            "binary": binary,
            "process_ready_ms": (perf_counter() - started) * 1000,
            **runner.ready,
        }
        with path.open("a" if trace.starts else "x", encoding="utf-8", newline="\n") as handle:
            trace.sink = handle
            if not trace.starts:
                trace.emit(trace.spec)
            trace.starts.append(start)
            trace.emit({"start": start})
            trace.send = runner.request
            yield trace
            trace.require_complete()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--runner", type=Path, required=True)
    parser.add_argument("--exports", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--resume", action="store_true")
    parser.add_argument("names", nargs="+", choices=[*NATIVE, *models()])
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    for name in args.names:
        start = perf_counter()
        with capture(name, args.runner, args.exports, args.out, resume=args.resume) as trace:
            if name in NATIVE:
                collect_vitals(trace)
            else:
                for _ in collect_dialogue(trace, progress=True):
                    pass
        print(name, len(trace.rows), "rows in", round(perf_counter() - start, 2), "s", flush=True)


if __name__ == "__main__":
    main()
