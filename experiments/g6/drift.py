"""Replay PC and AVD responses through the same historical host, without gold labels."""

import argparse
from dataclasses import asdict
from pathlib import Path

from .bank import file_digest, index, read_lines, turns
from .capture import signature
from .mobile import BUILDS, NAME, compare, messages
from .native import open_records, store_report
from .project import admitted, decision
from .session import Episode

DETAILS = (
    "action_detail",
    "text",
    "shared",
    "note",
    "raised",
    "published_before",
    "published_after",
)
FIELDS = (
    *DETAILS,
    "admitted",
    "action",
    "alerts",
    "before",
    "after",
    "summary",
    "confirmed",
    "error",
)


def replay_response(text: str, response: dict) -> dict:
    key = response["id"]
    turn = Episode().step(key, text, predict=lambda *_: response)
    if turn.trace.response is not response:
        raise ValueError(f"missing inference for {key}")
    result = turn.result
    return {
        **decision(turn),
        "admitted": admitted(result.validacion_modelo),
        "action_detail": asdict(result.accion),
        "text": result.texto,
        "shared": result.contexto_compartido,
        "note": result.nota_contexto,
        "raised": [asdict(signal) for signal in result.alarmas_elevadas],
        "published_before": [asdict(notice) for notice in turn.trace.before],
        "published_after": [asdict(notice) for notice in turn.trace.after],
    }


def differences(windows: dict, guest: dict) -> dict:
    if windows.keys() != guest.keys():
        raise ValueError("unpaired host decisions")
    changed = {}
    lost, added = [], []
    for key, original in windows.items():
        candidate = guest[key]
        if original["input_sha256"] != candidate["input_sha256"]:
            raise ValueError(f"changed prompt: {key}")
        fields = [k for k in FIELDS if original.get(k) != candidate.get(k)]
        if fields:
            changed[key] = fields
        if "action" in fields:
            if original["action"] == "ayuda":
                lost.append(key)
            if candidate["action"] == "ayuda":
                added.append(key)
    return {
        "changed_ids_by_field": {
            field: [key for key, changes in changed.items() if field in changes] for field in FIELDS
        },
        "help_only_on_windows": lost,
        "help_only_on_guest": added,
    }


def windows_reference(results: Path, texts: dict[str, str]) -> dict:
    _, records = open_records(results / "raw", NAME)
    selected = index([r for r in records if r["id"] in texts])
    projected = index(read_lines(results / "decisions" / f"{NAME}.jsonl"))
    baseline = {}
    for key, text in texts.items():
        host = replay_response(text, selected[key])
        recorded = {field: value for field, value in host.items() if field not in DETAILS}
        if recorded != {**projected[key]["own"], "admitted": projected[key]["admitted"]}:
            raise ValueError(f"desktop host replay changed: {key}")
        baseline[key] = host
    return baseline


def evaluate(results: Path) -> dict:
    provenance = signature(NAME)
    original = turns()
    texts = {key: original[key] for key in messages()}
    windows = windows_reference(results, texts)
    variants = {}
    for path in sorted((results / "android").glob("*.jsonl")):
        checksum = file_digest(path)
        paired = compare(results / "raw", path)
        name = paired["android"]["settings"]["name"]
        if name in variants:
            raise ValueError(f"duplicate Android build: {name}")
        rows = index(read_lines(path)[1:-1])
        if checksum != file_digest(path):
            raise ValueError(f"changed during replay: {name}")
        guest = {key: replay_response(text, rows[key]) for key, text in texts.items()}
        variants[name] = {
            "trace_sha256": checksum,
            "native_differences": paired["different"],
            **differences(windows, guest),
            "decisions": guest,
        }
    if variants.keys() != BUILDS.keys():
        raise ValueError("missing Android builds")
    return {"source": provenance, "windows": windows, "variants": variants}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--results", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    store_report(evaluate(args.results), args.out)
