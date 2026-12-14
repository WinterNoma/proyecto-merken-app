"""Blind single-turn inference for the external Spanish contrast set."""

import argparse
from pathlib import Path
from time import perf_counter

from experiments.g6.bank import (
    ROOT,
    decode,
    digest,
    encoded,
    file_digest,
    index,
    models,
    verify_files,
)
from experiments.g6.client import Runner
from experiments.g6.prompts import prompt

CANDIDATES = ("qwen3-06b-q4", "qwen3-17b")
INPUTS = "pares.es.inputs.jsonl"
INPUT_SHA256 = "acc8246da2744518cda49b91f9d71f76fe32656308f0e9e2cf1547f4fae59e8c"
SIZE = 80


def inputs(path: Path) -> list[dict[str, str]]:
    if path.name != INPUTS:
        raise ValueError("expected the contrast input file")
    data = path.read_bytes()
    if digest(data) != INPUT_SHA256:
        raise ValueError("contrast input digest mismatch")
    rows = [decode(line) for line in data.decode("utf-8").removesuffix("\n").split("\n")]
    if len(index(rows)) != SIZE or any(set(row) != {"id", "text"} for row in rows):
        raise ValueError("unexpected contrast input schema")
    return rows


def specification(name: str) -> dict:
    if name not in CANDIDATES:
        raise ValueError("model outside the contrast protocol")
    setup = verify_files(ROOT / "acquisition.sha256.json", ROOT)
    executable = decode((ROOT / "windows.sha256.json").read_text(encoding="utf-8"))
    selected = models()[name]
    return {
        "protocol": "contrast-es-1",
        "inputs": INPUT_SHA256,
        "setup": setup,
        "binary": executable["g6-runner"],
        "name": name,
        "model": selected["sha256"],
        "template": selected["template"],
    }


def requests(rows: list[dict], template: str):
    for i, row in enumerate(rows, start=1):
        yield {"id": f"P{i:03}", "prompt": prompt(template, row["text"], ())}


def run(
    executable: Path, source: Path, target: Path, name: str, *, weights_root: Path | None
) -> None:
    if target.resolve().is_relative_to(ROOT.parents[1]):
        raise ValueError("store the local responses outside the checkout")
    samples = inputs(source)
    spec = specification(name)
    if file_digest(executable) != spec["binary"]:
        raise ValueError("expected the original Windows runner")
    model = models()[name]
    if weights_root is not None:
        model = {**model, "root": "exports"}
    start = perf_counter()
    with target.open("x", encoding="utf-8", newline="\n") as output:
        with Runner(executable, "extract", model=model, exports=weights_root) as runner:
            ready = {"process_ready_ms": (perf_counter() - start) * 1000, **runner.ready}
            print(encoded({"spec": spec, "start": ready}), file=output, flush=True)
            for position, payload in enumerate(requests(samples, spec["template"]), start=1):
                response = runner.request(payload)
                response["input_sha256"] = digest(payload["prompt"].encode("utf-8"))
                print(encoded(response), file=output, flush=True)
                if position % 10 == 0:
                    print(name, position, "/", SIZE, flush=True)
        print(encoded({"closed": True, "count": len(samples)}), file=output)
    print(name, file_digest(target), flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inputs", type=Path, required=True)
    parser.add_argument("--runner", type=Path, required=True)
    parser.add_argument("--model", choices=CANDIDATES, required=True)
    parser.add_argument("--weights-root", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    run(args.runner, args.inputs, args.out, args.model, weights_root=args.weights_root)


if __name__ == "__main__":
    main()
