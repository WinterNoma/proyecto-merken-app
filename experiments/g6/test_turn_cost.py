from pathlib import Path

import pytest

from experiments.g6 import turn_cost
from experiments.g6.bank import ROOT, decode, encoded, file_digest, read_lines
from experiments.g6.client import RunnerError
from experiments.g6.mobile import NAME, messages


@pytest.fixture
def desktop(tmp_path):
    executable = tmp_path / "g6-runner.exe"
    executable.write_bytes(b"runner double")
    records = read_lines(ROOT / "results" / "raw" / f"{NAME}.jsonl")
    selected = set(messages())
    reference = {row["id"]: row for row in records if row.get("id") in selected}
    for row in records:
        if "start" in row:
            row["start"]["binary"] = file_digest(executable)
    capture = tmp_path / f"{NAME}.jsonl"
    capture.write_text("".join(encoded(row) + "\n" for row in records), encoding="utf-8")
    return executable, capture, reference


class RunnerDouble:
    ready = {"ready": True, "load_ms": 32, "verify_ms": 9}

    def __init__(self, reference):
        self.reference = reference
        self.requests = []
        self.launches = 0
        self.closed = False
        self.failure = None
        self.first_response = {}
        self.clock_ms = 0

    def __call__(self, executable, mode, *, model):
        assert mode == "extract" and model["id"] == NAME
        self.launches += 1
        return self

    def __enter__(self):
        self.clock_ms += 42
        return self

    def __exit__(self, *_):
        self.closed = True
        if self.failure == "exit":
            raise RunnerError("failed on exit")

    def request(self, request):
        self.requests.append(request)
        if self.failure == "request":
            raise RunnerError("failed on request")
        self.clock_ms += 18
        row = self.reference[request["id"]].copy()
        row.pop("input_sha256")
        row.update(
            wall_ms=14,
            elapsed_ms=13,
            ttft_ms=2,
            last_token_ms=12,
            peak_rss_bytes=1_000_000 + len(self.requests),
            peak_rss_reason=None,
        )
        if len(self.requests) == 1:
            row.update(self.first_response)
        return row


@pytest.fixture
def runner(monkeypatch, desktop):
    double = RunnerDouble(desktop[2])
    monkeypatch.setattr(turn_cost, "Runner", double)
    return double


@pytest.fixture
def windows_builds(monkeypatch, desktop):
    executable, capture, _ = desktop
    builds = {"g6-runner": executable}
    for name in ("g6-single", "g6-compact", "g6-dual"):
        builds[name] = capture.parent / f"{name}.exe"
        builds[name].write_bytes(name.encode("ascii"))
    registry = capture.parent / "windows.sha256.json"
    registry.write_text(encoded({k: file_digest(v) for k, v in builds.items()}), encoding="utf-8")
    monkeypatch.setattr(turn_cost, "WINDOWS_REGISTRY", registry)
    return builds, registry


@pytest.mark.parametrize(
    ("variant", "threads", "context"),
    [("single", 1, 4096), ("compact", 1, 2048), ("dual", 2, 2048)],
)
def test_cli_uses_the_registered_variant_in_the_same_trials(
    desktop, runner, windows_builds, monkeypatch, variant, threads, context
):
    original, capture, _ = desktop
    name = f"g6-{variant}"
    executable = windows_builds[0][name]
    output = capture.parent / "report.json"
    args = ["turn_cost", "--runner", str(executable), "--raw", str(capture.parent)]
    monkeypatch.setattr(turn_cost.sys, "argv", [*args, "--out", str(output), "--variant", variant])
    turn_cost.main()

    report = decode(output.read_text(encoding="utf-8"))
    assert report["q4"]["settings"] == {"name": name, "threads": threads, "context": context}
    assert report["q4"]["startup"]["binary"] == file_digest(executable)
    assert report["reference"]["starts"][0]["binary"] == file_digest(original)
    assert report["order"] == list(messages()) == [request["id"] for request in runner.requests]
    assert report["rules"]["time"]["total_ms"]["n"] == 20
    assert report["q4"]["time"]["total_ms"]["n"] == 20


