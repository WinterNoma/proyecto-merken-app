"""Post hoc diagnostic on raw, exact mixed pairs in the two Qwen controls."""

import argparse
from collections import Counter
from pathlib import Path

from experiments.g6.bank import decode, file_digest
from experiments.g6.native import store_report

from . import capture, pair_scores, score


def _row(case: pair_scores.Case, output: str, facts: dict) -> Counter:
    from experiments.extraccion.contrato import cita_literal, validar_citas, validar_extraccion
    from experiments.g6.project import admitted

    counts = Counter()
    raw = pair_scores._proposals(facts["raw"], can_fail=True)
    if len(case.facts) != 2 or not raw or Counter(key for key, _ in raw) != case.expected:
        return counts
    literal = validar_citas(output, case.text)
    validated = validar_extraccion(output, case.text)
    if literal.error or validated.error or admitted(validated)["hechos"] != facts["admitted"]:
        raise ValueError("host validation did not reproduce the admitted facts")
    if decode(output)["hechos"] != facts["raw"]:
        raise ValueError("raw output did not reproduce the proposed facts")
    counts["raw_exact_turns"] = 1
    for fact in facts["raw"]:
        quote_ok = cita_literal(fact["cita"], case.text)
        role = fact.get("atribucion")
        role_ok = role is None or cita_literal(role, case.text)
        if not quote_ok or not role_ok:
            key = "quote_only" if role_ok else ("attribution_only" if quote_ok else "both")
            counts[key] += 1
    counts.update(
        raw=len(raw),
        literal=len(literal.extraccion.hechos),
        admitted=len(facts["admitted"]),
        conflicts=len(validated.atribuciones_en_conflicto),
        unanchored=validated.valores_descartados,
        outside=validated.fuera_contexto,
    )
    if counts["literal"] != 2 - sum(counts[k] for k in ("quote_only", "attribution_only", "both")):
        raise ValueError("unexplained loss at literal check")
    if counts["literal"] != sum(
        counts[k] for k in ("admitted", "conflicts", "unanchored", "outside")
    ):
        raise ValueError("unexplained loss at validation")
    for stage, items in (
        ("raw", facts["raw"]),
        ("literal", admitted(literal)["hechos"]),
        ("admitted", facts["admitted"]),
    ):
        proposals = pair_scores._proposals(items, can_fail=False)
        credited = pair_scores._citations(case, proposals)["credited_facts"]
        counts[f"{stage}_supported"] = credited
        counts[f"{stage}_both_supported"] = int(credited == 2)
    return counts


def report(folder: Path, raw: Path, reference: Path) -> dict:
    expected = decode(reference.read_text(encoding="utf8"))
    hashes = {k: v["capture_sha256"] for k, v in expected["models"].items()}
    if score.report(folder, raw, hashes) != expected:
        raise ValueError("different contrast results")
    cases, _ = pair_scores._bank(folder)
    samples = capture.inputs(folder / capture.INPUTS)
    results = {}
    for name, digest in hashes.items():
        header, rows = score._read_capture(raw / f"{name}.jsonl", digest, name)
        predictions, _ = score.project(samples, rows, header["spec"]["template"])
        totals = Counter()
        for proposal, row in zip(predictions, rows, strict=True):
            totals.update(_row(cases[proposal["id"]], row["output"], proposal))
        if (
            totals["raw_exact_turns"]
            != expected["models"][name]["mentions"]["raw"]["mixed"]["exact"]
        ):
            raise ValueError("different mixed population")
        results[name] = totals
    return {"contrast_sha256": file_digest(reference), "models": results}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bank", type=Path, required=True)
    parser.add_argument("--raw", type=Path, required=True)
    parser.add_argument("--contrast", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    store_report(report(args.bank, args.raw, args.contrast), args.out)
