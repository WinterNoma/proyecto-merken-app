from io import BytesIO, StringIO
from queue import Queue

import pytest

from experiments.g6 import guest
from experiments.g6.bank import ROOT, decode, encoded, models
from experiments.g6.mobile import (
    BASELINE_BINARY,
    DEVICE,
    NAME,
    compare,
    completion,
    messages,
    registered,
)
from experiments.g6.native import open_records
from experiments.g6.variants import materialize

RAW = ROOT / "results/raw"


@pytest.fixture
def registry(tmp_path):
    table = {
        "g6-runner": BASELINE_BINARY,
        "g6-compact": "a" * 64,
        "g6-single": "b" * 64,
        "g6-dual": "c" * 64,
        "libc++_shared.so": "0" * 64,
    }
    path = tmp_path / "registry.json"
    path.write_text(encoded(table), encoding="utf-8")
    return path


def _packet(*records):
    return "".join(encoded(row) + "\n" for row in [*records, completion(list(records))])


def _fixture():
    _, desktop = open_records(RAW, NAME)
    by_id = {r["id"]: r for r in desktop}
    engine = {
        **DEVICE,
        "ready": True,
        "sha256": models()[NAME]["sha256"],
        "runner": BASELINE_BINARY,
        "cpp": "0" * 64,
    }
    ram = {"VmRSS": 8192, "VmHWM": 12288}
    return engine, [dict(by_id[key], guest_kib=ram.copy()) for key in messages()]


def test_paired_reports_keep_timeouts_and_only_accept_the_same_twenty_prompts(tmp_path, registry):
    engine, rows = _fixture()
    path = tmp_path / "android.jsonl"

    def result():
        packet = _packet(engine, *rows)
        path.write_text(packet, encoding="utf-8")
        return compare(RAW, path, registry)

    assert result()["different"] == {}
    rows[0].update(finish="timeout", error="timeout")
    measured = result()
    assert measured["paired"] == 20
    assert measured["different"] == {"N01.1": ["finish", "error"]}
    assert measured["android"]["time"]["errors"] == {"timeout": 1}
    rows[1]["input_sha256"] = rows[0]["input_sha256"]
    with pytest.raises(ValueError, match="prompt differs"):
        result()
    rows.pop()
    with pytest.raises(ValueError, match="reordered"):
        result()


def test_replay_rejects_mismatched_guest_or_missing_peak_memory(tmp_path, registry):
    engine, rows = _fixture()
    path = tmp_path / "android.jsonl"
    for data, problem in [
        (dict(engine, airplane=False), "environment"),
        (dict(engine, sha256="0" * 64), "weights"),
        (dict(engine, variant="g6-dual"), "variant"),
        (engine, "memory"),
    ]:
        if data is engine:
            rows[2]["guest_kib"].pop("VmHWM")
        path.write_text(_packet(data, *rows), encoding="utf-8")
        with pytest.raises(ValueError, match=problem):
            compare(RAW, path, registry)


def test_variant_copies_preserve_the_original_budget_and_refuse_checkout_or_overwrite(tmp_path):
    with pytest.raises(ValueError, match="outside"):
        materialize(ROOT, "single")
    directory = materialize(tmp_path, "compact")
    with pytest.raises(FileExistsError):
        materialize(tmp_path, "compact")
    info = decode((directory / "variant.json").read_text(encoding="utf-8"))
    assert (info["threads"], info["context"]) == (1, 2048)
    source = (ROOT / "runner/src/generation.rs").read_text(encoding="utf-8")
    altered = (directory / "src/generation.rs").read_text(encoding="utf-8")
    changes = [
        (a, b) for a, b in zip(source.splitlines(), altered.splitlines(), strict=True) if a != b
    ]
    assert len(changes) == 2
    assert any("2048;" in new for _, new in changes)
    assert any("= 1;" in new for _, new in changes)


