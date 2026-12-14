use pulsys_core::{record::EventKind, time::Timestamp};
use pulsys_store::{
    OutboxItem, PullCheckpoint, PulledChange, Store,
    api::{ListRecordsInput, RaiseEventInput},
};
use pulsys_sync::{
    SyncError,
    journal::{
        EntityKey, JournalEntity, MAX_ENTITY_BYTES, MAX_PULL_RESPONSE_BYTES,
        MAX_PUSH_RESPONSE_BYTES, PullPage, PullPosition, PullRequest, PushOutcome, validate_pull,
        validate_push,
    },
};
use rusqlite::Connection;
use serde_json::{Value, json};
use std::{error::Error, path::Path};

#[path = "sync_journal/persistence.rs"]
mod persistence;
#[path = "sync_journal/variants.rs"]
mod variants;

type TestResult<T = ()> = Result<T, Box<dyn Error>>;

const V: &str = "0.3.1-fixture";
const OWNER: &str = "12345678-1234-4123-8123-000000000001";
const OTHER_OWNER: &str = "12345678-1234-4123-8123-000000000002";
const GROUND: &str = "12345678-1234-4123-8123-000000000003";
const FIRST_ID: &str = "11111111-1111-5111-8111-000000000001";
const SECOND_ID: &str = "11111111-1111-5111-8111-000000000002";
const THIRD_ID: &str = "11111111-1111-5111-8111-000000000003";
const MOBILE_A: &str = "0193aaaa-0000-7000-8000-000000000001";
const MOBILE_B: &str = "0193aaaa-0000-7000-8000-000000000002";
const CURSOR_ONE: &str = "page::1/'%=";
const AT: &str = "2026-11-14T10:01:00.125Z";

fn failure<T>(result: Result<T, SyncError>) -> TestResult<SyncError> {
    result
        .err()
        .ok_or_else(|| "Invalid journal response was accepted".into())
}

fn now() -> TestResult<Timestamp> {
    Ok(Timestamp::parse_rfc3339(AT).map_err(|error| error.message)?)
}

fn pull_request(position: PullPosition<'_>, limit: usize) -> TestResult<PullRequest<'_>> {
    pull_request_for(OWNER, position, limit)
}

fn pull_request_for<'a>(
    owner: &str,
    position: PullPosition<'a>,
    limit: usize,
) -> TestResult<PullRequest<'a>> {
    Ok(PullRequest {
        astronaut_id: owner.parse()?,
        position,
        limit,
    })
}

fn pull_body(changes: &[Value], cursor: &str, has_more: bool) -> TestResult<Vec<u8>> {
    Ok(serde_json::to_vec(&json!({
        "changes": changes, "next_cursor": cursor, "has_more": has_more,
    }))?)
}

fn record(seq: i64, id: &str, replaces: Option<&str>) -> Value {
    json!({
        "seq": seq, "entity": "record", "id": id,
        "payload": {
            "astronaut_id": OWNER, "seq": seq, "record_id": id, "schema_version": 1,
            "received_at": AT, "created_by": {"type": "ground_reviewer", "id": GROUND},
            "indicator": "heart_rate", "value": {"bpm": 68 + seq}, "unit": "bpm",
            "measured_at": "2026-11-14T10:00:00.000Z", "logged_at": AT, "source": "earth",
            "interpreted_by": null, "replaces": replaces, "external_id": null,
            "note": "Synthetic journal fixture", "app_version": null
        }
    })
}

fn analysis(seq: i64, id: &str) -> Value {
    json!({
        "seq": seq, "entity": "analysis", "id": id,
        "payload": {
            "astronaut_id": OWNER, "seq": seq, "analysis_id": id, "schema_version": 1,
            "received_at": AT, "created_by": {"type": "ground_reviewer", "id": GROUND},
            "author_type": "doctor", "model_version": null,
            "about": {
                "record_ids": [FIRST_ID], "event_ids": [], "evaluation_ids": [], "suggestion_ids": []
            },
            "message": null, "attention_level": "routine",
            "created_at": AT, "summary": "Synthetic note", "recommendations": []
        }
    })
}

fn replace_field(value: &mut Value, parent: &str, field: &str, replacement: Value) -> TestResult {
    value
        .pointer_mut(parent)
        .and_then(Value::as_object_mut)
        .ok_or("Fixture object missing")?
        .insert(field.into(), replacement);
    Ok(())
}

