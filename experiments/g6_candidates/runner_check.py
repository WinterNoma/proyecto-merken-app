"""Small, explicit cross-engine check on one common weight and invented message."""

import argparse
import os
import subprocess
from pathlib import Path

from experiments.g6 import bank
from experiments.g6.client import _command

from . import acquire, protocol


def _run(exe: Path, weight: dict, root: Path, incoming: bytes, *, extended: bool) -> tuple:
    engine = acquire.EXTENDED if extended else acquire.FROZEN
    if bank.file_digest(exe) != acquire.binary(engine):
        raise ValueError("unexpected executable")
    args = _command(exe, "extract", weight, root)
    env = {**os.environ, "PULSYS_G6_GRAMMAR": str(bank.ROOT / "runner/contract.gbnf")}
    if extended:
        for field, bad, code in (
            (-2, "1", "model_size_mismatch"),
            (-1, "0" * 64, "model_hash_mismatch"),
        ):
            invalid = args.copy()
            invalid[field] = bad
            test = subprocess.run(invalid, capture_output=True, timeout=100, env=env)
            if not test.returncode or test.stdout or code.encode() not in test.stderr:
                raise ValueError("failed to reject wrong model metadata")
    result = subprocess.run(
        args, input=incoming, capture_output=True, timeout=300, check=True, env=env
    )
    header, *rows = [bank.decode(part.decode()) for part in result.stdout.split(b"\n") if part]
    if header.get("ready") is not True:
        raise ValueError("no ready message")
    if extended and header["grammar_sha256"] != bank.file_digest(
        bank.ROOT / "runner/contract.gbnf"
    ):
        raise ValueError("wrong grammar")
    errors = ["invalid_json", "invalid_request", "invalid_request", "line_too_large"]
    if [item["error"] for item in rows[:-1]] != errors:
        raise ValueError("request rejection or recovery differs")
    row = rows[-1]
    if (
        row["id"] != "P001"
        or row.get("error")
        or row["finish"] != "eog"
        or row["input_tokens"] <= 512
        or row["output_tokens"] < 2
        or bank.decode(row["output"]).keys() != {"hechos", "intencion"}
    ):
        raise ValueError("failed to recover on full prompt")
    if extended and not (
        0 < row["first_sample_ms"] <= row["ttft_ms"] <= row["last_token_ms"] <= row["elapsed_ms"]
        and row["first_sample_ms"] <= row["last_sample_ms"] <= row["elapsed_ms"]
    ):
        raise ValueError("invalid sample timing")
    return (
        row["input_tokens"],
        row["output_tokens"],
        bank.digest(row["output"].encode()),
        bank.decode(row["output"]),
    )


def check(root: Path, frozen: Path, extended: Path) -> None:
    name = "lfm25"
    model = protocol.model_record(name)
    [request] = protocol.payloads(
        name, [{"id": "demo", "text": "Quiero consultar mi pulso."}], None
    )
    incoming = b"\n".join(
        [
            b"{",
            b'{"id":"missing"}',
            b'{"id":"duplicate","prompt":"a","prompt":"b"}',
            b"z" * (128 * 1024 + 1),
            bank.encoded(request).encode(),
            b"",
        ]
    )
    original = _run(frozen, model, root, incoming, extended=False)
    other = _run(extended, model, root, incoming, extended=True)
    print("reference", *original)
    print("supplement", *other)
    print("identical", original == other, "parsed_equal", original[-1] == other[-1])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--storage", type=Path, required=True)
    parser.add_argument("--frozen", type=Path, required=True)
    parser.add_argument("--extended", type=Path, required=True)
    args = parser.parse_args()
    check(args.storage, args.frozen, args.extended)
