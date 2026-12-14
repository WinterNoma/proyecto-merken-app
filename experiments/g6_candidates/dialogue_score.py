"""Verify each projection against a fresh host replay before applying frozen G6 scoring."""

import argparse
from pathlib import Path

from experiments.g6 import bank, native, score

from . import acquire, dialogue, protocol, trace
from .intent_scores import MANIFESTS

CONTROLS = bank.ROOT / "results/decisions/controls.jsonl"
AUDIT = bank.ROOT / "summary_audit.json"
CONTROL_SHA256 = "3181a373f5fa513924ddd10f065264604ba21db7f40a728e8a3517683a4494bf"
AUDIT_SHA256 = "aa0ecc0965bebaa6eedb7c52ebe22c30702013b466a24106a06d83a089ddc73c"


def _verify_reference() -> None:
    for name, checksum in MANIFESTS.items():
        manifest = bank.BANK / (name + ".sha256.json")
        if bank.verify_files(manifest, bank.BANK) != checksum:
            raise ValueError(f"changed G6 {name}")
    if bank.file_digest(CONTROLS) != CONTROL_SHA256 or bank.file_digest(AUDIT) != AUDIT_SHA256:
        raise ValueError("controls or summary audit differ from the frozen series")


def _metrics(name, engine, rows, entries):
    _verify_reference()
    controls = bank.index(bank.read_lines(CONTROLS))
    texts = bank.turns()
    audit = bank.decode(AUDIT.read_text(encoding="utf8"))
    reference = score.with_summary_audit(bank.labels(), audit, texts)
    arms = score.align(rows, entries, reference)
    baseline = score.stages(texts, reference, controls)
    estimates = score.stages(texts, reference, entries)
    paired = {
        label: score._comparison(bank.episodes(), actual, control)
        for label, actual, control in zip(("raw", "admitted"), estimates, baseline, strict=True)
    }
    return {
        "time": trace._generation_times(name, engine, rows),
        "by_trajectory": {
            arm: trace._generation_times(name, engine, calls) if calls else {"attempts": 0}
            for arm, calls in arms.items()
        },
        **score.report(entries, reference, estimates, controls),
        "paired": paired,
    }


def evaluate(
    name: str, engine: str, raw: Path, raw_sha256: str, projected: Path, projected_sha256: str
) -> dict:
    header, rows = dialogue.read_capture(raw, raw_sha256, name, engine)
    provided = projected.read_bytes()
    if bank.digest(provided) != projected_sha256:
        raise ValueError("projection hash mismatch")
    records = list(dialogue.replay_records(name, header, rows))
    reproduced = b"".join(bank.encoded(row).encode("utf8") + b"\n" for row in records)
    if provided != reproduced:
        raise ValueError("projection differs from host replay")
    entries = bank.index(records)
    return {
        **header,
        "capture_sha256": raw_sha256,
        "projection_sha256": projected_sha256,
        "controls_sha256": CONTROL_SHA256,
        "summary_audit_sha256": AUDIT_SHA256,
        "targets_sha256": MANIFESTS["targets"],
        **_metrics(name, engine, rows, entries),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=protocol.CHAT)
    parser.add_argument("--engine", choices=(acquire.FROZEN, acquire.EXTENDED), required=True)
    parser.add_argument("--raw", type=Path, required=True)
    parser.add_argument("--raw-sha256", required=True)
    parser.add_argument("--projected", type=Path, required=True)
    parser.add_argument("--projected-sha256", required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    result = evaluate(
        args.name,
        args.engine,
        args.raw,
        args.raw_sha256,
        args.projected,
        args.projected_sha256,
    )
    native.store_report(result, args.out)


if __name__ == "__main__":
    main()