fn receive_page(store: &mut Store, body: &[u8], request: PullRequest<'_>) -> TestResult<PullPage> {
    let page = validate_pull(body, request)?;
    let changes: Vec<_> = page
        .changes()
        .iter()
        .map(|change| PulledChange {
            seq: change.seq,
            entity: change.key.entity.as_str().to_owned(),
            id: change.key.id.to_string(),
            payload: change.payload.clone(),
        })
        .collect();
    let (cursor, last_seq) = match request.position {
        PullPosition::Start => (None, 0),
        PullPosition::Resume { cursor, last_seq } | PullPosition::Continue { cursor, last_seq } => {
            (Some(cursor), last_seq)
        }
    };
    let owner = request.astronaut_id.to_string();
    let checkpoint = PullCheckpoint {
        astronaut_id: &owner,
        cursor,
        last_seq,
    };
    store.apply_journal_page(checkpoint, &changes, page.next_cursor(), now()?)?;
    Ok(page)
}

fn checkpoint(store: &Store, db: &Path) -> TestResult<(String, i64)> {
    let cursor = store.get_cursor()?.ok_or("Fixture cursor missing")?;
    let last_seq = Connection::open(db)?.query_row(
        "SELECT COALESCE(MAX(seq), 0) FROM pulled_changes",
        [],
        |row| row.get(0),
    )?;
    Ok((cursor, last_seq))
}

type JournalRow = (i64, String, String, Value);

fn journal_rows(db: &Path) -> TestResult<Vec<JournalRow>> {
    let conn = Connection::open(db)?;
    let mut query = conn
        .prepare("SELECT seq, entity, entity_id, payload_json FROM pulled_changes ORDER BY seq")?;
    let rows = query.query_map([], |row| {
        Ok((
            row.get(0)?,
            row.get(1)?,
            row.get(2)?,
            row.get::<_, String>(3)?,
        ))
    })?;
    rows.map(|row| {
        let (seq, entity, id, payload) = row?;
        Ok((seq, entity, id, serde_json::from_str(&payload)?))
    })
    .collect()
}

#[test]
fn two_pages_resume_after_reopening_and_keep_the_unprojected_entity() -> TestResult {
    let root = tempfile::tempdir()?;
    let db = root.path().join("journal.sqlite3");
    let mut store = Store::open(&db)?;
    let original = record(1, FIRST_ID, None);
    let remote_analysis = analysis(2, SECOND_ID);
    let page = receive_page(
        &mut store,
        &pull_body(&[original, remote_analysis.clone()], CURSOR_ONE, true)?,
        pull_request(PullPosition::Start, 2)?,
    )?;
    assert_eq!(page.last_seq(), 2);
    assert!(page.has_more());
    store.close()?;

    let mut store = Store::open(&db)?;
    let (cursor, last_seq) = checkpoint(&store, &db)?;
    assert_eq!((&*cursor, last_seq), (CURSOR_ONE, 2));
    let page = receive_page(
        &mut store,
        &pull_body(&[record(3, THIRD_ID, Some(FIRST_ID))], "last cursor", false)?,
        pull_request(
            PullPosition::Resume {
                cursor: &cursor,
                last_seq,
            },
            2,
        )?,
    )?;
    assert_eq!(page.last_seq(), 3);
    assert!(!page.has_more());
    store.close()?;

    let store = Store::open(&db)?;
    assert_eq!(checkpoint(&store, &db)?, ("last cursor".into(), 3));
    let rows = journal_rows(&db)?;
    assert_eq!(rows.iter().map(|row| row.0).collect::<Vec<_>>(), [1, 2, 3]);
    assert_eq!(
        rows.get(1).map(|row| &row.3),
        remote_analysis.get("payload")
    );
    let records = store.list_records(ListRecordsInput::default())?;
    assert_eq!(records.len(), 1);
    assert_eq!(
        records.first().map(|row| row.record_id.as_str()),
        Some(THIRD_ID)
    );
    assert!(store.pending_outbox(50)?.is_empty());
    Ok(())
}

