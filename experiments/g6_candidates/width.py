"""Compare in-flight widths on one fixed mixture of warm, resident Vulkan models."""

import argparse
import os
import time
from collections import Counter, deque
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait
from contextlib import ExitStack, contextmanager
from datetime import UTC, datetime
from pathlib import Path

from experiments.g6 import bank, prompts
from experiments.g6.client import RunnerError

from . import protocol, vulkan
from .vulkan_runner import VulkanRunner

MODELS = ("granite-350m", "lfm2-350m", "lfm2-700m", "qwen3-06b", "transfer-v0", "llama32-1b")
ORIGINAL_PROTOCOL = "g6-vulkan-matched-width-1"
ALL_WIDTHS_PROTOCOL = "g6-vulkan-matched-width-2"
WIDTHS = (1, 2, 4, 6)
MAX_RATE_DROP = 0.10
GRAMMAR = bank.ROOT / "runner/contract.gbnf"
GRAMMAR_ENV = "PULSYS_G6_GRAMMAR"
MEASURED = (
    "Al agacharme volvió el dolor de cabeza.",
    "Mi compañera tiene náuseas, a mí se me quitaron.",
    "¿Me puedes enseñar la lectura de pulso de ahora?",
    "La luz del monitor ya no me molesta.",
    "Anoche sentí presión del lado izquierdo de la cabeza.",
    "Deja anotado que descansé y luego seguimos.",
)
WARMUP = (
    "La luz del marco es verde.",
    "Ya guardé el reloj en su caja.",
    "La puerta del almacén está cerrada.",
    "El cuaderno quedó en el cajón.",
    "Revisé el panel del pasillo.",
    "Dejé una botella vacía en la mesa.",
)


def widths_for(protocol: str) -> tuple[int, ...]:
    if protocol == ORIGINAL_PROTOCOL:
        return WIDTHS
    if protocol == ALL_WIDTHS_PROTOCOL:
        return (1, 2, 3, 4, 5, 6)
    raise ValueError("unknown matched-width protocol")


def utc_now() -> str:
    return datetime.now(UTC).isoformat()


def text_hash(text: str) -> str:
    return bank.digest(text.encode("utf-8"))


@contextmanager
def grammar_environment(path: Path):
    previous = os.environ.get(GRAMMAR_ENV)
    os.environ[GRAMMAR_ENV] = str(path)
    try:
        yield
    finally:
        if previous is None:
            del os.environ[GRAMMAR_ENV]
        else:
            os.environ[GRAMMAR_ENV] = previous


def payload(template: str, case: str, phrase: str) -> dict:
    return {"id": case, "prompt": prompts.prompt(template, phrase, ())}


def trace_result(response: dict) -> dict:
    from experiments.g6.project import validity

    output = response["output"]
    native_finish = response["finish"]
    error = response["error"]
    if native_finish not in ("eog", "limit", "error", "timeout"):
        raise ValueError("unexpected native termination")
    if not all(
        type(response[key]) is int and response[key] >= 0
        for key in ("input_tokens", "output_tokens")
    ):
        raise ValueError("unexpected native token counts")
    status = validity(output, rules=False)
    return {
        **status,
        "finish": "error" if error is not None or native_finish == "timeout" else native_finish,
        "timed_out": native_finish == "timeout",
        "failure": "native" if error is not None or native_finish in ("error", "timeout") else None,
        "error_sha256": text_hash(error) if error is not None else None,
        "output_sha256": text_hash(output),
        "input_tokens": response["input_tokens"],
        "output_tokens": response["output_tokens"],
    }


