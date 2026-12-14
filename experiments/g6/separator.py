"""Isolate the post-hoc Gemma separator probe from the original acquisition."""

import argparse
import re
from pathlib import Path

from .bank import (
    BANK,
    ROOT,
    decode,
    digest,
    encoded,
    file_digest,
    index,
    labels,
    read_lines,
    verify_files,
)
from .native import open_records, store_report
from .separator_pairs import compare

NAME = "gemma3-1b"
CONTRACT = "runner/contract.gbnf"
MANIFEST = "acquisition.sha256.json"
BASE = "b28db2f40b26d47f7af0df4bda9ac2065b93a8eed6793140017eb6accdbf811f"
PROBE = "2bb57b1f4a9442ebb4d4e7f9c8a4b8c5f52da7a5fc294d0f3b9434e400e4c3fe"


def _derived() -> tuple[bytes, bytes]:
    if verify_files(ROOT / MANIFEST, ROOT) != BASE:
        raise ValueError("expected original acquisition")
    grammar = (ROOT / CONTRACT).read_bytes()
    bounded = grammar.replace(b"hechos coma ", rb'hechos [ \t\n\r]? "," ws ')
    bounded = bounded.replace(b'hecho)*)? "]" ws\n', b'hecho)*)? "]"\n')
    manifest = (ROOT / MANIFEST).read_bytes()
    variant = manifest.replace(digest(grammar).encode(), digest(bounded).encode())
    if digest(variant) != PROBE:
        raise ValueError("unexpected separator variant")
    return bounded, variant


def _inventory(base: Path, manifest: str) -> set[Path]:
    path = base / manifest
    verify_files(path, base)
    return {path, *(base / name for name in decode(path.read_text(encoding="utf-8")))}


def prepare(project: Path) -> None:
    if project.resolve().is_relative_to(ROOT.parents[1]):
        raise ValueError("use a new directory outside the checkout")
    grammar, manifest = _derived()
    files = _inventory(ROOT, MANIFEST)
    files.update(_inventory(BANK, "inputs.sha256.json"))
    files.update(_inventory(BANK, "targets.sha256.json"))
    files.update(ROOT / name for name in ("sources.json", "summary_audit.json"))
    files.update(
        ROOT / f"{name}.py"
        for name in ("alerts", "matching", "native", "project", "score", "stats", "vital_scores")
    )
    project.mkdir(exist_ok=False)
    work = project / "experiments/g6"
    replacements = {ROOT / CONTRACT: grammar, ROOT / MANIFEST: manifest}
    for source in sorted(files):
        destination = work / source.relative_to(ROOT)
        destination.parent.mkdir(parents=True, exist_ok=True)
        with destination.open("xb") as handle:
            handle.write(replacements[source] if source in replacements else source.read_bytes())
    if verify_files(work / MANIFEST, work) != PROBE:
        raise ValueError("derived files differ")


def binary_record(executable: Path) -> dict:
    grammar, _ = _derived()
    image = executable.read_bytes()
    if (
        not image.startswith(b"MZ")
        or image.count(grammar) != 1
        or (ROOT / CONTRACT).read_bytes() in image
    ):
        raise ValueError("wrong embedded grammar")
    return {"base": BASE, "setup": PROBE, "grammar": digest(grammar), "binary": digest(image)}


def _original_binary() -> str:
    return decode((ROOT / "windows.sha256.json").read_text(encoding="utf-8"))["g6-runner"]


def _trial_rows(results: Path, name: str, binary: str) -> list[dict]:
    header, *lines = read_lines(results / "raw" / f"{name}.jsonl")
    original = read_lines(ROOT / "results/raw" / f"{name}.jsonl")[0]
    if header != {**original, "setup": PROBE}:
        raise ValueError(f"different probe settings for {name}")
    starts = [row["start"]["binary"] for row in lines if "start" in row]
    if not starts or "start" not in lines[0] or any(value != binary for value in starts):
        raise ValueError(f"unexpected executable for {name}")
    return [row for row in lines if "start" not in row]


def _control(rows: list[dict]) -> dict:
    return {
        key: {name: row.get(name) for name in ("input_sha256", "proposal", "issues", "error")}
        for key, row in index(rows).items()
    }


def _decisions(results: Path) -> dict:
    return index(read_lines(results / "decisions" / f"{NAME}.jsonl"))


def _inputs(results: Path) -> dict:
    return {
        name: {
            folder: file_digest(source / folder / f"{NAME}.jsonl")
            for folder in ("raw", "decisions")
        }
        for name, source in (("reference", ROOT / "results"), ("trial", results))
    }


def replay(results: Path) -> None:
    from .capture import TraceFile, signature
    from .project import projections

    _derived()
    verify_files(BANK / "targets.sha256.json", BANK)
    files = _inputs(results)
    for source, setup in ((ROOT / "results", BASE), (results, PROBE)):
        trace = TraceFile({**signature(NAME), "setup": setup})
        trace.load(source / "raw" / f"{NAME}.jsonl")
        expected = "".join(encoded(row) + "\n" for row in projections(trace))
        if (source / "decisions" / f"{NAME}.jsonl").read_bytes() != expected.encode("utf-8"):
            raise ValueError(f"projected decisions differ from replay: {setup}")
    if files != _inputs(results):
        raise ValueError("records changed during replay")
    store_report(files, results / "replay.json")


def _verify_replay(results: Path) -> None:
    saved = decode((results / "replay.json").read_text(encoding="utf-8"))
    if saved != _inputs(results):
        raise ValueError("records differ from verified replay")


def report(results: Path) -> dict:
    verify_files(BANK / "targets.sha256.json", BANK)
    grammar, _ = _derived()
    identity = decode((results / "binary.json").read_text(encoding="utf-8"))
    binary = identity["binary"]
    if identity != {"base": BASE, "setup": PROBE, "grammar": digest(grammar), "binary": binary}:
        raise ValueError("different probe provenance")
    original = _original_binary()
    if not re.fullmatch("[a-f0-9]{64}", binary) or binary == original:
        raise ValueError("expected the derived executable")
    reference = ROOT / "results"
    starts, rows = open_records(reference / "raw", NAME)
    rules_starts, rules = open_records(reference / "raw", "rules")
    if any(start["binary"] != original for start in starts + rules_starts):
        raise ValueError("unexpected reference executable")
    if _control(_trial_rows(results, "rules", binary)) != _control(rules):
        raise ValueError("different rules control")
    trial = _trial_rows(results, NAME, binary)
    _verify_replay(results)
    return compare(rows, _decisions(reference), trial, _decisions(results), labels())


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("prepare").add_argument("--out", type=Path, required=True)
    bind = sub.add_parser("bind")
    bind.add_argument("--runner", type=Path, required=True)
    bind.add_argument("--out", type=Path, required=True)
    for action in ("replay", "compare"):
        sub.add_parser(action).add_argument("--results", type=Path, required=True)
    args = parser.parse_args()
    if args.command == "prepare":
        prepare(args.out)
    elif args.command == "bind":
        store_report(binary_record(args.runner), args.out / "binary.json")
    elif args.command == "replay":
        replay(args.results)
    else:
        store_report(report(args.results), args.results / "pairs.json")


if __name__ == "__main__":
    main()