#[test]
fn bad_page_leaves_the_cursor_and_all_rows_untouched() -> TestResult {
    let root = tempfile::tempdir()?;
    let db = root.path().join("journal.sqlite3");
    let mut store = Store::open(&db)?;
    receive_page(
        &mut store,
        &pull_body(&[record(1, FIRST_ID, None)], CURSOR_ONE, true)?,
        pull_request(PullPosition::Start, 2)?,
    )?;
    let before = journal_rows(&db)?;
    let following = record(2, SECOND_ID, None);
    let correct = record(3, THIRD_ID, None);
    let mut foreign = correct.clone();
    replace_field(&mut foreign, "/payload", "astronaut_id", json!(OTHER_OWNER))?;
    let request = pull_request(
        PullPosition::Continue {
            cursor: CURSOR_ONE,
            last_seq: 1,
        },
        2,
    )?;
    let err = receive_page(
        &mut store,
        &pull_body(&[following.clone(), foreign], "untrusted cursor", false)?,
        request,
    )
    .err()
    .ok_or("Mixed owners accepted")?;
    assert_eq!(
        err.downcast_ref::<SyncError>().map(|e| e.code.as_str()),
        Some("bad_response")
    );
    store.close()?;

    let mut store = Store::open(&db)?;
    assert_eq!(checkpoint(&store, &db)?, (CURSOR_ONE.into(), 1));
    assert_eq!(journal_rows(&db)?, before);
    assert_eq!(store.list_records(ListRecordsInput::default())?.len(), 1);
    receive_page(
        &mut store,
        &pull_body(&[following, correct], "retry cursor", false)?,
        request,
    )?;
    assert_eq!(checkpoint(&store, &db)?, ("retry cursor".into(), 3));
    assert_eq!(store.list_records(ListRecordsInput::default())?.len(), 3);
    Ok(())
}

#[test]
fn pull_rejects_gaps_replays_and_repeated_keys() -> TestResult {
    let start = pull_request(PullPosition::Start, 2)?;
    let resume = pull_request(
        PullPosition::Resume {
            cursor: CURSOR_ONE,
            last_seq: 1,
        },
        2,
    )?;
    for (body, request) in [
        (
            pull_body(&[record(2, FIRST_ID, None)], "gap", false)?,
            start,
        ),
        (
            pull_body(&[record(1, FIRST_ID, None)], "replay", false)?,
            resume,
        ),
        (
            pull_body(
                &[record(1, FIRST_ID, None), record(1, SECOND_ID, None)],
                "repeated seq",
                false,
            )?,
            start,
        ),
        (
            pull_body(
                &[record(1, FIRST_ID, None), record(2, FIRST_ID, None)],
                "repeated key",
                false,
            )?,
            start,
        ),
    ] {
        assert_eq!(failure(validate_pull(&body, request))?.code, "bad_response");
    }
    Ok(())
}

#[test]
fn pull_rejects_pagination_without_progress() -> TestResult {
    let resume = pull_request(
        PullPosition::Resume {
            cursor: CURSOR_ONE,
            last_seq: 1,
        },
        2,
    )?;
    let continuation = pull_request(
        PullPosition::Continue {
            cursor: CURSOR_ONE,
            last_seq: 1,
        },
        2,
    )?;
    for (body, request) in [
        (
            pull_body(&[record(2, SECOND_ID, None)], CURSOR_ONE, false)?,
            resume,
        ),
        (pull_body(&[], "different cursor", true)?, resume),
        (pull_body(&[], "different cursor", false)?, continuation),
    ] {
        assert_eq!(failure(validate_pull(&body, request))?.code, "bad_response");
    }
    let page = validate_pull(&pull_body(&[], CURSOR_ONE, false)?, resume)?;
    assert_eq!(page.last_seq(), 1);
    assert_eq!(page.next_cursor(), CURSOR_ONE);
    let sequence_end = pull_request(
        PullPosition::Resume {
            cursor: CURSOR_ONE,
            last_seq: i64::MAX - 1,
        },
        1,
    )?;
    let body = pull_body(&[analysis(i64::MAX, FIRST_ID)], "cursor at maximum", true)?;
    assert_eq!(
        failure(validate_pull(&body, sequence_end))?.code,
        "bad_response"
    );
    Ok(())
}

