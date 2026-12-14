"""Frozen synthetic episodes. Prediction code only consumes the input half."""

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BANK = ROOT / "bank"
DIALOGUE = "NSIACE"
SETS = DIALOGUE + "V"
SIZES = {"N": 22, "S": 22, "I": 28, "A": 26, "C": 24, "E": 20, "V": 32}


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def file_digest(path: Path) -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def encoded(data: object) -> str:
    return json.dumps(data, ensure_ascii=False, allow_nan=False, separators=(",", ":"))


def _unique(pairs: list[tuple]) -> dict:
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError("duplicate JSON key")
    return obj


def decode(line: str) -> dict:
    item = json.loads(line, object_pairs_hook=_unique)
    if not isinstance(item, dict):
        raise ValueError("expected an object")
    return item


def read_lines(path: Path) -> list[dict]:
    with path.open(encoding="utf-8") as stream:
        return [decode(line) for line in stream]


def index(rows: list[dict]) -> dict[str, dict]:
    keyed = {row["id"]: row for row in rows}
    if len(keyed) != len(rows):
        raise ValueError("duplicate id")
    return keyed


def episodes(batches: str = DIALOGUE) -> list[dict]:
    return [entry for batch in batches for entry in read_lines(BANK / "inputs" / f"{batch}.jsonl")]


def turns(batches: str = DIALOGUE) -> dict[str, str]:
    return {
        f"{case['id']}.{i}": turn["text"]
        for case in episodes(batches)
        for i, turn in enumerate(case["turns"], 1)
    }


def labels(batches: str = DIALOGUE) -> dict[str, dict]:
    refs = index([x for batch in batches for x in read_lines(BANK / "gold" / f"{batch}.jsonl")])
    if list(refs) != list(turns(batches)):
        raise ValueError("unaligned labels")
    return refs


def models() -> dict[str, dict]:
    return index(json.loads((ROOT / "models.json").read_text(encoding="utf-8")))


def verify_files(manifest: Path, base: Path) -> str:
    expected = decode(manifest.read_text(encoding="utf-8"))
    if not expected:
        raise ValueError(f"empty manifest: {manifest}")
    for name, checksum in expected.items():
        path = (base / name).resolve()
        if not path.is_relative_to(base.resolve()) or file_digest(path) != checksum:
            raise ValueError(f"file mismatch: {name}")
    return file_digest(manifest)
