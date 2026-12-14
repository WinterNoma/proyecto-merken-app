"""Recompute activity and concurrency from the published, process-scoped Windows samples."""

import csv
from pathlib import Path
from tempfile import TemporaryDirectory

from experiments.g6 import bank

from . import protocol, vulkan_activity, vulkan_dialogue, vulkan_score, width_results

RESULTS = protocol.ROOT / "results"
GPU = RESULTS / "vulkan"
TRIALS = (("matched", "parallel"), ("sweep", "quick-paired"))
FIELDS = ("pid", "layers", "log_sha256", "started_utc", "finished_utc")


def _json(path: Path) -> dict:
    return bank.decode(path.read_text(encoding="utf8"))


def _windows_files(destination: Path) -> None:
    selected = [Path("adapter-map.json")]
    for _, key in TRIALS:
        selected.extend(Path(key, filename) for filename in ("processes.csv", "counters.csv"))
    # Sample digests cover the original CRLF bytes, while Git stores the selected rows as LF.
    for relative in selected:
        data = (GPU / relative).read_text(encoding="utf8")
        output = destination / relative
        output.parent.mkdir(exist_ok=True, parents=True)
        output.write_text(data, encoding="utf8", newline="\r\n")


def _check(name: str, row: dict, monitor: Path, *, dialogue: bool) -> None:
    digest = row["capture_sha256"]
    activity = row["activity"]
    file = f"dialogue-vulkan-{name}.csv" if dialogue else f"{name}.csv"
    settings = {key: activity[key] for key in FIELDS} if dialogue else row["execution"]
    verified = vulkan_activity.verify(
        name,
        digest,
        settings,
        RESULTS / "cpu" / file,
        monitor,
        expected_items=104 if dialogue else 80,
    )
    if dialogue:
        verified["finish_source"] = "last_episode_receipt_upper_bound"
        if (
            verified["recorded_dialogue_calls"] != row["time"]["attempts"]
            or verified["finished_utc"] != verified["final_progress_utc"]
        ):
            raise ValueError("inconsistent final dialogue receipt")
    if verified != activity:
        raise ValueError(f"activity recount differs for {name}")


def _capture_receipts(monitor: Path) -> None:
    if bank.file_digest(vulkan_score.SEALED) != vulkan_score.SEALED_SHA256:
        raise ValueError("unexpected GPU receipt list")
    receipts = _json(vulkan_score.SEALED)
    if receipts.keys() != set(protocol.ORIGINALS):
        raise ValueError("incomplete GPU controls")
    for name, digest in receipts.items():
        result = _json(RESULTS / "contrast" / f"{name}.json")
        if digest != result["capture_sha256"] or result["time"]["attempts"] != 80:
            raise ValueError("different GPU contrast capture")
        _check(name, result, monitor, dialogue=False)
    for name in vulkan_dialogue.ENGINES:
        result = _json(RESULTS / "dialogue/metrics" / f"vulkan-{name}.json")
        _check(name, result, monitor, dialogue=True)


def _card_memory(monitor: Path, adapter: str) -> dict:
    with (monitor / "counters.csv").open(encoding="utf8", newline="") as stream:
        rows = csv.DictReader(stream, strict=True)
        values = {}
        for row in rows:
            if row["instance"] != adapter or row["status"] not in ("0", "1"):
                continue
            key = int(row["sample"]), row["counter"]
            if key in values:
                raise ValueError("duplicate monitor sample")
            values[key] = vulkan_activity._utc(row["utc"]), int(row["value"])
    return values


def _paired_guard(rows: list[dict], monitor: Path, adapter: str, max_age_s: int) -> None:
    memory = _card_memory(monitor, adapter)
    for row in rows:
        stamps = set()
        for kind in ("dedicated", "shared"):
            key = int(row["sample"]), f"gpu adapter memory/{kind} usage"
            if key not in memory:
                raise ValueError("guard lacks paired device sample")
            timestamp, value = memory[key]
            stamps.add(timestamp)
            age = (vulkan_activity._utc(row["utc"]) - timestamp).total_seconds()
            if value != int(row[f"{kind}_bytes"]) or not 0 <= age <= max_age_s:
                raise ValueError("stale or inconsistent guard sample")
        if len(stamps) != 1:
            raise ValueError("adapter memory samples from different instants")


def _guard(path: Path, first: str, last: str, capacity: int) -> list[dict]:
    with path.open(encoding="utf8", newline="") as stream:
        rows = list(csv.DictReader(stream, strict=True))
    times = [vulkan_activity._utc(r["utc"]) for r in rows]
    if (
        not times
        or times[0] > vulkan_activity._utc(first)
        or times[-1] < vulkan_activity._utc(last)
    ):
        raise ValueError("guard does not span the measured blocks")
    samples = [int(row["sample"]) for row in rows]
    if (
        samples[0] <= 0
        or any(b < a for a, b in zip(samples, samples[1:]))
        or any(
            not 0 < (b - a).total_seconds() <= width_results.MAX_PDH_GAP_S
            for a, b in zip(times, times[1:])
        )
    ):
        raise ValueError("invalid guard cadence or sample order")
    for row in rows:
        free = int(row["free_vram_bytes"])
        if (
            free + int(row["dedicated_bytes"]) != capacity
            or not width_results.MIN_DEDICATED_FREE <= free <= capacity
            or not 0 <= int(row["shared_bytes"]) <= width_results.MAX_SHARED
            or int(row["free_ram_bytes"]) < 3 * width_results.GIB
        ):
            raise ValueError("insufficient or inconsistent recorded headroom")
    return rows


def _sweep(name: str, monitor: Path) -> dict:
    expected = _json(GPU / f"{name}-metrics.json")
    raw = GPU / f"width-{name}.json"
    actual = width_results.analyze(raw, expected["capture_sha256"], monitor)
    if bank.encoded(actual) != bank.encoded(expected):
        raise ValueError(f"width recount differs for {name}")
    blocks = _json(raw)["blocks"]
    reference = actual["widths"]["1"]["blocks"]["forward"]
    readings = _guard(
        GPU / f"width-{name}.guard.csv",
        blocks[0]["started_utc"],
        blocks[-1]["ended_utc"],
        reference["gpu"]["dedicated_capacity_bytes"],
    )
    _paired_guard(
        readings, monitor, reference["gpu"]["adapter_instance"], 12 if name == "matched" else 4
    )
    return {
        (row["model"], row["id"]): (
            row["input_sha256"],
            row["output_sha256"],
            row["finish"],
            row["schema"],
        )
        for row in blocks[0]["rows"]
    }


def verify() -> None:
    with TemporaryDirectory(prefix="pulsys-g6-pdh-") as folder:
        root = Path(folder)
        _windows_files(root)
        _capture_receipts(root / "parallel")
        first, second = (_sweep(name, root / monitor) for name, monitor in TRIALS)
        if first != second:
            raise ValueError("different reference workloads or outcomes across sweeps")
    print("Recounted GPU activity for 15 contrasts, 2 dialogue runs and 2 matched sweeps.")


if __name__ == "__main__":
    verify()