#[test]
fn pull_rejects_inconsistent_identity_and_noncanonical_dates() -> TestResult {
    let request = pull_request(PullPosition::Start, 1)?;
    for (parent, field, replacement) in [
        ("/payload", "astronaut_id", json!(OTHER_OWNER)),
        ("/payload", "record_id", json!(SECOND_ID)),
        ("/payload", "seq", json!(2)),
        ("/payload", "schema_version", json!(2)),
        ("/payload/created_by", "type", json!("astronaut")),
        ("/payload", "source", json!("simulated_feed")),
        ("/payload", "received_at", json!("2026-02-30T10:01:00.125Z")),
        (
            "/payload",
            "received_at",
            json!("2026-11-14T10:01:00.125+00:00"),
        ),
        ("/payload", "measured_at", json!("2026-11-14T10:01:00Z")),
        ("/payload", "logged_at", json!("2026-11-14T10:01:00.1257Z")),
    ] {
        let mut change = record(1, FIRST_ID, None);
        replace_field(&mut change, parent, field, replacement)?;
        let err = failure(validate_pull(
            &pull_body(&[change], "cursor", false)?,
            request,
        ))?;
        assert_eq!(err.code, "bad_response", "{parent}/{field}");
    }
    let mut change = analysis(1, FIRST_ID);
    replace_field(&mut change, "/payload", "created_at", json!("yesterday"))?;
    let err = failure(validate_pull(
        &pull_body(&[change], "cursor", false)?,
        request,
    ))?;
    assert_eq!(err.code, "bad_response");
    let mut change = record(1, FIRST_ID, None);
    replace_field(&mut change, "/payload", "source", json!("form"))?;
    replace_field(
        &mut change,
        "/payload/created_by",
        "type",
        json!("astronaut"),
    )?;
    let err = failure(validate_pull(
        &pull_body(&[change], "cursor", false)?,
        request,
    ))?;
    assert_eq!(err.message, "Invalid journal author");
    Ok(())
}

#[test]
fn pull_rejects_duplicate_json_keys_in_the_envelope_and_nested_payload() -> TestResult {
    let request = pull_request(PullPosition::Start, 1)?;
    let repeated_envelope =
        br#"{"changes":[],"next_cursor":"one","next_cursor":"two","has_more":false}"#;
    let body = pull_body(&[record(1, FIRST_ID, None)], "cursor", false)?;
    let ambiguous_value =
        String::from_utf8(body)?.replace(r#""bpm":69"#, r#""bpm":71,"b\u0070m":69"#);
    for body in [repeated_envelope.as_slice(), ambiguous_value.as_bytes()] {
        assert_eq!(failure(validate_pull(body, request))?.code, "bad_response");
    }
    Ok(())
}

#[test]
fn pull_checks_wire_size_item_count_and_text_limits() -> TestResult {
    let request = pull_request(PullPosition::Start, 1)?;
    let oversized_body = vec![255; MAX_PULL_RESPONSE_BYTES + 1];
    let mut record_with_padding = record(1, FIRST_ID, None);
    replace_field(
        &mut record_with_padding,
        "/payload",
        "padding",
        json!("replace-padding"),
    )?;
    let sample = pull_body(&[record_with_padding], "cursor", false)?;
    let escaped = r"\u0061".repeat(MAX_ENTITY_BYTES / 6 + 1);
    let oversized_entity = String::from_utf8(sample)?.replace("replace-padding", &escaped);
    let oversized_page = pull_body(
        &[record(1, FIRST_ID, None), record(2, SECOND_ID, None)],
        "cursor",
        false,
    )?;
    let mut record_with_note = record(1, FIRST_ID, None);
    replace_field(
        &mut record_with_note,
        "/payload",
        "note",
        json!("é".repeat(2001)),
    )?;
    let oversized_text = pull_body(&[record_with_note], "cursor", false)?;
    for body in [
        oversized_body.as_slice(),
        oversized_entity.as_bytes(),
        &oversized_page,
        &oversized_text,
    ] {
        assert_eq!(failure(validate_pull(body, request))?.code, "too_much_data");
    }
    let mut maximum_body = pull_body(&[], "cursor", false)?;
    maximum_body.resize(MAX_PULL_RESPONSE_BYTES, b' ');
    assert!(validate_pull(&maximum_body, request)?.changes().is_empty());
    Ok(())
}

fn publication(entity: &str, id: &str, status: &str, seq: i64) -> Value {
    json!({
        "entity": entity, "id": id, "status": status, "seq": seq,
        "received_at": AT, "warnings": []
    })
}

fn rejection(id: &str, code: &str, retryable: bool) -> Value {
    json!({"entity": "event", "id": id, "status": "rejected", "code": code, "retryable": retryable})
}

fn push_body(results: &[Value]) -> TestResult<Vec<u8>> {
    Ok(serde_json::to_vec(&json!({"results": results}))?)
}

fn expected_key(entity: JournalEntity, id: &str) -> TestResult<EntityKey> {
    Ok(EntityKey {
        entity,
        id: id.parse()?,
    })
}

fn apply_push_reply(store: &mut Store, rows: &[OutboxItem], body: &[u8]) -> TestResult {
    let keys = rows
        .iter()
        .map(|row| {
            let entity = serde_json::from_value(json!(row.entity))?;
            expected_key(entity, &row.entity_id)
        })
        .collect::<TestResult<Vec<_>>>()?;
    let results = validate_push(body, &keys)?;
    for (row, result) in rows.iter().zip(results) {
        match result.outcome {
            PushOutcome::Accepted(publication) | PushOutcome::Duplicate(publication) => {
                store.mark_synced(row.outbox_id, publication.seq, publication.received_at)?;
            }
            PushOutcome::IdConflict => store.mark_failed(row.outbox_id, "id_conflict", false)?,
            PushOutcome::Rejected { code, retryable } => {
                store.mark_failed(row.outbox_id, code.as_str(), retryable)?;
            }
        }
    }
    Ok(())
}

fn queue_events(store: &mut Store) -> TestResult<Vec<OutboxItem>> {
    for message in ["lost reply", "terminal rejection", "retryable rejection"] {
        store.raise_event(
            RaiseEventInput {
                kind: EventKind::FeelingReport,
                message: Some(message.into()),
                body_zone: None,
                occurred_at: None,
            },
            now()?,
            V,
        )?;
    }
    Ok(store.pending_outbox(50)?)
}

fn stored_outbox(db: &Path, id: i64) -> TestResult<(String, i64, Option<String>, Value)> {
    let (state, attempts, last_error, payload): (_, _, _, String) = Connection::open(db)?
        .query_row(
            "SELECT state, attempts, last_error, payload_json FROM outbox WHERE outbox_id = ?1",
            [id],
            |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?)),
        )?;
    Ok((state, attempts, last_error, serde_json::from_str(&payload)?))
}

