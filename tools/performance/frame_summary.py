"""Summarize Pulsys profile frames from a single UTF-8 adb logcat -v epoch capture.

START and END delimit half-open windows in device wall time. Rates count observed
raster completions. Phases without samples have no timing or budget statistics.
"""

import argparse
import json
import math
import re
from bisect import bisect_right
from collections.abc import Iterable
from dataclasses import dataclass, field
from fractions import Fraction
from pathlib import Path

MICROSECONDS_PER_SECOND = 1_000_000
MICROSECONDS_PER_MILLISECOND = 1_000
TRACE_LINE = re.compile(r"\bPulsysMetrics\b|\bPULSYS_FRAMES_")
LOG_LINE = re.compile(
    r"(?P<seconds>[0-9]+)\.(?P<fraction>[0-9]{1,6})\s+"
    r"(?P<pid>[0-9]+)\s+[0-9]+\s+[VDIWEFAS]\s+"
    r"(?P<tag>flutter|PulsysMetrics)\s*:\s*(?P<message>.*)"
)
MARKER = re.compile(r"(START|END):([^\s:]+)")
FRAME_PREFIX = "PULSYS_FRAMES_V1 "
FRAME_ROW = re.compile(r"[0-9]{1,19}(?:,[0-9]{1,19}){7}")


@dataclass(frozen=True)
class Frame:
    number: int
    raster_finish_wall_time_us: int
    build_us: int
    raster_us: int
    total_us: int
    vsync_overhead_us: int


@dataclass(frozen=True)
class Marker:
    action: str
    phase: str
    wall_time_us: int
    line: int


@dataclass(frozen=True)
class Interval:
    phase: str
    start_us: int
    end_us: int


@dataclass
class PhaseSamples:
    duration_us: int = 0
    intervals: int = 0
    intervals_with_frames: int = 0
    frames: list[Frame] = field(default_factory=list)


def parse_marker(record: re.Match[str], line_number: int) -> Marker:
    if not (marker := MARKER.fullmatch(record["message"])):
        raise ValueError(f"line {line_number}: invalid phase marker")
    wall_time_us = int(record["seconds"]) * MICROSECONDS_PER_SECOND
    wall_time_us += int(record["fraction"].ljust(6, "0"))
    return Marker(marker[1], marker[2], wall_time_us, line_number)


def phase_intervals(markers: list[Marker]) -> list[Interval]:
    intervals: list[Interval] = []
    start: Marker | None = None
    for marker in markers:
        if marker.action == "START":
            if start or (intervals and marker.wall_time_us < intervals[-1].end_us):
                raise ValueError(f"line {marker.line}: overlapping phase intervals")
            start = marker
            continue
        if start is None or marker.phase != start.phase:
            raise ValueError(f"line {marker.line}: END has no matching START")
        if marker.wall_time_us <= start.wall_time_us:
            raise ValueError(f"line {marker.line}: phase duration must be positive")
        intervals.append(Interval(start.phase, start.wall_time_us, marker.wall_time_us))
        start = None
    if start:
        raise ValueError(f"line {start.line}: phase {start.phase!r} has no END")
    if not intervals:
        raise ValueError("capture contains no phase intervals")
    return intervals


def parse_frame_batch(message: str, line_number: int) -> Iterable[Frame]:
    if not message.startswith(FRAME_PREFIX):
        raise ValueError(f"line {line_number}: expected a PULSYS_FRAMES_V1 batch")
    for row in message.removeprefix(FRAME_PREFIX).split("|"):
        if not FRAME_ROW.fullmatch(row):
            raise ValueError(f"line {line_number}: invalid frame row")
        number, wall_time_us, build_us, raster_us, total_us, vsync_us, _, _ = map(
            int, row.split(",")
        )
        if wall_time_us == 0 or total_us < build_us + raster_us + vsync_us:
            raise ValueError(
                f"line {line_number}: inconsistent timing for frame {number}"
            )
        yield Frame(number, wall_time_us, build_us, raster_us, total_us, vsync_us)


def read_trace(lines: Iterable[str]) -> tuple[list[Interval], list[Frame], int]:
    markers: list[Marker] = []
    frames: dict[int, Frame] = {}
    flutter_pid: int | None = None
    for line_number, line in enumerate(lines, start=1):
        if not TRACE_LINE.search(line):
            continue
        if not (record := LOG_LINE.fullmatch(line.strip())):
            raise ValueError(f"line {line_number}: expected adb logcat -v epoch format")
        if record["tag"] == "PulsysMetrics":
            markers.append(parse_marker(record, line_number))
            continue
        pid = int(record["pid"])
        if flutter_pid is not None and pid != flutter_pid:
            raise ValueError(f"line {line_number}: multiple Flutter frame PIDs")
        flutter_pid = pid
        for frame in parse_frame_batch(record["message"], line_number):
            if frame.number in frames:
                raise ValueError(f"line {line_number}: duplicate frame {frame.number}")
            frames[frame.number] = frame
    intervals = phase_intervals(markers)
    if flutter_pid is None:
        raise ValueError("capture contains no Flutter frame batches")
    return intervals, list(frames.values()), flutter_pid


