from collections import Counter
from pathlib import Path

import pytest

from experiments.g6 import bank
from experiments.g6_hf import capture, pair_scores, score

from . import acquire, confirmed, protocol, trace

AFFIRM = ("fiebre", "yo", "afirma")
DENY = ("fiebre", "yo", "niega")
OTHER = ("fiebre", "otra_persona", "afirma")
OTHER_DENY = ("fiebre", "otra_persona", "niega")
OTHER_UNCERTAIN = ("fiebre", "otra_persona", "incierto")
UNUSED = Path("unused")
TEMPLATE = "qwen3_sin_thinking"


def _case(*facts, text="invented"):
    return pair_scores.Case(text, tuple(pair_scores.Reference(key, 0, 1) for key in facts))


def _observation(*facts, action=None, slots=0):
    return confirmed.Observation(Counter(facts), action, slots)


def test_attribution_uses_two_eligible_cohorts_and_paired_changes():
    cases = {
        "appears": _case(OTHER),
        "persists": _case(OTHER_DENY),
        "disappears": _case(OTHER, DENY),
        "unrelated": _case(OTHER_UNCERTAIN),
        "own": _case(AFFIRM, ("fiebre", "yo", "incierto")),
    }
    rules = {
        "appears": _observation(action="resumen"),
        "persists": _observation(DENY, action="resumen"),
        "disappears": _observation(AFFIRM, action="resumen"),
        "unrelated": _observation(slots=2),
        "own": _observation(AFFIRM),
    }
    combined = {
        "appears": _observation(AFFIRM, AFFIRM, action="borrador"),
        "persists": rules["persists"],
        "disappears": _observation(DENY, slots=1),
        "unrelated": _observation(("nausea", "yo", "afirma")),
        "own": rules["own"],
    }

    result = confirmed._compare(cases, rules, combined)
    assert result["expected_confirmed_facts"] == 2
    control = result["rules"]
    assert control["overall"] == dict(cases=5, tp=1, fp=2, fn=1, exact=3, empty_memory=2)
    assert control["dialogue_contradictions"] == {"turns": 1, "slots": 2}
    attribution = control["attribution"]
    assert attribution["third_party_affirmation"]["resumen_with_text"] == 2
    assert attribution["third_party_affirmation"]["resumen_with_text_on_error"] == 1
    hybrid = result["combined"]
    assert hybrid["overall"] == dict(cases=5, tp=2, fp=4, fn=0, exact=2, empty_memory=0)
    assert hybrid["dialogue_contradictions"] == {"turns": 1, "slots": 1}
    attribution = hybrid["attribution"]
    assert attribution["third_party_affirmation"]["eligible_turns"] == 2
    assert attribution["third_party_affirmation"]["erroneous_facts"] == 2
    assert attribution["third_party_only"] == {
        "eligible_turns": 3,
        "erroneous_turns": 2,
        "erroneous_facts": 3,
        "resumen_with_text": 1,
        "resumen_with_text_on_error": 1,
        "borrador_with_text": 1,
        "borrador_with_text_on_error": 1,
    }
    changes = result["attribution_changes"]
    assert changes["third_party_affirmation"] == dict(
        appeared=1, persisted=0, disappeared=1, disappeared_by_field=_recovery(recovered=1)
    )
    assert changes["third_party_only"] == dict(
        appeared=1, persisted=1, disappeared=0, disappeared_by_field=_recovery()
    )


def _recovery(*, recovered=0, missing=0, correctly_empty=0, incorrect=0):
    return dict(
        expected_own_polarity_recovered=recovered,
        expected_own_unconfirmed=missing,
        no_own_expected_or_confirmed=correctly_empty,
        other_incorrect_own_polarity=incorrect,
    )


def test_disappearing_wrong_affirmation_pairs_the_recovery_to_the_same_turn_and_field():
    cases = {"a": _case(OTHER, DENY), "b": _case(OTHER, DENY)}
    rules = {"a": _observation(AFFIRM), "b": _observation()}
    fixed_same_turn = {"a": _observation(DENY), "b": _observation()}
    fixed_other_turn = {"a": _observation(), "b": _observation(DENY)}
    same = confirmed._compare(cases, rules, fixed_same_turn)
    other = confirmed._compare(cases, rules, fixed_other_turn)
    assert same["combined"] == other["combined"]
    assert same["attribution_changes"]["third_party_affirmation"][
        "disappeared_by_field"
    ] == _recovery(recovered=1)
    assert other["attribution_changes"]["third_party_affirmation"][
        "disappeared_by_field"
    ] == _recovery(missing=1)


def test_disappearing_error_distinguishes_empty_memory_and_a_new_wrong_polarity():
    cases = {"empty": _case(OTHER), "opposite": _case(OTHER)}
    rules = dict.fromkeys(cases, _observation(AFFIRM))
    combined = {"empty": _observation(), "opposite": _observation(DENY)}
    changes = confirmed._compare(cases, rules, combined)["attribution_changes"]
    assert changes["third_party_affirmation"]["disappeared_by_field"] == _recovery(
        correctly_empty=1, incorrect=1
    )
    assert changes["third_party_only"]["disappeared_by_field"] == _recovery(correctly_empty=1)