#[test]
fn lost_push_reply_duplicate_and_rejections_preserve_queue_and_history() -> TestResult {
    let root = tempfile::tempdir()?;
    let db = root.path().join("push.sqlite3");
    let mut store = Store::open(&db)?;
    let queued = queue_events(&mut store)?;
    let [first, terminal, transient] = queued.as_slice() else {
        return Err("Expected three queued events".into());
    };
    assert!(apply_push_reply(&mut store, &queued, b"").is_err());
    let first_reply = publication("event", &first.entity_id, "duplicate", 41);
    let terminal_reply = rejection(&terminal.entity_id, "invalid_value", false);
    let transient_reply = rejection(&transient.entity_id, "unknown_reference", true);
    let ambiguous = push_body(&[
        first_reply.clone(),
        rejection(&first.entity_id, "invalid_value", false),
        transient_reply.clone(),
    ])?;
    assert!(apply_push_reply(&mut store, &queued, &ambiguous).is_err());
    for queued_event in &queued {
        let row = stored_outbox(&db, queued_event.outbox_id)?;
        assert_eq!(
            row,
            ("pending".into(), 0, None, queued_event.payload.clone())
        );
    }
    store.close()?;

    let mut store = Store::open(&db)?;
    let reply = push_body(&[transient_reply, first_reply, terminal_reply])?;
    apply_push_reply(&mut store, &queued, &reply)?;
    let first_row = stored_outbox(&db, first.outbox_id)?;
    let terminal_row = stored_outbox(&db, terminal.outbox_id)?;
    assert_eq!(first_row, ("synced".into(), 1, None, first.payload.clone()));
    assert_eq!(
        terminal_row,
        (
            "failed".into(),
            1,
            Some("invalid_value".into()),
            terminal.payload.clone()
        )
    );
    store.close()?;

    let mut store = Store::open(&db)?;
    retry_queued_event(&mut store, &db, transient)?;
    let history = store.list_events(50)?;
    assert_eq!(history.len(), 3);
    assert_eq!(
        history
            .iter()
            .filter(|event| event.sync == "synced")
            .count(),
        2
    );
    assert_eq!(
        history
            .iter()
            .filter(|event| event.sync == "failed")
            .count(),
        1
    );
    Ok(())
}