def group_frames(
    intervals: list[Interval], frames: list[Frame]
) -> tuple[dict[str, PhaseSamples], int]:
    interval_starts_us = [interval.start_us for interval in intervals]
    groups: dict[str, PhaseSamples] = {}
    for interval in intervals:
        group = groups.setdefault(interval.phase, PhaseSamples())
        group.intervals += 1
        group.duration_us += interval.end_us - interval.start_us

    populated_intervals: set[int] = set()
    outside = 0
    for frame in frames:
        wall_time_us = frame.raster_finish_wall_time_us
        index = bisect_right(interval_starts_us, wall_time_us) - 1
        if index < 0 or wall_time_us >= intervals[index].end_us:
            outside += 1
            continue
        group = groups[intervals[index].phase]
        group.frames.append(frame)
        if index not in populated_intervals:
            group.intervals_with_frames += 1
            populated_intervals.add(index)
    return groups, outside


def percentiles_ms(durations_us: Iterable[int]) -> dict[str, float | None]:
    percentages = {"p50": 50, "p95": 95, "p99": 99, "max": 100}
    ordered = sorted(durations_us)
    count = len(ordered)
    if not count:
        return dict.fromkeys(percentages)
    return {
        name: ordered[(percentile * count + 99) // 100 - 1]
        / MICROSECONDS_PER_MILLISECOND
        for name, percentile in percentages.items()
    }


def summarize_phase(group: PhaseSamples, budget_us: int) -> dict[str, object]:
    frames = group.frames
    over_budget: dict[str, int | None] = dict.fromkeys(("build", "raster", "either"))
    if frames:
        over_budget = {
            "build": sum(frame.build_us > budget_us for frame in frames),
            "raster": sum(frame.raster_us > budget_us for frame in frames),
            "either": sum(
                max(frame.build_us, frame.raster_us) > budget_us for frame in frames
            ),
        }
    return {
        "intervals": group.intervals,
        "intervals_with_frames": group.intervals_with_frames,
        "duration_ms": group.duration_us / MICROSECONDS_PER_MILLISECOND,
        "frames": len(frames),
        "observed_frames_per_second": len(frames)
        * MICROSECONDS_PER_SECOND
        / group.duration_us,
        "build_ms": percentiles_ms(frame.build_us for frame in frames),
        "raster_ms": percentiles_ms(frame.raster_us for frame in frames),
        "total_ms": percentiles_ms(frame.total_us for frame in frames),
        "vsync_overhead_ms": percentiles_ms(
            frame.vsync_overhead_us for frame in frames
        ),
        "over_budget_frames": over_budget,
    }


def summarize(lines: Iterable[str], refresh_hz: Fraction) -> dict[str, object]:
    intervals, frames, flutter_pid = read_trace(lines)
    groups, outside = group_frames(intervals, frames)
    if outside == len(frames):
        raise ValueError("no Flutter frame wall timestamps fall within a marked phase")
    budget_us = MICROSECONDS_PER_SECOND / refresh_hz
    whole_budget_us = math.floor(budget_us)
    return {
        "refresh_hz": float(refresh_hz),
        "frame_budget_ms": float(budget_us / MICROSECONDS_PER_MILLISECOND),
        "flutter_pid": flutter_pid,
        "frames_outside_phases": outside,
        "phases": {
            phase: summarize_phase(group, whole_budget_us)
            for phase, group in groups.items()
        },
    }


def positive_hz(text: str) -> Fraction:
    try:
        value = Fraction(text)
        if 0 < float(value) < math.inf and math.isfinite(
            float(MICROSECONDS_PER_SECOND / value)
        ):
            return value
    except (ValueError, OverflowError, ZeroDivisionError):
        pass
    raise argparse.ArgumentTypeError("refresh rate must be a finite positive number")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path, help="UTF-8 logcat epoch capture")
    parser.add_argument(
        "--hz", type=positive_hz, required=True, help="display refresh rate"
    )
    args = parser.parse_args()
    try:
        with args.log.open(encoding="utf-8-sig") as capture:
            summary = summarize(capture, args.hz)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(json.dumps(summary, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
