from pathlib import Path
from types import SimpleNamespace

import pytest

from experiments.g6 import bank
from experiments.g6_hf import capture, pair_scores

from . import protocol, vulkan, vulkan_score

NAME = "qwen3-06b"
GPU_LOG = (
    "G6 Vulkan0 AMD Radeon RX 9070 XT\n"
    "load_tensors: offloaded 4/4 layers to GPU\n"
    "load_tensors: Vulkan0 model buffer size =   23.00 MiB\n"
    "llama_kv_cache: Vulkan0 KV buffer size = 7.00 MiB\n"
    "llama_context: Vulkan0 compute buffer size = 10.00 MiB\n"
)
STARTED = "2026-12-14T10:00:00+00:00"
COMPLETED = ("2026-12-14T10:00:01+00:00", "2026-12-14T10:00:02+00:00")


def _save(path, rows):
    content = "".join(bank.encoded(row) + "\n" for row in rows).encode("utf8")
    path.write_bytes(content)
    return bank.digest(content)


def _label(source, pattern, spans):
    notes = []
    for subject, polarity, evidence in spans:
        start = source["text"].index(evidence)
        notes.append(
            {
                "field": "fiebre",
                "subject": subject,
                "polarity": polarity,
                "evidence": evidence,
                "start": start,
                "end": start + len(evidence),
            }
        )
    return {"id": source["id"], "term": "fiebre", "pattern": pattern, "facts": notes}


@pytest.fixture
def trial(tmp_path, monkeypatch):
    folder = tmp_path / "synthetic"
    folder.mkdir()
    label_path = folder / pair_scores.LABELS
    samples = [
        {"id": "HF-a00000000001", "text": "Tengo fiebre. Mi cuaderno violeta está en el armario."},
        {"id": "HF-a00000000002", "text": "No tengo fiebre, mi compañera tiene fiebre."},
    ]
    labels = [
        _label(samples[0], 1, [("yo", "afirma", "Tengo fiebre")]),
        _label(
            samples[1],
            2,
            [
                ("yo", "niega", "No tengo fiebre"),
                ("otra_persona", "afirma", "mi compañera tiene fiebre"),
            ],
        ),
    ]
    inputs_sha = _save(folder / capture.INPUTS, samples)
    labels_sha = _save(label_path, labels)
    monkeypatch.setattr(capture, "SIZE", len(samples))
    monkeypatch.setattr(capture, "INPUT_SHA256", inputs_sha)
    monkeypatch.setitem(pair_scores.FROZEN_SHA256, pair_scores.INPUTS, inputs_sha)
    monkeypatch.setitem(pair_scores.FROZEN_SHA256, pair_scores.LABELS, labels_sha)
    monkeypatch.setattr(pair_scores, "PATTERNS", (pair_scores.PATTERNS[0], pair_scores.PATTERNS[7]))
    monkeypatch.setattr(pair_scores, "REVERSALS", ())

    label_reads = []
    open_file = Path.open

    def observe_reads(path, *args, **kwargs):
        if path == label_path:
            label_reads.append(path)
        return open_file(path, *args, **kwargs)

    monkeypatch.setattr(Path, "open", observe_reads)
    missing = {
        "campo": "fiebre",
        "valor": "presente",
        "polaridad": "afirma",
        "sujeto": "yo",
        "tipo": "nuevo",
        "cita": "",
    }
    outputs = ({"hechos": [missing], "intencion": []}, {"hechos": None, "intencion": []})
    spec = vulkan.specification(NAME)
    spec_sha = bank.digest(bank.encoded(spec).encode("utf8"))
    requests = protocol.payloads(NAME, samples, folder)
    rows = [
        {
            "id": request["id"],
            "input_sha256": protocol.fingerprint(request),
            "spec_sha256": spec_sha,
            "completed_utc": completed,
            "output": bank.encoded(output),
            "finish": "eog",
            "error": None,
            "input_tokens": 40,
            "output_tokens": 12,
            "peak_rss_bytes": 4096,
            "peak_rss_reason": None,
            "first_sample_ms": 2,
            "last_sample_ms": 8,
            "ttft_ms": 3,
            "last_token_ms": 8,
            "elapsed_ms": 10,
            "wall_ms": 11,
        }
        for request, completed, output in zip(requests, COMPLETED, outputs, strict=True)
    ]
    header = {
        "spec": spec,
        "start": {
            "ready": True,
            "process_ready_ms": 50,
            "verify_ms": 2,
            "load_ms": 10,
            "grammar_sha256": spec["grammar"],
        },
        "execution": {"pid": 1234, "layers": 4, "log": GPU_LOG, "started_utc": STARTED},
    }
    activity_calls = []

    def verify(name, digest, execution, intervals, monitor):
        assert label_reads == []
        activity_calls.append((name, digest, execution, intervals, monitor))
        return {"capture_sha256": digest, "positive_compute_samples": 2}

    monkeypatch.setattr(vulkan_score.vulkan_activity, "verify", verify)
    return SimpleNamespace(
        folder=folder,
        raw=tmp_path / "capture.jsonl",
        monitor=tmp_path / "monitor",
        samples=samples,
        requests=requests,
        label_reads=label_reads,
        activity_calls=activity_calls,
        records=[header, *rows, {"closed": True, "count": len(rows)}],
    )