def measure(child: VulkanRunner, name: str, pid: int, request: dict) -> dict:
    started_utc = utc_now()
    started_ns = time.perf_counter_ns()
    try:
        response = child.request(request)
    except RunnerError as error:
        ended_ns = time.perf_counter_ns()
        ended_utc = utc_now()
        result = {
            "json": False,
            "schema": False,
            "finish": "error",
            "timed_out": False,
            "failure": "transport",
            "error_sha256": text_hash(str(error)),
            "output_sha256": None,
            "input_tokens": None,
            "output_tokens": None,
        }
    else:
        ended_ns = time.perf_counter_ns()
        ended_utc = utc_now()
        result = trace_result(response)
    return {
        "model": name,
        "pid": pid,
        "id": request["id"],
        "input_sha256": protocol.fingerprint(request),
        "started_utc": started_utc,
        "ended_utc": ended_utc,
        "started_ns": started_ns,
        "ended_ns": ended_ns,
        **result,
    }


def run_block(children: dict, pids: dict, requests: dict, width: int, *, reverse: bool) -> list:
    order = MODELS[::-1] if reverse else MODELS
    queues = {
        name: deque(reversed(requests[name]) if reverse else requests[name]) for name in order
    }
    available = deque(order)
    active = {}
    rows = []
    transport_failed = False
    with ThreadPoolExecutor(max_workers=width) as pool:
        while active or (available and not transport_failed):
            while available and len(active) < width and not transport_failed:
                name = available.popleft()
                request = queues[name].popleft()
                future = pool.submit(measure, children[name], name, pids[name], request)
                active[future] = name
            done, _ = wait(active, return_when=FIRST_COMPLETED)
            for future in tuple(active):
                if future not in done:
                    continue
                name = active.pop(future)
                row = future.result()
                rows.append(row)
                transport_failed |= row["failure"] == "transport"
                if queues[name]:
                    available.append(name)
    return sorted(rows, key=lambda row: row["started_ns"])


def in_flight_peak(rows: list) -> int:
    edges = sorted(
        edge
        for row in rows
        for edge in ((row["started_ns"], 1), (row["ended_ns"], -1))
        if row["started_ns"] < row["ended_ns"]
    )
    peak = active = 0
    for _, change in edges:
        active += change
        peak = max(peak, active)
    return peak


def counts(rows: list, elapsed_s: float) -> dict:
    finishes = Counter(row["finish"] for row in rows)
    valid = sum(row["schema"] and row["finish"] == "eog" for row in rows)
    valid_or_limited = sum(row["schema"] and row["finish"] in ("eog", "limit") for row in rows)
    return {
        "attempts": len(rows),
        "finish": {status: finishes[status] for status in ("eog", "limit", "error")},
        "timeouts": sum(row["timed_out"] for row in rows),
        "json": sum(row["json"] for row in rows),
        "schema": sum(row["schema"] for row in rows),
        "valid": valid,
        "valid_or_limited": valid_or_limited,
        "elapsed_s": elapsed_s,
        "valid_per_min": valid * 60 / elapsed_s if elapsed_s else None,
        "valid_or_limited_per_min": valid_or_limited * 60 / elapsed_s if elapsed_s else None,
        "peak_in_flight": in_flight_peak(rows),
    }


def block_record(rows: list, expected: list, width: int, direction: str) -> dict:
    first = rows[0]
    last = max(rows, key=lambda row: row["ended_ns"])
    seconds = (last["ended_ns"] - first["started_ns"]) / 1_000_000_000
    observed = sorted((row["model"], row["id"], row["input_sha256"]) for row in rows)
    return {
        "direction": direction,
        "width": width,
        "started_utc": first["started_utc"],
        "ended_utc": last["ended_utc"],
        "same_workload": observed == expected,
        "workload_sha256": text_hash(bank.encoded(observed)),
        "by_model": dict(Counter(row["model"] for row in rows)),
        **counts(rows, seconds),
        "rows": rows,
    }


def differences(block: dict, baseline: dict) -> dict:
    left = {(row["model"], row["id"]): row for row in baseline["rows"]}
    right = {(row["model"], row["id"]): row for row in block["rows"]}
    paired = sorted(left.keys() & right.keys())
    return {
        "compared": len(paired),
        "different_outputs": [
            key for key in paired if left[key]["output_sha256"] != right[key]["output_sha256"]
        ],
        "different_outcomes": [
            key
            for key in paired
            if any(left[key][k] != right[key][k] for k in ("finish", "schema"))
        ],
    }