def test_variant_rejects_a_crossed_executable_or_reference(desktop, runner, windows_builds):
    _, capture, _ = desktop
    builds, registry = windows_builds
    with pytest.raises(ValueError, match="registration for g6-dual"):
        turn_cost.measure(builds["g6-compact"], capture.parent, variant="dual")

    entries = decode(registry.read_text(encoding="utf-8"))
    entries["g6-runner"] = "a" * 64
    registry.write_text(encoded(entries), encoding="utf-8")
    with pytest.raises(ValueError, match="differs from the original desktop capture"):
        turn_cost.measure(builds["g6-compact"], capture.parent, variant="compact")
    assert runner.launches == 0


@pytest.mark.parametrize("problem", ["keys", "invalid SHA-256", "duplicate SHA-256"])
def test_variant_rejects_a_bad_registration(windows_builds, problem):
    builds, registry = windows_builds
    entries = decode(registry.read_text(encoding="utf-8"))
    if problem == "keys":
        entries["libc++_shared.so"] = entries.pop("g6-single")
    elif problem == "invalid SHA-256":
        entries["g6-single"] = "A" * 64
    else:
        entries["g6-single"] = entries["g6-dual"]
    registry.write_text(encoded(entries), encoding="utf-8")
    with pytest.raises(ValueError, match=problem):
        turn_cost._build("dual", file_digest(builds["g6-dual"]))


def test_default_uses_only_the_binary_from_the_original_capture(desktop, runner, windows_builds):
    original, capture, _ = desktop
    builds, registry = windows_builds
    with pytest.raises(ValueError, match="differs from the original desktop capture"):
        turn_cost.measure(builds["g6-dual"], capture.parent)
    assert runner.launches == 0
    registry.write_text("invalid JSON", encoding="utf-8")
    report = turn_cost.measure(original, capture.parent)
    assert report["q4"]["settings"] == {"name": "g6-runner", "threads": 4, "context": 4096}
    assert runner.launches == 1


def test_total_includes_dialogue_and_excludes_catalog_preload(desktop, runner, monkeypatch):
    executable, capture, _ = desktop
    original_episode, original_prompt, original_digest = (
        turn_cost.Episode,
        turn_cost.prompt,
        turn_cost.digest,
    )
    catalog = ROOT.parent / "asistente-piloto" / "fichas.json"
    original_read_bytes = Path.read_bytes
    catalog_reads = []
    episodes = []

    class TimedEpisode(original_episode):
        def __init__(self):
            runner.clock_ms += 2
            episodes.append(not runner.launches)
            super().__init__()

        def step(self, *args, **kwargs):
            runner.clock_ms += 3
            value = super().step(*args, **kwargs)
            runner.clock_ms += 5
            return value

    def timed_prompt(template, text, history):
        assert history == ()
        runner.clock_ms += 11
        return original_prompt(template, text, history)

    def slow_hash(data):
        runner.clock_ms += 100
        return original_digest(data)

    def slow_catalog_read(path):
        if path == catalog:
            catalog_reads.append(len(episodes))
            runner.clock_ms += 100
        return original_read_bytes(path)

    monkeypatch.setattr(turn_cost, "Episode", TimedEpisode)
    monkeypatch.setattr(turn_cost, "prompt", timed_prompt)
    monkeypatch.setattr(turn_cost, "digest", slow_hash)
    monkeypatch.setattr(turn_cost, "perf_counter_ns", lambda: runner.clock_ms * 1_000_000)
    monkeypatch.setattr(Path, "read_bytes", slow_catalog_read)
    report = turn_cost.measure(executable, capture.parent)
    expected = messages()
    assert episodes == [True] * 20 + [False] * 20 and runner.launches == 1 and runner.closed
    assert report["order"] == list(expected)
    assert runner.requests == [{"id": k, "prompt": v} for k, v in expected.items()]
    assert catalog_reads == [0]
    assert report["catalog"]["load_ms"] == 100
    assert report["catalog"]["sha256"] == file_digest(catalog)
    assert report["rules"]["time"]["total_ms"] == {"n": 20, "median": 10, "p95": 10}
    assert report["q4"]["time"]["total_ms"] == {"n": 20, "median": 39, "p95": 39}
    assert {row["total_ms"] for row in report["rules"]["turns"]} == {10}
    assert {row["total_ms"] for row in report["q4"]["turns"]} == {39}
    assert report["q4"]["time"]["direct"]["wall_ms"]["median"] == 14
    assert report["q4"]["time"]["direct"]["peak_rss_bytes"] == 1_000_020
    assert report["q4"]["startup"]["process_ready_ms"] == 42
    assert report["q4"]["startup"]["load_ms"] == 32
    assert report["q4"]["startup"]["binary"] == file_digest(executable)
    assert report["reference"]["capture_sha256"] == file_digest(capture)
    assert report["q4"]["different"] == {}


