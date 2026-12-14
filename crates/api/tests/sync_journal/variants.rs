use super::*;

const MOBILE_C: &str = "0193aaaa-0000-7000-8000-000000000003";

fn mobile_event(seq: i64) -> Value {
    json!({
        "seq": seq, "entity": "event", "id": MOBILE_A,
        "payload": {
            "event_id": MOBILE_A, "astronaut_id": OWNER, "seq": seq, "schema_version": 1,
            "received_at": AT, "created_by": {"type": "astronaut", "id": OWNER}, "app_version": V,
            "kind": "feeling_report", "certainty": "symptom", "message": "Synthetic event",
            "body_zone": null, "priority": "normal", "occurred_at": AT, "logged_at": AT
        }
    })
}

fn evaluation(seq: i64) -> Value {
    json!({
        "seq": seq, "entity": "evaluation", "id": MOBILE_B,
        "payload": {
            "evaluation_id": MOBILE_B, "astronaut_id": OWNER, "seq": seq, "schema_version": 1,
            "received_at": AT, "created_by": {"type": "astronaut", "id": OWNER}, "app_version": V,
            "indicator": "heart_rate", "status": "not_evaluated", "reason": "too_few_data",
            "direction": null, "persistent": false, "escalation": "continue",
            "rule_id": "synthetic", "rule_version": "fixture", "source_kind": "demo_heuristic",
            "source_ref": null, "input_record_ids": [FIRST_ID], "input_event_ids": [],
            "core_version": V, "evaluated_at": AT
        }
    })
}

fn suggestion(seq: i64) -> Value {
    json!({
        "seq": seq, "entity": "suggestion", "id": MOBILE_C,
        "payload": {
            "suggestion_id": MOBILE_C, "astronaut_id": OWNER, "seq": seq, "schema_version": 1,
            "received_at": AT, "created_by": {"type": "astronaut", "id": OWNER}, "app_version": V,
            "trigger_text": null, "record_ids": [FIRST_ID], "event_ids": [MOBILE_A],
            "evaluation_id": MOBILE_B, "cards": [{"card_id": "fixture", "version": "1"}],
            "text": "Synthetic suggestion", "model": {
                "name": "space-health-v5", "version": "fixture", "lora_sha256": "f".repeat(64)
            }, "generated_at": AT
        }
    })
}

fn review(seq: i64) -> Value {
    json!({
        "seq": seq, "entity": "suggestion_review", "id": SECOND_ID,
        "payload": {
            "review_id": SECOND_ID, "astronaut_id": OWNER, "seq": seq, "schema_version": 1,
            "received_at": AT, "created_by": {"type": "ground_reviewer", "id": GROUND},
            "suggestion_id": MOBILE_C, "status": "corrected", "corrected_text": "Synthetic correction",
            "replaces": null, "reviewed_at": AT
        }
    })
}

#[test]
fn pull_accepts_the_six_documented_entities_and_preserves_their_payloads() -> TestResult {
    let fixtures = [
        record(1, FIRST_ID, None),
        mobile_event(2),
        evaluation(3),
        suggestion(4),
        review(5),
        analysis(6, THIRD_ID),
    ];
    let body = pull_body(&fixtures, "opaque", false)?;
    let page = validate_pull(&body, pull_request(PullPosition::Start, 6)?)?;
    assert_eq!(page.changes().len(), fixtures.len());
    for (change, fixture) in page.changes().iter().zip(fixtures) {
        assert_eq!(Some(&change.payload), fixture.get("payload"));
    }
    Ok(())
}

#[test]
fn historical_evaluation_keeps_its_retired_indicator() -> TestResult {
    let mut historical = evaluation(1);
    replace_field(&mut historical, "/payload", "indicator", json!("headache"))?;
    let body = pull_body(&[historical.clone()], "opaque", false)?;
    let page = validate_pull(&body, pull_request(PullPosition::Start, 1)?)?;
    assert_eq!(
        page.changes().first().map(|row| &row.payload),
        historical.get("payload")
    );
    Ok(())
}

#[test]
fn pull_rejects_invalid_records_events_evaluations_and_suggestions() -> TestResult {
    for (change, parent, field, replacement) in [
        (
            record(2, SECOND_ID, None),
            "/payload",
            "value",
            json!({"bpm": "fast"}),
        ),
        (
            record(2, SECOND_ID, None),
            "/payload",
            "unit",
            json!("mmHg"),
        ),
        (
            record(2, SECOND_ID, None),
            "/payload",
            "replaces",
            json!(SECOND_ID),
        ),
        (
            record(2, MOBILE_A, None),
            "/payload",
            "note",
            json!("Wrong UUID version for Earth"),
        ),
        (mobile_event(2), "/payload", "certainty", json!("confirmed")),
        (evaluation(2), "/payload", "persistent", json!("false")),
        (evaluation(2), "/payload", "reason", json!("unknown_reason")),
        (evaluation(2), "/payload", "input_event_ids", json!([false])),
        (
            suggestion(2),
            "/payload",
            "cards",
            json!([{"card_id": "fixture"}]),
        ),
        (
            suggestion(2),
            "/payload/model",
            "lora_sha256",
            json!("not-a-digest"),
        ),
    ] {
        assert_invalid_variant(change, parent, field, replacement)?;
    }
    Ok(())
}

#[test]
fn pull_rejects_invalid_reviews_and_analyses() -> TestResult {
    for (change, parent, field, replacement) in [
        (review(2), "/payload", "suggestion_id", Value::Null),
        (review(2), "/payload", "corrected_text", Value::Null),
        (
            analysis(2, SECOND_ID),
            "/payload",
            "attention_level",
            json!("unknown"),
        ),
        (
            analysis(2, SECOND_ID),
            "/payload/about",
            "evaluation_ids",
            Value::Null,
        ),
    ] {
        assert_invalid_variant(change, parent, field, replacement)?;
    }
    Ok(())
}

fn assert_invalid_variant(
    mut change: Value,
    parent: &str,
    field: &str,
    replacement: Value,
) -> TestResult {
    replace_field(&mut change, parent, field, replacement)?;
    let body = pull_body(&[record(1, FIRST_ID, None), change], "opaque", false)?;
    let result = validate_pull(&body, pull_request(PullPosition::Start, 2)?);
    assert_eq!(failure(result)?.code, "bad_response", "{parent}/{field}");
    Ok(())
}