def summarize(blocks: list, widths: tuple[int, ...] = WIDTHS) -> dict:
    groups = {width: [block for block in blocks if block["width"] == width] for width in widths}
    baseline = {block["direction"]: block for block in groups[1]}
    result = {}
    for width, entries in groups.items():
        if not entries:
            continue
        rows = [row for block in entries for row in block["rows"]]
        matched = {
            block["direction"]: differences(block, baseline[block["direction"]])
            for block in entries
            if width != 1 and block["direction"] in baseline
        }
        result[str(width)] = {
            "blocks": len(entries),
            "same_workload": all(block["same_workload"] for block in entries),
            **counts(rows, sum(block["elapsed_s"] for block in entries)),
            "versus_width_one": matched,
            "reverse_versus_forward": differences(entries[1], entries[0])
            if len(entries) == 2
            else None,
        }
    return result


def ascent_stop(block: dict, best: dict | None) -> dict | None:
    errors = block["finish"]["error"]
    if errors:
        return {
            "reason": "native_timeout" if block["timeouts"] else "native_error",
            "width": block["width"],
            "errors": errors,
            "timeouts": block["timeouts"],
        }
    rate = block["valid_per_min"]
    if best is None or rate is None or rate >= best["valid_per_min"] * (1 - MAX_RATE_DROP):
        return None
    return {
        "reason": "valid_rate_drop",
        "width": block["width"],
        "valid_per_min": rate,
        "best_width": best["width"],
        "best_valid_per_min": best["valid_per_min"],
        "max_drop_fraction": MAX_RATE_DROP,
    }


def print_progress(block: dict) -> None:
    rate = block["valid_per_min"]
    rate_text = f"{rate:.2f}" if rate is not None else "unavailable"
    print(
        block["direction"],
        f"width={block['width']}",
        f"attempts={block['attempts']}",
        f"peak={block['peak_in_flight']}",
        f"elapsed_s={block['elapsed_s']:.3f}",
        f"valid={block['valid']}",
        f"valid_per_min={rate_text}",
        f"errors={block['finish']['error']}",
        f"limits={block['finish']['limit']}",
        f"timeouts={block['timeouts']}",
        flush=True,
    )


def readiness(child: VulkanRunner, model: dict, grammar_hash: str) -> dict:
    if child._process is None or child.ready.get("grammar_sha256") != grammar_hash:
        raise ValueError("Vulkan process or grammar receipt missing")
    receipt = child.receipt()
    return {
        "pid": child._process.pid,
        "layers": vulkan.offloaded_layers(receipt),
        "receipt_sha256": text_hash(receipt),
        "model_sha256": model["sha256"],
        "model_bytes": model["bytes"],
        "verify_ms": child.ready["verify_ms"],
        "load_ms": child.ready["load_ms"],
        "ready_utc": utc_now(),
    }


