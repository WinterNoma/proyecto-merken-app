import json

import pytest

from experiments.g6.vital_scores import score_vitals


def annotation(value=72, quote="pulso 72", *, reason=None):
    item = {"indicator": "heart_rate", "key": "bpm", "value": value, "quote": quote}
    return item if reason is None else {**item, "reason": reason}


def record(value=72, *, quote="pulso 72", field_quote="72", key="bpm", indicator="heart_rate"):
    return {
        "indicator": indicator,
        "fields": [{"key": key, "value": value, "quote": field_quote}],
        "time": {"kind": "unspecified"},
        "quote": quote,
    }


def proposal(*records, interpreter="rules"):
    return {
        "schema_version": 1,
        "interpreter": interpreter,
        "interpreter_version": "synthetic",
        "records": list(records),
        "negated": [],
        "uninterpreted": [],
    }


def rules(*records, issues=()):
    return {"id": "test", "proposal": proposal(*records), "issues": list(issues), "elapsed_us": 1}


def model(raw, accepted, *, raw_issues=(), error=None, finish="eog"):
    return {
        "id": "test",
        "output": raw if isinstance(raw, str) else json.dumps(raw),
        "finish": finish,
        "input_tokens": 100,
        "output_tokens": 100,
        "ttft_ms": 0.2,
        "elapsed_ms": 1,
        "last_token_ms": 0.99,
        "error": error,
        "proposal": accepted,
        "issues": [] if accepted is not None else None,
        "raw_issues": None if raw_issues is None else list(raw_issues),
    }


def score(text, response, *, values=(), excluded=(), mode="rules"):
    return score_vitals(
        {"test": text},
        {"test": {"id": "test", "values": list(values), "excluded": list(excluded)}},
        {"test": response},
        mode=mode,
    )


def test_duplicate_claim_cannot_reuse_one_expected_value():
    scores = score("pulso 72", rules(record(), record()), values=[annotation()])
    result = scores["accepted"]
    assert (result["tp"], result["fp"], result["fn"]) == (1, 1, 0)
    assert (result["precision"], result["recall"], result["f1"]) == (0.5, 1.0, 2 / 3)
    assert (result["literal"], result["citado"], result["exact"]) == (2, 1, 0)
    assert result["by_field"]["heart_rate.bpm"]["fp"] == 1
    assert result == scores["cases"]["test"]["accepted"]
    json.dumps(scores, allow_nan=False)


def test_duplicate_citation_cannot_consume_a_different_occurrence():
    first, second = "al despertar, pulso 72", "al mediodía, pulso 72"
    scores = score(
        f"{first}; {second}",
        rules(record(quote=first), record(quote=first)),
        values=[annotation(quote=first), annotation(quote=second)],
    )
    result = scores["raw"]
    assert (result["tp"], result["fp"], result["fn"], result["citado"]) == (1, 1, 1, 1)


def test_altered_quote_keeps_numeric_credit_but_has_no_literal_support():
    bad = record(quote="pulso de 72")
    issue = {"record": 0, "error": {"code": "invalid_value", "field": "quote", "message": "test"}}
    scores = score("pulso 72", rules(bad, issues=[issue]), values=[annotation()])
    raw, accepted = scores["raw"], scores["accepted"]
    assert (raw["tp"], raw["literal"], raw["citado"], raw["schema_valid"], raw["validated"]) == (
        1,
        0,
        0,
        1,
        0,
    )
    assert (accepted["tp"], accepted["fn"], accepted["failed"], accepted["exact"]) == (0, 1, 1, 0)


def test_equal_reading_from_other_person_does_not_satisfy_own_annotation():
    own, other = "Mi pulso 72", "El pulso 72 es de Ana"
    scores = score(
        f"{own}. {other}.",
        rules(record(quote=other), record(quote=other)),
        values=[annotation(quote=own)],
        excluded=[annotation(quote=other, reason="third_party")],
    )
    result = scores["accepted"]
    assert (result["tp"], result["fp"], result["fn"]) == (0, 2, 1)
    assert (result["literal"], result["citado"], result["third_party"]) == (2, 0, 1)


@pytest.mark.parametrize("other_value", [172, 720, 37.72])
def test_literal_fragment_of_another_number_is_not_a_citation(other_value):
    own = "Mi pulso 72"
    other = f"pulso {str(other_value).replace('.', ',')}"
    message = f"{own}. El de Ana fue {other}."
    gold = [annotation(quote="72")]
    excluded = [annotation(other_value, quote=other, reason="third_party")]
    issue = {"record": 0, "error": {"code": "invalid_value", "field": "bpm", "message": "test"}}
    raw = proposal(record(quote=other), interpreter="slm")
    accepted = proposal(record(None, quote=other, field_quote=None), interpreter="slm")
    scores = score(
        message,
        model(raw, accepted, raw_issues=[issue]),
        values=gold,
        excluded=excluded,
        mode="vitals",
    )
    assert (scores["raw"]["tp"], scores["raw"]["literal"], scores["raw"]["citado"]) == (1, 1, 0)
    assert (scores["accepted"]["tp"], scores["accepted"]["fn"]) == (0, 1)

    correct = score(message, rules(record(quote=own)), values=gold, excluded=excluded)
    assert (correct["accepted"]["tp"], correct["accepted"]["citado"]) == (1, 1)


