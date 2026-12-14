from collections import Counter

import pytest

from experiments.g6 import bank
from experiments.g6_hf import intake

from . import intake_study as study
from .test_vulkan_activity import artifact, at


def _data(records):
    return "".join(bank.encoded(r) + "\n" for r in records).encode("utf8")


def _note(i, facts=(), *, group=1, agreed=True, status="scorable"):
    return {
        "id": f"T{i:03}",
        "field": "edad_anos",
        "group": group,
        "agreed": agreed,
        "status": status,
        "facts": list(facts),
    }


def _arms(*mentions):
    facts = Counter(("edad_anos", subject, "afirma") for subject in mentions)
    return {
        label: facts.copy()
        for label in ("rules", "raw", "admitted", "rules_memory", "combined_memory")
    }


def test_reconstructs_only_client_messages_without_opening_session_labels(tmp_path, monkeypatch):
    def turn(speaker, text):
        return {"time": "01:30", "speaker": speaker, "text": text}

    record = {
        "id": "synthetic",
        "group": "single",
        "transcript": [
            turn("WORKER", "¿Edad?"),
            turn("CLIENT", "Son dos años de viaje."),
            turn("CLIENT", "No me acuerdo."),
            turn("CLIENT", "Levanté la CABEZA."),
        ],
    }
    source = tmp_path / intake.INPUTS
    source.write_bytes(_data([record]))
    monkeypatch.setattr(intake, "SESSION_COUNT", 1)
    monkeypatch.setitem(intake.FROZEN_SHA256, intake.INPUTS, bank.file_digest(source))
    wanted = [
        {"id": "T001", "text": "Son dos años de viaje."},
        {"id": "T002", "text": "Levanté la CABEZA."},
    ]
    monkeypatch.setattr(study, "PROBE", bank.digest(_data(wanted)))
    assert study.select(tmp_path) == (wanted, {"T001": (1, "edad_anos"), "T002": (1, "cefalea")})


def test_separates_unanimous_cases_from_arbitration_and_dependent_turns(tmp_path, monkeypatch):
    records = [
        _note(1),
        _note(2, [["otra_persona", "afirma"]], agreed=False),
        _note(3, status="context"),
    ]
    path = tmp_path / "target.jsonl"
    path.write_bytes(_data(records))
    monkeypatch.setattr(study, "TARGETS", bank.file_digest(path))
    source = {item["id"]: (1, "edad_anos") for item in records}
    targets = study._targets(path, source)
    forecasts = {k: _arms("yo") for k in targets}
    first = study._summary(targets, forecasts, include_resolved=False)["edad_anos"]
    second = study._summary(targets, forecasts, include_resolved=True)["edad_anos"]
    assert first["raw"]["cases"] == first["raw"]["spurious_turns"] == 1
    assert second["raw"]["cases"] == second["raw"]["fp"] == 2
    assert second["raw"]["fn"] == second["raw"]["wrong_self"] == 1
    assert second["combined_memory"]["fn"] == 0
    assert second["combined_memory"]["spurious_turns"] == 2
    assert second["combined_memory"]["groups_with_spurious"] == 1
    with pytest.raises(ValueError, match="group"):
        study._targets(path, {**source, "T003": (2, "edad_anos")})
    path.write_bytes(_data(records[::-1]))
    with pytest.raises(ValueError, match="annotation"):
        study._targets(path, source)


def test_failures_are_not_true_negatives_and_duplicates_are_not_extra_hits():
    targets = [_note(1), _note(2, [["yo", "afirma"]]), _note(3), _note(4)]
    proposals = {
        "T001": {"raw": None},
        "T002": _arms("yo", "yo"),
        "T003": {"raw": Counter({("cefalea", "yo", "afirma"): 1})},
        "T004": _arms(),
    }
    observed = study._measure(targets, proposals, "raw")
    assert observed["cases"] == 4 and observed["empty_reference"] == 3
    assert observed["exact"] == observed["empty_prediction"] == 2
    assert observed["failures"] == 1
    assert observed["tp"] == observed["fp"] == 1 and observed["fn"] == 0
    assert observed["spurious_turns"] == 0


@pytest.mark.parametrize("polarity", ["afirma", "incierto"])
def test_own_attribution_even_if_uncertain_is_an_error_before_memory(polarity):
    targets = [_note(1, [["otra_persona", "incierto"]])]
    prediction = Counter({("edad_anos", "yo", polarity): 1})
    forecasts = {"T001": dict.fromkeys(("raw", "combined_memory"), prediction)}
    seen = study._measure(targets, forecasts, "raw")
    retained = study._measure(targets, forecasts, "combined_memory")
    assert seen["wrong_self"] == seen["fp"] == seen["fn"] == 1
    assert retained["wrong_self"] == retained["fp"] == int(polarity == "afirma")


def test_monitor_evidence_ends_at_response_and_binds_selected_samples(tmp_path):
    _, _, execution, _, monitor = artifact(tmp_path)
    with pytest.raises(ValueError, match="positive compute"):
        study._activity(execution, monitor, at(1.5))
    measured = study._activity(execution, monitor, at(2.5))
    assert measured["positive_compute_samples"] == 1
    assert measured["last_response_utc"] == at(2.5)
    counters = monitor / "counters.csv"
    before = counters.read_bytes()
    counters.write_bytes(before.replace(b"_total,97,", b"_total,96,"))
    current = study._activity(execution, monitor, at(2.5))
    assert current["monitor_rows_sha256"] != measured["monitor_rows_sha256"]


def test_failed_second_capture_prevents_opening_new_annotations(tmp_path, monkeypatch):
    sample = {"id": "T001", "text": "Es el año del viaje."}
    monkeypatch.setattr(study, "select", lambda _: ([sample], {"T001": (1, "edad_anos")}))
    monkeypatch.setattr(study, "_control_source", lambda: "a" * 64)
    monkeypatch.setattr(study, "_activity", lambda *_: {})
    monkeypatch.setattr(study, "_predictions", lambda *_: {"T001": _arms()})
    monkeypatch.setattr(study, "_targets", lambda *_: pytest.fail("early target access"))

    def checked(name, *_):
        if name == "bolt":
            raise ValueError("rejected second capture")
        return {"execution": {}}, [sample], [{"completed_utc": at(2.5)}]

    monkeypatch.setattr(study.intake_probe, "checked", checked)
    with pytest.raises(ValueError, match="rejected second"):
        study.evaluate(tmp_path, tmp_path, tmp_path, {"qwen3-06b-q4": "x", "bolt": "y"})