def exercise(report: dict, runner: Path, storage: Path, grammar: Path) -> None:
    report["stage"] = "prepare"
    records = {name: protocol.model_record(name) for name in MODELS}
    requests = {
        name: [payload(model["template"], f"W{i:02}", text) for i, text in enumerate(MEASURED, 1)]
        for name, model in records.items()
    }
    expected = sorted(
        (name, request["id"], protocol.fingerprint(request))
        for name, work in requests.items()
        for request in work
    )
    report["workload_sha256"] = text_hash(bank.encoded(expected))
    with grammar_environment(grammar), ExitStack() as stack:
        children = {}
        for name, model in records.items():
            report["stage"] = f"load/{name}"
            child = stack.enter_context(
                VulkanRunner(runner, "extract", model=model, exports=storage, timeout_s=180)
            )
            children[name] = child
            record = readiness(child, model, report["grammar_sha256"])
            report["residents"][name] = record
            print(name, "ready", record["pid"], flush=True)
        pids = {name: record["pid"] for name, record in report["residents"].items()}
        if len(set(pids.values())) != len(MODELS):
            raise ValueError("expected a distinct Vulkan process for each model")
        for name, phrase in zip(MODELS, WARMUP, strict=True):
            report["stage"] = f"warmup/{name}"
            request = payload(records[name]["template"], "warmup", phrase)
            row = measure(children[name], name, pids[name], request)
            report["warmup"].append(row)
            if row["finish"] == "error":
                raise RunnerError("Vulkan warmup failed")

        def measure_block(width: int, direction: str) -> dict:
            report["stage"] = f"measure/{direction}/{width}"
            rows = run_block(children, pids, requests, width, reverse=direction == "reverse")
            block = block_record(rows, expected, width, direction)
            report["blocks"].append(block)
            print_progress(block)
            if not block["same_workload"] or any(row["failure"] == "transport" for row in rows):
                raise RunnerError("Vulkan comparison lost its matched workload")
            return block

        best = None
        eligible = []
        for width in widths_for(report["protocol"]):
            block = measure_block(width, "forward")
            if not block["finish"]["error"]:
                eligible.append(width)
            stop = ascent_stop(block, best)
            if stop is not None:
                report["ascent_stop"] = stop
                print("ascent stopped", width, stop["reason"], flush=True)
                break
            rate = block["valid_per_min"]
            if rate is not None and (best is None or rate > best["valid_per_min"]):
                best = block
        report["reverse_plan"] = eligible[::-1]
        for width in report["reverse_plan"]:
            measure_block(width, "reverse")
        report["stage"] = "close"


def capture(runner: Path, storage: Path, output: Path, *, all_widths: bool = False) -> None:
    runner = runner.resolve(strict=True)
    storage = storage.resolve(strict=True)
    destination = output.resolve()
    roots = (bank.ROOT.parents[1], storage, runner.parent)
    if any(destination.is_relative_to(path) for path in roots) or any(
        (parent / ".git").exists() for parent in destination.parents
    ):
        raise ValueError("store the measurement outside Git, weights and engine")
    if not storage.is_dir():
        raise ValueError("model storage must be a directory")
    grammar = GRAMMAR.resolve(strict=True)
    vulkan.verify_engine(runner)
    report = {
        "protocol": ALL_WIDTHS_PROTOCOL if all_widths else ORIGINAL_PROTOCOL,
        "engine": vulkan.ENGINE,
        "binary_sha256": bank.file_digest(runner),
        "grammar_sha256": bank.file_digest(grammar),
        "device": vulkan.DEVICE,
        "clock": time.get_clock_info("perf_counter").implementation,
        "started_utc": utc_now(),
        "models": list(MODELS),
        "resident_target": len(MODELS),
        "cases_per_model_per_block": len(MEASURED),
        "residents": {},
        "warmup": [],
        "blocks": [],
        "ascent_stop": None,
        "reverse_plan": [],
        "closed": False,
    }
    with destination.open("x", encoding="utf-8", newline="\n") as stream:
        try:
            exercise(report, runner, storage, grammar)
        except BaseException as error:
            report["failure"] = {"type": type(error).__name__, "sha256": text_hash(str(error))}
            raise
        else:
            report["closed"] = True
        finally:
            report["ended_utc"] = utc_now()
            report["widths"] = summarize(report["blocks"], widths_for(report["protocol"]))
            print(bank.encoded(report), file=stream)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    for option in ("storage", "runner", "out"):
        parser.add_argument(f"--{option}", type=Path, required=True)
    parser.add_argument("--all-widths", action="store_true", help="Also measure widths 3 and 5.")
    args = parser.parse_args()
    try:
        capture(args.runner, args.storage, args.out, all_widths=args.all_widths)
    except (RunnerError, KeyboardInterrupt):
        raise SystemExit("Vulkan capture interrupted. See the local measurement record.") from None


if __name__ == "__main__":
    main()
