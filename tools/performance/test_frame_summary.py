import json
import subprocess
import sys
import tempfile
import unittest
from fractions import Fraction
from pathlib import Path

from tools.performance import frame_summary

EPOCH_SECONDS = 1_797_228_458


def marker(action: str, phase: str, fraction: str, *, pid: int = 10_404) -> str:
    return f"         {EPOCH_SECONDS}.{fraction} {pid} {pid} I PulsysMetrics: {action}:{phase}"


def frame_row(
    number: int,
    finish_offset_us: int,
    *,
    build_us: int = 6_000,
    raster_us: int = 1_800,
    total_us: int = 8_200,
    vsync_us: int = 400,
) -> str:
    finish_us = EPOCH_SECONDS * 1_000_000 + finish_offset_us
    return f"{number},{finish_us},{build_us},{raster_us},{total_us},{vsync_us},0,512"


def batch(*rows: str, pid: int = 111) -> str:
    return (
        f"{EPOCH_SECONDS}.400 {pid} {pid} I flutter : PULSYS_FRAMES_V1 {'|'.join(rows)}"
    )


def probe_markers() -> list[str]:
    return [marker("START", "probe", "125"), marker("END", "probe", "165", pid=10_406)]


class FrameSummaryTest(unittest.TestCase):
    def test_assigns_delayed_batches_by_wall_time_and_combines_repeated_phases(
        self,
    ) -> None:
        lines = [
            "--------- beginning of main",
            f"{EPOCH_SECONDS}.090 111 111 I flutter : unrelated startup message",
            marker("START", "nav", "125"),
            marker("END", "nav", "165", pid=10_406),
            marker("START", "adjacent", "165"),
            marker("END", "adjacent", "175"),
            marker("START", "idle", "175001"),
            marker("END", "idle", "225"),
            marker("START", "nav", "250"),
            marker("END", "nav", "290"),
            marker("START", "nav", "300"),
            marker("END", "nav", "320"),
            batch(
                *(
                    frame_row(number, offset)
                    for number, offset in enumerate(
                        (
                            124_999,
                            125_000,
                            155_000,
                            165_000,
                            175_000,
                            225_000,
                            249_999,
                            250_000,
                            290_000,
                        ),
                        start=42,
                    )
                )
            ),
        ]
        summary = frame_summary.summarize(lines, Fraction(60))
        self.assertEqual(summary["flutter_pid"], 111)
        self.assertEqual(summary["refresh_hz"], 60)
        self.assertAlmostEqual(summary["frame_budget_ms"], 1000 / 60)
        self.assertEqual(summary["frames_outside_phases"], 5)
        nav = summary["phases"]["nav"]
        self.assertEqual(nav["intervals"], 3)
        self.assertEqual(nav["intervals_with_frames"], 2)
        self.assertEqual(nav["duration_ms"], 100.0)
        self.assertEqual(nav["frames"], 3)
        self.assertEqual(nav["observed_frames_per_second"], 30.0)
        self.assertEqual(summary["phases"]["adjacent"]["frames"], 1)
        idle = summary["phases"]["idle"]
        self.assertEqual(idle["intervals"], 1)
        self.assertEqual(idle["intervals_with_frames"], 0)
        self.assertEqual(idle["duration_ms"], 49.999)
        self.assertEqual(idle["frames"], 0)
        self.assertEqual(idle["observed_frames_per_second"], 0.0)
        self.assertEqual(idle["build_ms"], dict.fromkeys(("p50", "p95", "p99", "max")))
        self.assertEqual(
            idle["over_budget_frames"], dict.fromkeys(("build", "raster", "either"))
        )

    def test_nearest_rank_percentiles_keep_timing_series_separate(self) -> None:
        rows = [
            frame_row(
                value,
                125_000 + value,
                build_us=value * 1_000,
                raster_us=value * 100,
                total_us=value * 2_000,
                vsync_us=value * 10,
            )
            for value in range(20, 0, -1)
        ]
        lines = [*probe_markers(), batch(*rows[:16]), batch(*rows[16:])]
        probe = frame_summary.summarize(lines, Fraction(60))["phases"]["probe"]
        self.assertEqual(
            probe["build_ms"], {"p50": 10.0, "p95": 19.0, "p99": 20.0, "max": 20.0}
        )
        self.assertEqual(
            probe["raster_ms"], {"p50": 1.0, "p95": 1.9, "p99": 2.0, "max": 2.0}
        )
        self.assertEqual(
            probe["total_ms"], {"p50": 20.0, "p95": 38.0, "p99": 40.0, "max": 40.0}
        )
        self.assertEqual(
            probe["vsync_overhead_ms"],
            {"p50": 0.1, "p95": 0.19, "p99": 0.2, "max": 0.2},
        )

    def test_budget_is_strict_counts_union_and_excludes_total_span(self) -> None:
        for hz, at_most_budget_us in ((60, 16_666), (100, 10_000)):
            with self.subTest(hz=hz):
                over_budget_us = at_most_budget_us + 1
                stage_durations = [
                    (at_most_budget_us, at_most_budget_us),
                    (over_budget_us, 4_000),
                    (4_000, over_budget_us),
                    (over_budget_us, over_budget_us),
                ]
                rows = [
                    frame_row(
                        number,
                        155_000 + number,
                        build_us=build_us,
                        raster_us=raster_us,
                        total_us=40_000,
                    )
                    for number, (build_us, raster_us) in enumerate(stage_durations)
                ]
                probe = frame_summary.summarize(
                    [*probe_markers(), batch(*rows)], Fraction(hz)
                )["phases"]["probe"]
                self.assertEqual(
                    probe["over_budget_frames"], {"build": 2, "raster": 2, "either": 3}
                )

    def test_rejects_invalid_trace_records_without_silently_dropping_samples(
        self,
    ) -> None:
        valid = batch(frame_row(42, 155_000))
        for broken, reason in (
            (
                valid.replace(f"{EPOCH_SECONDS}.400", "walltime"),
                "expected adb logcat -v epoch format",
            ),
            (
                valid.replace("FRAMES_V1", "FRAMES_V2"),
                "expected a PULSYS_FRAMES_V1 batch",
            ),
            (batch(""), "expected a PULSYS_FRAMES_V1 batch"),
            (batch(frame_row(43, 155_001)) + "|", "invalid frame row"),
            (valid.removesuffix(",512"), "invalid frame row"),
            (valid.replace(",6000,", ",-6000,"), "invalid frame row"),
            (valid.replace(",8200,", ",8199,"), "inconsistent timing"),
            (
                valid.replace(str(EPOCH_SECONDS * 1_000_000 + 155_000), "0"),
                "inconsistent timing",
            ),
            (valid, "duplicate frame 42"),
            (batch(frame_row(43, 155_001), pid=222), "multiple Flutter frame PIDs"),
            (marker("BEGIN", "broken", "200"), "invalid phase marker"),
        ):
            with self.subTest(broken=broken, reason=reason):
                with self.assertRaisesRegex(ValueError, f"line 4: {reason}"):
                    frame_summary.summarize(
                        [*probe_markers(), valid, broken], Fraction(60)
                    )

    def test_rejects_unmatched_inverted_or_overlapping_markers(self) -> None:
        start, end = probe_markers()
        for markers, reason in (
            ([start], "has no END"),
            ([end], "END has no matching START"),
            ([start, marker("END", "other", "165")], "END has no matching START"),
            ([start, marker("END", "probe", "125")], "phase duration must be positive"),
            ([start, marker("END", "probe", "124")], "phase duration must be positive"),
            (
                [start, marker("START", "other", "130"), end],
                "overlapping phase intervals",
            ),
            (
                [start, end, marker("START", "other", "164")],
                "overlapping phase intervals",
            ),
        ):
            with self.subTest(markers=markers):
                with self.assertRaisesRegex(ValueError, reason):
                    frame_summary.summarize(
                        [*markers, batch(frame_row(42, 155_000))], Fraction(60)
                    )

    def test_rejects_unusable_capture(self) -> None:
        for lines, reason in (
            ([batch(frame_row(42, 155_000))], "no phase intervals"),
            (probe_markers(), "no Flutter frame batches"),
            (
                [*probe_markers(), batch(frame_row(42, 165_000))],
                "no Flutter frame wall timestamps",
            ),
        ):
            with self.subTest(reason=reason):
                with self.assertRaisesRegex(ValueError, reason):
                    frame_summary.summarize(lines, Fraction(60))

    def test_cli_reads_utf8_bom_and_writes_json_to_stdout(self) -> None:
        lines = [*probe_markers(), batch(frame_row(42, 155_000))]
        result = run_cli(lines, "59.94")
        self.assertEqual(result.returncode, 0, result.stderr)
        summary = json.loads(result.stdout)
        self.assertEqual(summary["refresh_hz"], 59.94)
        self.assertEqual(summary["phases"]["probe"]["frames"], 1)
        self.assertEqual(result.stderr, "")

    def test_cli_fails_without_json_for_unusable_capture_or_refresh_rate(self) -> None:
        for hz, error in (
            ("60", "no Flutter frame batches"),
            ("0", "finite positive number"),
            ("nan", "finite positive number"),
        ):
            with self.subTest(hz=hz):
                result = run_cli(probe_markers(), hz)
                self.assertEqual(result.returncode, 2)
                self.assertIn(error, result.stderr)
                self.assertEqual(result.stdout, "")


def run_cli(lines: list[str], hz: str) -> subprocess.CompletedProcess[str]:
    with tempfile.TemporaryDirectory() as folder:
        capture = Path(folder) / "capture with spaces.log"
        capture.write_text("\n".join(lines), encoding="utf-8-sig")
        return subprocess.run(
            [sys.executable, "-B", frame_summary.__file__, str(capture), "--hz", hz],
            capture_output=True,
            text=True,
            timeout=10,
            check=False,
        )
