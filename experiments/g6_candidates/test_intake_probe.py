from contextlib import contextmanager
from pathlib import Path
from types import SimpleNamespace

import pytest

from experiments.g6 import bank, prompts

from . import chats, intake_probe, protocol, vulkan

GPU_LOG = (
    f"G6 Vulkan0 {vulkan.DEVICE}\n"
    "load_tensors: offloaded 4/4 layers to GPU\n"
    "load_tensors: Vulkan0 model buffer size = 23.00 MiB\n"
    r"local startup C:\fixture\private.gguf" + "\n"
)


def _save(path, rows):
    data = "".join(bank.encoded(row) + "\n" for row in rows).encode("utf8")
    path.write_bytes(data)
    return bank.digest(data)


@pytest.fixture
def setup(tmp_path, monkeypatch):
    samples = [
        {"id": "T001", "text": "Mi cuaderno es azul."},
        {"id": "T002", "text": "Lo guardé en el armario."},
    ]
    inputs = tmp_path / "probe.jsonl"
    raw = tmp_path / "capture.jsonl"
    storage = tmp_path / "storage"
    storage.mkdir()
    engine = tmp_path / "engine"
    engine.mkdir()
    runner = engine / vulkan.EXECUTABLE
    runner.write_bytes(b"procedural mock")
    input_sha = _save(inputs, samples)
    monkeypatch.setattr(intake_probe, "INPUT_SHA256", input_sha)
    monkeypatch.setattr(intake_probe, "SIZE", len(samples))
    calls = []
    processes = []
    runtime_checks = []
    state = SimpleNamespace(ns=1_000_000, exit_code=0)

    def clock():
        state.ns += 15_000_000
        return state.ns

    fake_time = SimpleNamespace(
        get_clock_info=lambda _: SimpleNamespace(implementation=intake_probe.CLOCK),
        monotonic_ns=clock,
        perf_counter=lambda: clock() / 1e9,
    )
    monkeypatch.setattr(intake_probe, "time", fake_time)
    monkeypatch.setattr(vulkan, "time", fake_time)
    monkeypatch.setattr(vulkan, "verify_engine", runtime_checks.append)

    def answer(request):
        calls.append(request)
        return {
            "id": request["id"],
            "output": '{"hechos":[],"intencion":[]}',
            "finish": "eog",
            "error": None,
            "input_tokens": 61,
            "output_tokens": 12,
            "first_sample_ms": 2,
            "last_sample_ms": 8,
            "ttft_ms": 4,
            "last_token_ms": 8,
            "elapsed_ms": 10,
            "wall_ms": 11,
            "peak_rss_bytes": 4096,
            "peak_rss_reason": None,
        }

    @contextmanager
    def mock_runner(executable, mode, *, model, exports, timeout_s):
        assert executable == runner and mode == "extract" and exports == storage
        assert timeout_s == 180
        grammar = intake_probe.vulkan.os.environ["PULSYS_G6_GRAMMAR"]
        assert grammar == str(vulkan.GRAMMAR)
        processes.append(model)
        yield SimpleNamespace(
            _process=SimpleNamespace(pid=4321),
            receipt=lambda: GPU_LOG,
            ready={
                "ready": True,
                "verify_ms": 2,
                "load_ms": 10,
                "grammar_sha256": bank.file_digest(vulkan.GRAMMAR),
            },
            request=answer,
        )
        assert "closed" not in raw.read_text(encoding="utf8")
        if state.exit_code:
            raise RuntimeError("synthetic close failure")

    monkeypatch.setattr(intake_probe.vulkan_runner, "VulkanRunner", mock_runner)
    monkeypatch.setenv("PULSYS_G6_GRAMMAR", "previous")
    return SimpleNamespace(
        samples=samples,
        inputs=inputs,
        raw=raw,
        runner=runner,
        storage=storage,
        calls=calls,
        processes=processes,
        verified=runtime_checks,
        state=state,
    )


def _capture(d, name=intake_probe.NAMES[0]):
    intake_probe.capture(name, d.storage, d.runner, d.inputs, d.raw)
    return bank.file_digest(d.raw)