def test_record_quote_identifies_other_person_with_altered_field_quote():
    own, other = "Mi pulso 72", "Ana tiene pulso 72"
    field = record(quote=other, field_quote="setenta y dos")
    issue = {"record": 0, "error": {"code": "invalid_value", "field": "bpm", "message": "test"}}
    result = score(
        f"{own}. {other}",
        rules(field, issues=[issue]),
        values=[annotation(quote=own)],
        excluded=[annotation(quote=other, reason="third_party")],
    )["raw"]
    assert (result["tp"], result["fp"], result["fn"], result["third_party"]) == (0, 1, 1, 1)
    assert (result["literal"], result["citado"]) == (0, 0)


@pytest.mark.parametrize("field_quote, literal", [("72", 1), ("setenta y dos", 0)])
def test_competing_equal_readings_require_evidence_of_subject(field_quote, literal):
    own, other = "Mi pulso 72", "Ana tiene pulso 72"
    message = f"{own}. {other}"
    values = [annotation(quote=own)]
    excluded = [annotation(quote=other, reason="third_party")]
    result = score(
        message,
        rules(record(quote=message, field_quote=field_quote)),
        values=values,
        excluded=excluded,
    )["raw"]
    assert (result["tp"], result["fp"], result["fn"], result["exact"], result["numeric_exact"]) == (
        0,
        1,
        1,
        0,
        0,
    )
    assert (result["literal"], result["citado"], result["third_party"]) == (literal, 0, 0)
    assert result["indeterminate_attribution"] == 1
    assert result["by_field"]["heart_rate.bpm"]["indeterminate_attribution"] == 1

    own_result = score(
        message, rules(record(quote=own, field_quote=field_quote)), values=values, excluded=excluded
    )["raw"]
    assert (own_result["tp"], own_result["citado"], own_result["indeterminate_attribution"]) == (
        1,
        literal,
        0,
    )


def test_missing_attribution_evidence_does_not_block_uncompeted_numeric_credit():
    own, other = "Mi pulso 72", "Ana tiene pulso 74"
    message = f"{own}. {other}"
    result = score(
        message,
        rules(record(quote=message, field_quote="setenta y dos")),
        values=[annotation(quote=own)],
        excluded=[annotation(74, quote=other, reason="third_party")],
    )["raw"]
    assert (result["tp"], result["citado"], result["indeterminate_attribution"]) == (1, 0, 0)


@pytest.mark.parametrize("field_quote, cited", [("1 hora y 30 minutos", 1), ("30 minutos", 0)])
def test_compound_measurement_citation_requires_both_components(field_quote, cited):
    message = "Dormí 1 hora y 30 minutos"
    item = {"indicator": "sleep", "key": "hours", "value": 1.5, "quote": message}
    proposed = record(1.5, quote=message, field_quote=field_quote, key="hours", indicator="sleep")
    result = score(message, rules(proposed), values=[item])["raw"]
    assert (result["tp"], result["literal"], result["citado"]) == (1, 1, cited)


@pytest.mark.parametrize(
    "message, field_quote, cited",
    [
        ("Dormí de 1 a 2", "de 1 a 2", 1),
        ("Dormí de 1 a 2", "1", 0),
        ("Dormí de 1 a 2.", "1", 0),
        ("Slept from 01:00 to 02:00.", "01:00", 0),
        ("Slept from 1 am to 2 am", "1 am", 0),
        ("Slept from 1 am to 2 am", "1 am to 2", 0),
        ("Slept from 1 am to 2 am", "1 am to 2 am", 1),
        ("Slept from 1 until 2", "1", 0),
        ("Slept from 1 until 2", "1 until 2", 1),
        ("Slept from 1AM until 2AM.", "1AM until 2AM", 1),
        ("Dormí desde la 1 a. m. hasta las 2 a. m.", "1 a. m.", 0),
        ("Dormí desde la 1 a. m. hasta las 2 a. m.", "1 a. m. hasta las 2 a. m", 1),
        ("Slept 1 hour", "1 hour", 1),
        ("Dormí 1 hora", "1 hora", 1),
    ],
)
def test_interval_endpoint_matching_duration_does_not_back_the_reading(message, field_quote, cited):
    item = {"indicator": "sleep", "key": "hours", "value": 1, "quote": message}
    proposed = record(1, quote=message, field_quote=field_quote, key="hours", indicator="sleep")
    result = score(message, rules(proposed), values=[item])["raw"]
    assert (result["tp"], result["literal"], result["citado"]) == (1, 1, cited)