def test_guest_checks_identity_and_offline_status_before_launch(monkeypatch):
    def network(*args):
        if args[0] == "emu":
            return "PulsysLocal37\nOK"
        if "dumpsys" in args:
            return "Active default network: 101"
        return "1"

    monkeypatch.setattr(guest, "adb", lambda *_: "Unrelated")
    with pytest.raises(ValueError, match="unexpected AVD"):
        guest.guest_info()
    monkeypatch.setattr(guest, "adb", network)
    with pytest.raises(ValueError, match="default network"):
        guest.guest_info()


def test_guest_aborts_on_misaligned_or_unterminated_native_response(monkeypatch):
    monkeypatch.setattr(guest, "memory", lambda pid: {"VmHWM": 100, "VmRSS": 80})
    monkeypatch.setattr(guest, "messages", lambda: {"one": "Hola"})
    for tail, problem in [(b'{"id":"wrong"}\n', "misaligned"), (b'{"id":"one"}', "invalid native")]:
        lines = Queue(maxsize=8)
        guest._drain(BytesIO(b'12\n{"ready":true}\n' + tail), lines)
        with pytest.raises(ValueError, match=problem):
            guest._measure(BytesIO(), lines, 0, {}, StringIO())


def test_renaming_a_compact_copy_cannot_turn_it_into_a_dual_build(registry):
    assert registered(registry, "g6-compact", "a" * 64, "0" * 64)["threads"] == 1
    with pytest.raises(ValueError, match="variant"):
        registered(registry, "g6-dual", "a" * 64, "0" * 64)


def test_missing_wall_or_implausible_ttft_must_not_drop_a_pair(tmp_path, registry):
    engine, rows = _fixture()
    path = tmp_path / "times.jsonl"

    def result():
        path.write_text(_packet(engine, *rows), encoding="utf-8")
        return compare(RAW, path, registry)["android"]["time"]

    original = rows[0]
    for change in ({"wall_ms": None}, {"wall_ms": 1}, {"ttft_ms": original["elapsed_ms"] + 1}):
        rows[0] = dict(original, **change)
        with pytest.raises(ValueError, match="timing"):
            result()
    rows[0] = dict(
        original,
        finish="timeout",
        error="timeout",
        output="",
        output_tokens=0,
        ttft_ms=None,
        last_token_ms=None,
    )
    timings = result()
    assert timings["wall_ms"]["n"] == 20 and timings["ttft_ms"]["n"] == 19


def test_guest_rejects_concurrent_ownership_and_detects_remaining_processes(tmp_path, monkeypatch):
    monkeypatch.setattr(guest, "gettempdir", lambda: str(tmp_path))
    with guest._exclusive_avd(), pytest.raises(RuntimeError, match="already in progress"):
        with guest._exclusive_avd():
            pytest.fail("duplicate ownership")
    with guest._exclusive_avd():
        monkeypatch.setattr(guest, "adb", lambda *_: "NAME\ninit\ng6-compact")
        with pytest.raises(RuntimeError, match="still running"):
            guest._require_idle()


def test_registry_does_not_certify_an_aborted_capture_even_after_twenty_rows(
    tmp_path, registry, monkeypatch
):
    engine, rows = _fixture()
    output = tmp_path / "partial.jsonl"
    checks = []

    def capture(executable, path, metadata):
        path.write_text("".join(encoded(r) + "\n" for r in [metadata, *rows]), encoding="utf-8")
        raise RuntimeError("emulator process failed")

    monkeypatch.setattr(guest, "gettempdir", lambda: str(tmp_path))
    monkeypatch.setattr(guest, "_require_idle", lambda: checks.append("idle"))
    monkeypatch.setattr(guest, "verify_device", lambda *_: engine)
    monkeypatch.setattr(guest, "_capture", capture)
    with pytest.raises(RuntimeError, match="emulator process failed"):
        guest.run_guest(tmp_path / "g6-runner", tmp_path / "lib", output, registry)
    assert checks == ["idle", "idle"]
    with pytest.raises(ValueError, match="incomplete process"):
        compare(RAW, output, registry)
