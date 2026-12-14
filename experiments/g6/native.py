"""Score the two RF-14 paths from their frozen, portable raw records."""

import argparse
import json
from pathlib import Path

from .bank import BANK, ROOT, digest, file_digest, labels, models, read_lines, turns, verify_files
from .stats import latency
from .vital_scores import score_vitals


def response_id(response: dict) -> str:
    canonical = json.dumps(response, sort_keys=True, allow_nan=False, separators=(",", ":"))
    return digest(canonical.encode("ascii"))


def open_records(path: Path, name: str) -> tuple[list[dict], list[dict]]:
    first, *lines = read_lines(path / f"{name}.jsonl")
    catalog = models()
    model = {"rules": None, "vitals": "granite-350m"}.get(name, name)
    expected = {
        "schema": 1,
        "name": name,
        "model": catalog[model]["sha256"] if model else None,
        "mode": name if name in ("rules", "vitals") else "extract",
        "inputs": verify_files(BANK / "inputs.sha256.json", BANK),
        "sources": file_digest(ROOT / "sources.json"),
        "setup": verify_files(ROOT / "acquisition.sha256.json", ROOT),
        "seed": 20261119,
    }
    if first != expected or not lines or "start" not in lines[0]:
        raise ValueError(f"inconsistent trace: {name}")
    starts = [row["start"] for row in lines if "start" in row]
    if len({s["binary"] for s in starts}) != 1:
        raise ValueError(f"runner changed during capture: {name}")
    return starts, [row for row in lines if "start" not in row]


def measure(source: Path) -> dict:
    verify_files(BANK / "targets.sha256.json", BANK)
    texts, gold = turns("V"), labels("V")
    result = {}
    for name in ("rules", "vitals"):
        starts, rows = open_records(source, name)
        responses = {row["id"]: row for row in rows}
        if len(responses) != len(rows) or responses.keys() != texts.keys():
            raise ValueError("wrong records")
        for key, text in texts.items():
            if digest(text.encode("utf-8")) != responses[key]["input_sha256"]:
                raise ValueError(f"different message: {key}")
        result[name] = {
            "starts": starts,
            "time": latency(rows),
            **score_vitals(texts, gold, responses, mode=name),
        }
    if len({r["starts"][0]["binary"] for r in result.values()}) != 1:
        raise ValueError("native arms must use the same runner")
    return result


def store_report(report: dict, path: Path):
    text = json.dumps(report, ensure_ascii=False, allow_nan=False, indent=2) + "\n"
    if path.is_file():
        if path.read_text(encoding="utf-8") != text:
            raise ValueError(f"result changed: {path.name}")
    else:
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("x", encoding="utf-8", newline="\n") as f:
            f.write(text)
    print(path.name, file_digest(path), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--raw", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    options = parser.parse_args()
    store_report(measure(options.raw), options.out / "native.json")