@pytest.mark.parametrize("name", intake_probe.NAMES)
def test_single_model_capture_and_private_summary(setup, name, capsys, monkeypatch):
    def unexpected_reads(*args, **kwargs):
        pytest.fail("the intake probe must only read the sealed interventions")

    monkeypatch.setattr(protocol, "samples", unexpected_reads)
    monkeypatch.setattr(bank, "labels", unexpected_reads)
    monkeypatch.setattr(bank, "episodes", unexpected_reads)
    digest = _capture(setup, name)
    summary, samples, rows = intake_probe.checked(name, setup.inputs, setup.raw, digest)
    assert set(summary) == {"spec", "execution", "capture_sha256", "time"}
    assert samples == setup.samples
    assert setup.verified == [setup.runner]
    if name == "bolt":
        assert setup.processes == [protocol.model_record(name)]
    else:
        model = bank.models()[name]
        assert setup.processes == [{**model, "root": "exports", "path": f"G6/{model['path']}"}]
    assert summary["spec"]["name"] == name and summary["capture_sha256"] == digest
    assert summary["time"]["attempts"] == len(samples)
    assert summary["execution"] == {
        "pid": 4321,
        "layers": 4,
        "started_utc": bank.read_lines(setup.raw)[0]["execution"]["started_utc"],
        "finished_utc": bank.read_lines(setup.raw)[-1]["finished_utc"],
        "log_sha256": bank.digest(GPU_LOG.encode("utf8")),
    }
    assert summary["execution"]["finished_utc"] > rows[-1]["completed_utc"]
    assert intake_probe.vulkan.os.environ["PULSYS_G6_GRAMMAR"] == "previous"
    for sample, request, row in zip(samples, setup.calls, rows, strict=True):
        assert sample["id"] == request["id"] == row["id"]
        expected = (
            chats.prompt(name, sample["text"])
            if name == "bolt"
            else prompts.prompt(bank.models()[name]["template"], sample["text"], ())
        )
        assert request["prompt"] == expected
        assert row["input_sha256"] == bank.digest(expected.encode("utf8"))
    console = capsys.readouterr().out
    assert console.splitlines() == [f"{name} ready 4321", f"{name} 2 / 2", f"{name} {digest}"]
    for private in ("cuaderno", "private.gguf", "offloaded 4/4", "T001"):
        assert private not in bank.encoded(summary) + console


@pytest.mark.parametrize(
    ("alter", "diagnostic"),
    (
        (lambda r: r.pop(), "incomplete intake capture"),
        (lambda r: r[-1].update(count=2.0), "incomplete intake closure"),
        (lambda r: r[1].pop("peak_rss_reason"), "unexpected intake capture fields"),
        (lambda r: r[0]["spec"].update(count=99), "candidate setup differs"),
        (lambda r: r[0]["execution"].update(pid=True), "missing GPU process identity"),
        (lambda r: r[0]["execution"].update(layers=3), "inconsistent GPU layer count"),
        (lambda r: r.reverse(), "incomplete intake closure"),
        (lambda r: r[1].update(input_sha256=r[2]["input_sha256"]), "order or input"),
        (lambda r: r[1].update(spec_sha256="0" * 64), "order or input"),
        (lambda r: r[1].update(id=r[2]["id"]), "order or input"),
        (lambda r: r[1].update(wall_ms=1000), "timestamps"),
        (lambda r: r[2].update(completed_utc=r[1]["completed_utc"]), "timestamps"),
        (
            lambda r: r[-1].update(finished_utc=r[1]["completed_utc"]),
            "closed before the last response",
        ),
    ),
)
def test_resealed_capture_must_match_runtime_requests_and_clock(setup, alter, diagnostic):
    _capture(setup)
    records = bank.read_lines(setup.raw)
    alter(records)
    digest = _save(setup.raw, records)
    with pytest.raises(ValueError, match=diagnostic):
        intake_probe.checked(intake_probe.NAMES[0], setup.inputs, setup.raw, digest)


def test_digest_coverage_and_model_are_pinned(setup, monkeypatch):
    digest = _capture(setup)
    with pytest.raises(ValueError, match="different digest"):
        intake_probe.checked(intake_probe.NAMES[0], setup.inputs, setup.raw, "0" * 64)
    with pytest.raises(ValueError, match="candidate setup differs"):
        intake_probe.checked("bolt", setup.inputs, setup.raw, digest)
    samples = _save(setup.inputs, setup.samples[::-1])
    with pytest.raises(ValueError, match="different intake input digest"):
        intake_probe.checked(intake_probe.NAMES[0], setup.inputs, setup.raw, digest)
    monkeypatch.setattr(intake_probe, "INPUT_SHA256", samples)
    with pytest.raises(ValueError, match="different intake coverage"):
        intake_probe.checked(intake_probe.NAMES[0], setup.inputs, setup.raw, digest)


def test_destination_is_external_and_exclusive(setup):
    name = intake_probe.NAMES[0]
    with pytest.raises(ValueError, match="outside Git"):
        intake_probe.capture(name, setup.storage, setup.runner, setup.inputs, Path("capture.jsonl"))
    with pytest.raises(ValueError, match="separate from inputs"):
        intake_probe.capture(name, setup.storage, setup.runner, setup.inputs, setup.inputs)
    before = _capture(setup)
    with pytest.raises(FileExistsError):
        _capture(setup)
    assert bank.file_digest(setup.raw) == before
    assert len(setup.processes) == 1


def test_exit_failure_leaves_an_unsealed_partial_capture(setup):
    setup.state.exit_code = 1
    with pytest.raises(RuntimeError, match="synthetic close failure"):
        _capture(setup)
    with pytest.raises(ValueError, match="incomplete intake capture"):
        intake_probe.checked(
            intake_probe.NAMES[0], setup.inputs, setup.raw, bank.file_digest(setup.raw)
        )