def _response(request):
    return dict(
        id=request["id"],
        input_sha256=protocol.fingerprint(request),
        output=bank.encoded({"hechos": [], "intencion": []}),
        finish="eog",
        input_tokens=30,
        output_tokens=10,
        elapsed_ms=5,
        wall_ms=6,
        ttft_ms=2,
        last_token_ms=4,
        peak_rss_bytes=4096,
    )


@pytest.mark.parametrize(
    "name,engine", [(capture.CANDIDATES[0], acquire.FROZEN), ("lfm3", acquire.EXTENDED)]
)
def test_blind_replay_detects_attribution_error_of_frozen_r7(monkeypatch, name, engine):
    own_nausea = ("nausea", "yo", "afirma")
    others_nausea = ("nausea", "otra_persona", "afirma")
    samples = [
        {"id": "synthetic-first", "text": "No tengo fiebre."},
        {"id": "synthetic-second", "text": "A mi vecina del quinto le han vuelto las náuseas."},
        {"id": "synthetic-third", "text": "La libreta azul está sobre la mesa."},
    ]
    rows = [_response(request) for request in capture.requests(samples, TEMPLATE)]
    rows[0].update(
        finish="timeout",
        error="timeout",
        output="",
        output_tokens=0,
        elapsed_ms=90_000,
        wall_ms=90_001,
        ttft_ms=None,
        last_token_ms=None,
    )
    header = {"spec": {"template": TEMPLATE, "machine": "keep-local"}}
    if name in capture.CANDIDATES:
        monkeypatch.setattr(score, "_read_capture", lambda *_: (header, rows))
        monkeypatch.setattr(capture, "inputs", lambda _: samples)
    else:
        monkeypatch.setattr(trace, "checked", lambda *_: (header, samples, [], rows))
    monkeypatch.setattr(confirmed, "_control_source", lambda: "fixture-host")
    observed = []
    original = confirmed._observe

    def spy(source, row=None):
        state = original(source, row)
        observed.append((source["id"], state.facts))
        return state

    def targets(folder):
        assert folder == UNUSED
        replay = [
            (samples[0]["id"], Counter([DENY])),
            (samples[1]["id"], Counter([own_nausea])),
            (samples[2]["id"], Counter()),
        ]
        assert observed == replay * 2
        return {
            samples[0]["id"]: _case(DENY, text=samples[0]["text"]),
            samples[1]["id"]: _case(others_nausea, text=samples[1]["text"]),
            samples[2]["id"]: _case(text=samples[2]["text"]),
        }, []

    monkeypatch.setattr(confirmed, "_observe", spy)
    monkeypatch.setattr(pair_scores, "_bank", targets)
    result = confirmed.evaluate(name, engine, UNUSED, UNUSED, "fixture-capture")
    assert result["rules"] == result["combined"]
    assert result["rules"]["overall"]["exact"] == 2
    assert result["rules"]["attribution"]["third_party_only"]["erroneous_turns"] == 1
    assert result["capture_sha256"] == "fixture-capture"
    assert result["sources_sha256"] == "fixture-host"
    public = bank.encoded(result)
    assert "synthetic-" not in public and "fiebre" not in public and "keep-local" not in public


@pytest.mark.parametrize(
    "changed,message",
    [
        (dict(id="P999"), "order"),
        (dict(input_sha256="another"), "order"),
        (dict(wall_ms=1), "timing"),
    ],
)
def test_reference_checks_order_prompt_and_time_without_a_capture(monkeypatch, changed, message):
    name = capture.CANDIDATES[0]
    samples = [{"id": "synthetic", "text": "Estoy cansada."}]
    [request] = capture.requests(samples, TEMPLATE)
    rows = [{**_response(request), **changed}]
    monkeypatch.setattr(capture, "inputs", lambda _: samples)
    monkeypatch.setattr(score, "_read_capture", lambda *_: ({"spec": {"template": TEMPLATE}}, rows))
    monkeypatch.setattr(confirmed, "_control_source", lambda: "fixture-host")
    monkeypatch.setattr(pair_scores, "_bank", lambda _: pytest.fail("read annotations early"))
    with pytest.raises(ValueError, match=message):
        confirmed.evaluate(name, acquire.FROZEN, UNUSED, UNUSED, "fixture-capture")


@pytest.mark.parametrize(
    "name,engine",
    [
        ("nuextract2", acquire.EXTENDED),
        ("tde", acquire.CPU),
        ("gliner", acquire.CPU),
        (capture.CANDIDATES[0], acquire.EXTENDED),
        ("lfm3", acquire.FROZEN),
    ],
)
def test_incompatible_models_rejected_before_reading_the_host(monkeypatch, name, engine):
    monkeypatch.setattr(confirmed, "_control_source", lambda: pytest.fail("read host early"))
    with pytest.raises(ValueError, match="incompatible"):
        confirmed.evaluate(name, engine, UNUSED, UNUSED, "fixture-capture")


def test_historical_host_digest_is_required_before_opening_a_capture(monkeypatch):
    monkeypatch.setattr(bank, "verify_files", lambda *_: "unexpected-host")
    monkeypatch.setattr(score, "_read_capture", lambda *_: pytest.fail("read capture early"))
    with pytest.raises(ValueError, match="historical host differs"):
        confirmed.evaluate(capture.CANDIDATES[0], acquire.FROZEN, UNUSED, UNUSED, "fixture-capture")