def test_drift_and_native_failure_are_reported_with_both_outcomes(desktop, runner, monkeypatch):
    executable, capture, reference = desktop
    original_prompt = turn_cost.prompt
    first = "N01.1"
    first_text = turn_cost.turns()[first]

    def changed_prompt(template, text, history):
        result = original_prompt(template, text, history)
        return result + " changed" if text == first_text else result

    monkeypatch.setattr(turn_cost, "prompt", changed_prompt)
    runner.first_response = {
        "finish": "timeout",
        "error": "timeout",
        "output": "",
        "input_tokens": 0,
        "output_tokens": 0,
        "ttft_ms": None,
        "last_token_ms": None,
    }
    q4 = turn_cost.measure(executable, capture.parent)["q4"]
    assert q4["different"] == {first: list(turn_cost.COMPARABLE)}
    assert q4["turns"][0]["native"]["error"] == "timeout"
    assert q4["turns"][0]["r7_error"] == "tiempo_agotado"
    assert q4["turns"][0]["original"]["output"] == reference[first]["output"]
    assert q4["time"]["total_ms"]["n"] == 20
    assert q4["time"]["direct"]["ttft_ms"]["n"] == 19


@pytest.mark.parametrize(
    ("change", "problem"),
    [
        ({"elapsed_ms": None}, "inconsistent timing"),
        ({"wall_ms": 12}, "inconsistent timing"),
        ({"ttft_ms": None, "last_token_ms": None}, "inconsistent token timing"),
        ({"ttft_ms": 8, "last_token_ms": 7}, "inconsistent token timing"),
        ({"last_token_ms": 40}, "inconsistent token timing"),
    ],
)
def test_rejects_missing_or_impossible_times_with_visible_output(desktop, runner, change, problem):
    executable, capture, _ = desktop
    runner.first_response = change
    with pytest.raises(ValueError, match=f"{problem}: N01.1"):
        turn_cost.measure(executable, capture.parent)
    assert runner.closed


def test_original_prompt_drift_fails_before_starting_runner(desktop, runner):
    executable, capture, _ = desktop
    records = read_lines(capture)
    row = next(row for row in records if row.get("id") == "N01.1")
    row["input_sha256"] = "0" * 64
    capture.write_text("".join(encoded(row) + "\n" for row in records), encoding="utf-8")
    with pytest.raises(ValueError, match="original desktop prompt differs for N01.1"):
        turn_cost.measure(executable, capture.parent)
    assert runner.launches == 0


def test_catalog_changed_after_verification_fails_before_starting_runner(
    desktop, runner, monkeypatch
):
    executable, capture, _ = desktop
    catalog = ROOT.parent / "asistente-piloto" / "fichas.json"
    original_read_bytes = Path.read_bytes

    def changed_catalog(path):
        data = original_read_bytes(path)
        return data + b" " if path == catalog else data

    monkeypatch.setattr(Path, "read_bytes", changed_catalog)
    with pytest.raises(ValueError, match="preloaded catalogue differs"):
        turn_cost.measure(executable, capture.parent)
    assert runner.launches == 0


@pytest.mark.parametrize(("failure", "attempts"), [("request", 1), ("exit", 20)])
def test_cli_closes_failed_runner_without_publishing_a_report(
    desktop, runner, monkeypatch, failure, attempts
):
    executable, capture, _ = desktop
    output = capture.parent / "report.json"
    args = ["turn_cost", "--runner", str(executable), "--raw", str(capture.parent)]
    monkeypatch.setattr(turn_cost.sys, "argv", [*args, "--out", str(output)])
    runner.failure = failure
    with pytest.raises(RunnerError, match=f"failed on {failure}"):
        turn_cost.main()
    assert runner.closed and len(runner.requests) == attempts
    assert not output.exists()