def test_scoring_validates_without_labels_and_reports_only_aggregate_outcomes(trial):
    digest = _save(trial.raw, trial.records)
    header, samples, requests, rows = vulkan_score.checked(NAME, trial.folder, trial.raw, digest)
    assert trial.label_reads == []
    assert (samples, requests, rows) == (trial.samples, trial.requests, trial.records[1:-1])
    assert header["execution"]["log_sha256"] == bank.digest(GPU_LOG.encode("utf8"))
    assert header["execution"]["finished_utc"] == COMPLETED[-1]
    assert header["time"]["attempts"] == 2

    contrast, memory = vulkan_score.evaluate(NAME, trial.folder, trial.raw, digest, trial.monitor)
    assert trial.activity_calls == [
        (NAME, digest, header["execution"], trial.raw.with_suffix(".cpu.csv"), trial.monitor)
    ]
    assert contrast["activity"] == {"capture_sha256": digest, "positive_compute_samples": 2}
    assert trial.label_reads
    mentions = contrast["mentions"]
    assert mentions["expected_facts"] == 3
    assert mentions["raw"]["overall"] == dict(
        cases=2, tp=1, fp=0, fn=2, exact=1, abstentions=0, failures=1
    )
    assert mentions["raw"]["citations"] == dict(
        proposals=1, missing=1, absent=0, literal=0, supported=0, credited_facts=0
    )
    assert mentions["admitted"]["overall"] == dict(
        cases=2, tp=0, fp=0, fn=3, exact=0, abstentions=1, failures=1
    )
    assert mentions["raw"]["simple"]["tp"] == 1
    assert mentions["raw"]["mixed"]["failures"] == 1
    assert contrast["host"]["validation_errors"] == {"extraccion_invalida": 1}
    assert memory["cases"] == memory["expected_confirmed_facts"] == 2
    assert memory["capture_spec_sha256"] == rows[0]["spec_sha256"]
    assert contrast["capture_sha256"] == memory["capture_sha256"] == digest
    published = bank.encoded((contrast, memory))
    for private in ("P001", "HF-a00000000001", "cuaderno violeta", "mi compañera", "offloaded 4/4"):
        assert private not in published


def _reorder_requests(records):
    first, second = records[1:3]
    identifiers = ("id", "input_sha256")
    for key in identifiers:
        first[key], second[key] = second[key], first[key]


def _mix_specification(records):
    other_model = "qwen3-17b-oficial"
    models = bank.models()
    assert models[NAME]["template"] == models[other_model]["template"]
    same_prompt_spec = vulkan.specification(other_model)
    records[1]["spec_sha256"] = bank.digest(bank.encoded(same_prompt_spec).encode("utf8"))


