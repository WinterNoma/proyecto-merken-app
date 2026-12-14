"""Check acquisition provenance, cardinality and timestamps before opening annotations."""

from pathlib import Path

from experiments.g6 import bank, stats
from experiments.g6.mobile import _valid_time
from experiments.g6_hf import score

from . import acquire, protocol


def _header(header: dict, name: str, engine: str, *, expected: dict | None = None) -> dict:
    if expected is None:
        expected = acquire.settings(name, engine)
    if header.keys() != {"spec", "start"} or bank.encoded(header["spec"]) != bank.encoded(expected):
        raise ValueError("candidate setup differs")
    info = header["start"]
    fields = {"load_ms", "verify_ms"}
    extra = {"ready"}
    if engine == acquire.NATIVE:
        extra.add("psutil")
        if type(info.get("psutil")) is not str:
            raise ValueError("missing instrumentation version")
    if engine == acquire.CPU:
        extra |= {"python", "packages"}
        packages = info["packages"]
        if packages.keys() != {"numpy", "tokenizers", *acquire.PACKAGES[name]} or not all(
            type(version) is str and 0 < len(version) <= 64
            for version in (info["python"], *packages.values())
        ):
            raise ValueError("invalid package versions")
    if engine in (acquire.EXTENDED, acquire.FROZEN):
        fields.add("process_ready_ms")
        if engine == acquire.EXTENDED:
            extra.add("grammar_sha256")
            if info.get("grammar_sha256") != expected["grammar"]:
                raise ValueError("unexpected grammar")
    if info.keys() != fields | extra or info["ready"] is not True:
        raise ValueError("unexpected engine header")
    if not all(_valid_time(info[key]) for key in fields):
        raise ValueError("invalid load times")
    if "process_ready_ms" in fields:
        score._check_ready_times(info)
    return info


def _sample_rate(row: dict) -> float | None:
    first, last = row["first_sample_ms"], row["last_sample_ms"]
    count = row["output_tokens"]
    if count == 0 and first is None and last is None:
        return None
    if (
        count < 1
        or not _valid_time(first)
        or not _valid_time(last)
        or not 0 <= first <= last <= row["elapsed_ms"]
        or (count == 1 and first != last)
        or (row["ttft_ms"] is not None and first > row["ttft_ms"])
    ):
        raise ValueError("inconsistent token sample times")
    return (count - 1) * 1000 / (last - first) if last > first else None


def _generation_times(name: str, engine: str, rows: list[dict]) -> dict:
    for row in rows:
        score._check_generation(row)
        if name == "oskaron" and row["input_tokens"] > 1664:
            raise ValueError("Oskaron input beyond the trained context")
    timing = score._timings(rows)
    timing["visible_interval_tokens_s_proxy"] = timing.pop("decode_tokens_s")
    if engine == acquire.EXTENDED:
        timing["sampled_tokens_s"] = stats.timing(_sample_rate(row) for row in rows)
        timing["first_sample_ms"] = stats.timing(row["first_sample_ms"] for row in rows)
    return timing


def _validate_answers(name: str, request: dict, answers: list) -> None:
    if not isinstance(answers, list):
        raise ValueError("expected a list of predictions")
    if name in protocol.DECISIONS:
        if len(answers) != len(protocol.QUESTIONS) or any(
            x is not None and type(x) is not bool for x in answers
        ):
            raise ValueError("invalid intent verdicts")
        if name not in ("tde", "rho") and None in answers:
            raise ValueError("unexpected abstention")
    elif name == "scope":
        from .scope import LABELS

        if len(answers) != len(request["spans"]) or any(label not in LABELS for label in answers):
            raise ValueError("invalid scope labels")
    else:
        for span in answers:
            if (
                not isinstance(span, list)
                or len(span) != 2
                or not all(type(i) is int for i in span)
                or not 0 <= span[0] < span[1] <= len(request["text"])
            ):
                raise ValueError("invalid span offsets")


def _classification_times(engine: str, rows: list[dict]) -> dict:
    for row in rows:
        cpu = row["cpu_ms"]
        peak = row["peak_rss_bytes"]
        if (
            not _valid_time(row["wall_ms"])
            or row["wall_ms"] <= 0
            or not (_valid_time(cpu) if engine == acquire.CPU else cpu is None)
            or type(peak) is not int
            or peak <= 0
        ):
            raise ValueError("invalid classifier times or memory")
    return {
        "attempts": len(rows),
        "wall_ms": stats.timing(row["wall_ms"] for row in rows),
        "first_wall_ms": rows[0]["wall_ms"],
        "process_cpu_ms": stats.timing(row["cpu_ms"] for row in rows),
        "peak_rss_bytes": max(row["peak_rss_bytes"] for row in rows),
    }


def checked(
    name: str, engine: str, folder: Path | None, path: Path, checksum: str
) -> tuple[dict, list[dict], list[dict], list[dict]]:
    payload = path.read_bytes()
    if bank.digest(payload) != checksum:
        raise ValueError("trace hash mismatch")
    header, *rows, trailer = [
        bank.decode(line) for line in payload.decode("utf8").removesuffix("\n").split("\n")
    ]
    _header(header, name, engine)
    samples = protocol.samples(name, folder)
    requests = protocol.payloads(name, samples, folder)
    if (
        trailer != {"closed": True, "count": len(requests)}
        or trailer["closed"] is not True
        or type(trailer["count"]) is not int
        or len(rows) != len(requests)
    ):
        raise ValueError("incomplete or failed capture")
    for row, request in zip(rows, requests, strict=True):
        if row["id"] != request["id"] or row["input_sha256"] != protocol.fingerprint(request):
            raise ValueError("different input, prompt order or question order")
        if name in protocol.CLASSIFIERS:
            _validate_answers(name, request, row["answers"])
    timings = (
        _generation_times(name, engine, rows)
        if name in protocol.GENERATIVE
        else _classification_times(engine, rows)
    )
    return {**header, "capture_sha256": checksum, "time": timings}, samples, requests, rows