@pytest.mark.parametrize("reason", ["negation", "third_party", "ambiguous"])
def test_model_validation_loss_is_visible_and_sanitized_abstention_is_valid(reason):
    raw = proposal(record(), interpreter="slm")
    accepted = proposal(record(None, field_quote=None), interpreter="slm")
    message = "No confirmo que mi pulso 72 sea una lectura propia"
    issue = {"record": 0, "error": {"code": "invalid_value", "field": "bpm", "message": "test"}}
    scores = score(
        message,
        model(raw, accepted, raw_issues=[issue], finish="limit"),
        excluded=[annotation(quote=message, reason=reason)],
        mode="vitals",
    )
    assert (scores["raw"]["fp"], scores["raw"][reason], scores["raw"]["validated"]) == (1, 1, 0)
    assert (
        scores["accepted"]["fp"],
        scores["accepted"]["validated"],
        scores["accepted"]["exact"],
    ) == (0, 1, 1)


def test_sanitizer_can_drop_a_numerically_correct_unsupported_value():
    raw = proposal(record(field_quote="72 lpm"), interpreter="slm")
    accepted = proposal(record(None, field_quote=None), interpreter="slm")
    issue = {"record": 0, "error": {"code": "invalid_value", "field": "bpm", "message": "test"}}
    scores = score(
        "pulso 72",
        model(raw, accepted, raw_issues=[issue]),
        values=[annotation()],
        mode="vitals",
    )
    assert (scores["raw"]["tp"], scores["raw"]["exact"], scores["raw"]["citado"]) == (1, 0, 0)
    assert (scores["accepted"]["fn"], scores["accepted"]["validated"]) == (1, 1)


def test_schema_invalid_raw_still_counts_complete_numeric_fields():
    incomplete = {"key": "bpm", "quote": "72"}
    missing_key = {"value": 72, "quote": "72"}
    pulse = record()
    pulse["fields"].extend([incomplete, missing_key, {"key": "extra", "value": 9}])
    raw = proposal(pulse, interpreter="slm")
    scores = score(
        "pulso 72",
        model(raw, None, raw_issues=None, error="invalid_json"),
        values=[annotation()],
        mode="vitals",
    )
    result = scores["raw"]
    assert (result["tp"], result["fp"], result["fn"], result["schema_valid"], result["exact"]) == (
        1,
        1,
        0,
        0,
        0,
    )
    assert result["by_field"]["heart_rate.extra"]["fp"] == 1
    assert scores["accepted"]["fn"] == 1


@pytest.mark.parametrize("unscored", [None, True, False, "72"])
def test_non_numeric_values_do_not_create_claims(unscored):
    raw = proposal(record(unscored, field_quote=None), interpreter="slm")
    scores = score(
        "pulso 72",
        model(raw, proposal(interpreter="slm")),
        values=[annotation()],
        mode="vitals",
    )
    assert (scores["raw"]["tp"], scores["raw"]["fp"], scores["raw"]["fn"]) == (0, 0, 1)


@pytest.mark.parametrize(
    "response, mode",
    [
        ({"id": "test", "error": "text_too_long"}, "rules"),
        (
            model('{"records": [', None, raw_issues=None, error="invalid_json", finish="limit"),
            "vitals",
        ),
        (model(proposal(interpreter="slm"), None, error="timeout", finish="timeout"), "vitals"),
        (model(proposal(interpreter="slm"), None, error="invalid_proposal"), "vitals"),
    ],
)
def test_empty_gold_does_not_give_an_exact_turn_to_an_error(response, mode):
    scores = score("hola", response, mode=mode)
    for stage in ("raw", "accepted"):
        assert scores[stage]["exact"] == 0
        assert scores[stage]["numeric_exact"] == 0
        assert scores[stage]["failed"] == 1


def test_only_a_valid_empty_proposal_receives_exact_turn_credit():
    scores = score("hola", rules())
    assert scores["raw"]["exact"] == scores["accepted"]["exact"] == 1
    assert scores["accepted"]["f1"] == 0.0


def test_raw_validation_issue_prevents_exact_turn_even_without_numeric_claims():
    raw = proposal(interpreter="slm")
    raw["negated"] = ["No dijo eso"]
    issue = {
        "record": None,
        "error": {"code": "invalid_value", "field": "negated", "message": "test"},
    }
    scores = score(
        "hola", model(raw, proposal(interpreter="slm"), raw_issues=[issue]), mode="vitals"
    )
    assert scores["raw"]["schema_valid"] == 1
    assert scores["raw"]["numeric_exact"] == 1
    assert scores["raw"]["exact"] == 0
    assert scores["accepted"]["exact"] == 1


def test_study_inputs_require_aligned_ids_and_known_mode():
    with pytest.raises(ValueError, match="nonempty IDs"):
        score_vitals({}, {}, {}, mode="rules")
    with pytest.raises(ValueError, match="Mismatched"):
        score("hola", {"id": "otro", "error": "invalid_request"})
    with pytest.raises(ValueError, match="Unknown"):
        score("hola", rules(), mode="extract")