@pytest.mark.parametrize(
    ("alter", "diagnostic"),
    (
        (lambda records: records.pop(), "incomplete GPU run"),
        (_reorder_requests, "timestamps, order or input"),
        (
            lambda records: records[1].update(input_sha256=records[2]["input_sha256"]),
            "order or input",
        ),
        (lambda records: records[2].update(completed_utc=COMPLETED[0]), "timestamps"),
        (lambda records: records[2].update(completed_utc=STARTED), "timestamps"),
        (lambda records: records[1].update(wall_ms=1800), "timestamps"),
        (_mix_specification, "order or input"),
    ),
    ids=(
        "partial-closure",
        "order",
        "wrong-prompt",
        "equal-timestamps",
        "backwards-utc",
        "wall-time-outside-recorded-window",
        "mixed-specification",
    ),
)
def test_resealed_alterations_cannot_reach_labels(trial, alter, diagnostic):
    alter(trial.records)
    changed_digest = _save(trial.raw, trial.records)

    with pytest.raises(ValueError, match=diagnostic):
        vulkan_score.evaluate(NAME, trial.folder, trial.raw, changed_digest, trial.monitor)

    assert trial.label_reads == []
    assert trial.activity_calls == []


def test_receipt_for_different_trace_cannot_reach_labels(trial):
    digest = _save(trial.raw, trial.records)
    trial.records[1]["wall_ms"] += 1
    assert _save(trial.raw, trial.records) != digest

    with pytest.raises(ValueError, match="different digest"):
        vulkan_score.evaluate(NAME, trial.folder, trial.raw, digest, trial.monitor)

    assert trial.label_reads == []
    assert trial.activity_calls == []


def test_unverified_monitor_stops_replay_and_labels(trial, monkeypatch):
    digest = _save(trial.raw, trial.records)
    verify = vulkan_score.vulkan_activity.verify

    def missing(*args):
        verify(*args)
        raise FileNotFoundError("GPU monitor receipt absent")

    def prevent_replay(*_):
        pytest.fail("replay requires the verified GPU monitor receipt")

    monkeypatch.setattr(vulkan_score.vulkan_activity, "verify", missing)
    monkeypatch.setattr(vulkan_score.score, "project_requests", prevent_replay)
    monkeypatch.setattr(vulkan_score.confirmed, "_observe", prevent_replay)
    with pytest.raises(FileNotFoundError, match="GPU monitor receipt absent"):
        vulkan_score.evaluate(NAME, trial.folder, trial.raw, digest, trial.monitor)

    assert len(trial.activity_calls) == 1
    assert trial.label_reads == []


def test_legacy_spec_requires_exact_archived_receipt(trial, tmp_path, monkeypatch):
    header = trial.records[0]
    spec = header["spec"]
    spec["protocol"] = "g6-annex-es-v1"
    spec["sources"]["vulkan.py"] = vulkan_score.INITIAL_SOURCE
    del spec["sources"]["vulkan_runner.py"]
    spec_sha = bank.digest(bank.encoded(spec).encode("utf8"))
    for row in trial.records[1:-1]:
        row["spec_sha256"] = spec_sha
    original_sha = _save(trial.raw, trial.records)
    registry = tmp_path / "sealed.json"
    registry.write_text(bank.encoded({NAME: original_sha}), encoding="utf8")
    monkeypatch.setattr(vulkan_score, "SEALED", registry)
    monkeypatch.setattr(vulkan_score, "SEALED_SHA256", bank.file_digest(registry))

    archived, *_ = vulkan_score.checked(NAME, trial.folder, trial.raw, original_sha)
    assert archived["spec"] == spec

    trial.records[1]["wall_ms"] += 1
    substituted_sha = _save(trial.raw, trial.records)
    assert substituted_sha != original_sha
    with pytest.raises(ValueError, match="candidate setup differs"):
        vulkan_score.evaluate(NAME, trial.folder, trial.raw, substituted_sha, trial.monitor)

    assert trial.label_reads == []
    assert trial.activity_calls == []