fn retry_queued_event(store: &mut Store, db: &Path, transient: &OutboxItem) -> TestResult {
    let pending = store.pending_outbox(50)?;
    let [retry] = pending.as_slice() else {
        return Err("Expected only the retryable event to remain pending".into());
    };
    assert_eq!(retry.outbox_id, transient.outbox_id);
    assert_eq!(retry.entity_id, transient.entity_id);
    assert_eq!(retry.payload, transient.payload);
    assert_eq!(retry.attempts, 1);
    assert_eq!(retry.last_error.as_deref(), Some("unknown_reference"));
    let accepted = push_body(&[publication("event", &retry.entity_id, "accepted", 42)])?;
    apply_push_reply(store, &pending, &accepted)?;
    assert!(store.pending_outbox(50)?.is_empty());
    assert_eq!(
        stored_outbox(db, retry.outbox_id)?,
        ("synced".into(), 2, None, retry.payload.clone())
    );
    Ok(())
}

#[test]
fn push_requires_one_consistent_result_for_each_requested_entity() -> TestResult {
    let first = expected_key(JournalEntity::Event, MOBILE_A)?;
    let second = expected_key(JournalEntity::Record, MOBILE_B)?;
    let expected = [first, second];
    let accepted = publication("record", MOBILE_B, "accepted", 43);
    let duplicate = publication("event", MOBILE_A, "duplicate", 42);
    let valid = push_body(&[accepted.clone(), duplicate.clone()])?;
    let ordered = validate_push(&valid, &expected)?;
    assert_eq!(
        ordered.iter().map(|row| row.key).collect::<Vec<_>>(),
        expected
    );
    assert!(matches!(
        ordered.first().map(|row| &row.outcome),
        Some(PushOutcome::Duplicate(_))
    ));

    for rows in [
        vec![accepted.clone()],
        vec![accepted.clone(), accepted.clone()],
        vec![
            accepted.clone(),
            publication("record", MOBILE_A, "duplicate", 42),
        ],
        vec![
            accepted.clone(),
            publication("event", MOBILE_A, "duplicate", 43),
        ],
        vec![
            accepted.clone(),
            json!({"entity": "event", "id": MOBILE_A, "status": "duplicate"}),
        ],
        vec![
            accepted.clone(),
            rejection(MOBILE_A, "unknown_reference", false),
        ],
        vec![accepted.clone(), rejection(MOBILE_A, "invalid_value", true)],
        vec![
            accepted.clone(),
            json!({"entity": "event", "id": MOBILE_A, "status": "id_conflict", "retryable": true}),
        ],
        vec![
            publication("record", MOBILE_B, "accepted", 43),
            publication("event", MOBILE_A, "accepted", 44),
        ],
    ] {
        assert_eq!(
            failure(validate_push(&push_body(&rows)?, &expected))?.code,
            "bad_response"
        );
    }
    let conflict = json!({
        "entity": "event", "id": MOBILE_A, "status": "id_conflict", "code": "id_conflict", "retryable": false
    });
    let good = validate_push(&push_body(&[conflict, accepted])?, &expected)?;
    assert!(matches!(
        good.first().map(|row| &row.outcome),
        Some(PushOutcome::IdConflict)
    ));
    Ok(())
}

#[test]
fn push_rejects_bad_dates_ambiguous_fields_and_oversized_responses() -> TestResult {
    let expected = [expected_key(JournalEntity::Event, MOBILE_A)?];
    let mut result = publication("event", MOBILE_A, "accepted", 1);
    let oversized = vec![255; MAX_PUSH_RESPONSE_BYTES + 1];
    assert_eq!(
        failure(validate_push(&oversized, &expected))?.code,
        "too_much_data"
    );
    let too_many = push_body(&vec![result.clone(); 51])?;
    assert_eq!(
        failure(validate_push(&too_many, &expected))?.code,
        "too_much_data"
    );
    replace_field(
        &mut result,
        "",
        "received_at",
        json!("2026-11-14T10:01:00Z"),
    )?;
    assert_eq!(
        failure(validate_push(&push_body(&[result])?, &expected))?.code,
        "bad_response"
    );

    let rejected = rejection(MOBILE_A, "invalid_value", false);
    let mut contradiction = rejected.clone();
    replace_field(&mut contradiction, "", "seq", json!(20))?;
    assert_eq!(
        failure(validate_push(&push_body(&[contradiction])?, &expected))?.code,
        "bad_response"
    );
    let bytes = push_body(&[rejected])?;
    let ambiguous_status = String::from_utf8(bytes)?.replace(
        r#""status":"rejected""#,
        r#""status":"duplicate","status":"rejected""#,
    );
    assert_eq!(
        failure(validate_push(ambiguous_status.as_bytes(), &expected))?.code,
        "bad_response"
    );
    Ok(())
}
