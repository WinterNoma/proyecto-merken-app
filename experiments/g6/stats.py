"""Deterministic count, timing and paired group summaries."""

import math
import random
from collections import Counter, defaultdict
from collections.abc import Iterable
from statistics import median

from .matching import match_turn


def quantile(ordered: list[float], p: float) -> float:
    return ordered[math.ceil(len(ordered) * p) - 1]


def timing(samples: Iterable[float | None]) -> dict:
    values = sorted(x for x in samples if x is not None)
    if not values:
        return {"n": 0, "median": None, "p95": None}
    if not all(math.isfinite(x) and x >= 0 for x in values):
        raise ValueError("invalid timing")
    return {
        "n": len(values),
        "median": round(median(values), 4),
        "p95": round(quantile(values, 0.95), 4),
    }


def _decode_rate(row: dict) -> float | None:
    start, end = row.get("ttft_ms"), row.get("last_token_ms")
    if start is None or end is None or start >= end or row["output_tokens"] <= 1:
        return None
    return (row["output_tokens"] - 1) * 1000 / (end - start)


def latency(rows: list[dict]) -> dict:
    if not rows:
        raise ValueError("no captured turns")
    result = {
        key: timing(row.get(key) for row in rows)
        for key in (
            "input_tokens",
            "output_tokens",
            "ttft_ms",
            "wall_ms",
            "elapsed_ms",
            "elapsed_us",
        )
    }
    peak = max((row.get("peak_rss_bytes") or 0 for row in rows))
    result.update(
        decode_tokens_s=timing(map(_decode_rate, rows)),
        first_wall_ms=round(rows[0]["wall_ms"], 4),
        finish=dict(Counter(row.get("finish", "rules") for row in rows)),
        errors=dict(Counter(row["error"] for row in rows if row.get("error"))),
        peak_rss_bytes=peak or None,
        attempts=len(rows),
    )
    return result


def rates(counts: Counter) -> dict:
    tp, fp, fn = counts["tp"], counts["fp"], counts["fn"]
    return {
        **counts,
        "precision": round(tp / (tp + fp), 6) if tp + fp else None,
        "recall": round(tp / (tp + fn), 6) if tp + fn else None,
        "f1": round(2 * tp / (2 * tp + fp + fn), 6) if 2 * tp + fp + fn else None,
    }


def summarize(cases: dict[str, dict]) -> dict:
    if not cases:
        raise ValueError("empty population")
    result = {
        "turns": len(cases),
        "invalid": sum(not item["valid"] for item in cases.values()),
        "empty_valid": sum(item["empty_valid"] for item in cases.values()),
    }
    for name in ("facts", "intents"):
        totals = Counter()
        for row in cases.values():
            totals.update(row[name])
        result[name] = rates(totals)
    for name in ("fields", "polarities", "kinds"):
        groups = defaultdict(Counter)
        for row in cases.values():
            for key, counts in row[name].items():
                groups[key].update(counts)
        result[name] = {key: rates(counts) for key, counts in sorted(groups.items())}
    for name in (
        "subject_errors",
        "polarity_errors",
        "unsupported",
        "supported",
        "value_errors",
        "ambiguous_evidence",
        "literal",
        "cited",
    ):
        result[name] = sum(row[name] for row in cases.values())
    for name in ("fact_citations", "intent_citations"):
        result[name] = {
            key: sum(row[name][key] for row in cases.values()) for key in ("literal", "cited")
        }
    return result


def extraction(texts: dict, reference: dict, predicted: dict) -> dict:
    if not texts.keys() == reference.keys() == predicted.keys():
        raise ValueError("unpaired turns")
    return {
        key: {
            "valid": predicted[key] is not None,
            "empty_valid": predicted[key] is not None
            and not (predicted[key]["hechos"] or predicted[key]["intencion"]),
            **match_turn(
                text, reference[key], predicted[key] or {}, valid=predicted[key] is not None
            ),
        }
        for key, text in texts.items()
    }


def paired(cases: list[dict], candidate: dict, reference: dict, *, batch: str, metric: str) -> dict:
    """Resample whole contrast groups. Keep the observed per-turn weighting inside each draw."""
    groups = defaultdict(list)
    for episode in cases:
        if episode["id"][0] != batch:
            continue
        for number in range(1, len(episode["turns"]) + 1):
            key = f"{episode['id']}.{number}"
            a, b = candidate[key][metric]["exact"], reference[key][metric]["exact"]
            groups[episode["group"]].append(int(a) - int(b))
    units = [(sum(values), len(values)) for values in groups.values()]
    if not units:
        raise ValueError(f"empty stratum: {batch}")
    seed = 20261119
    generator = random.Random(seed)
    draws = []
    for _ in range(10000):
        selected = generator.choices(units, k=len(units))
        draws.append(sum(d for d, _ in selected) / sum(n for _, n in selected))
    draws.sort()
    differences = Counter(x for cluster in groups.values() for x in cluster)
    return {
        "seed": seed,
        "draws": len(draws),
        "groups": len(units),
        "turns": differences.total(),
        "wins": differences[1],
        "losses": differences[-1],
        "delta": round((differences[1] - differences[-1]) / differences.total(), 6),
        "lo": round(quantile(draws, 0.025), 6),
        "hi": round(quantile(draws, 0.975), 6),
    }
