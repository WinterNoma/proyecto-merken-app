use super::*;
use pulsys_core::catalog::Indicator;
use pulsys_store::{StoreError, api::LogRecordInput};

fn assert_conflict<T>(outcome: TestResult<T>, expected_field: &str) -> TestResult {
    let error = outcome
        .err()
        .ok_or("Conflicting journal page was accepted")?;
    let error = error.downcast::<StoreError>()?;
    assert_eq!(error.code, "conflict");
    assert_eq!(error.field.as_deref(), Some(expected_field));
    Ok(())
}

fn record_for_owner(seq: i64, id: &str, owner: &str) -> TestResult<Value> {
    let mut change = record(seq, id, None);
    replace_field(&mut change, "/payload", "astronaut_id", json!(owner))?;
    Ok(change)
}

fn retired_headache(seq: i64, id: &str, score: u8) -> Value {
    json!({
        "seq": seq, "entity": "record", "id": id,
        "payload": {
            "astronaut_id": OWNER, "seq": seq, "record_id": id, "schema_version": 1,
            "received_at": AT, "created_by": {"type": "astronaut", "id": OWNER},
            "indicator": "headache", "value": {"score": score}, "unit": "score_0_10",
            "measured_at": AT, "logged_at": AT, "source": "form", "app_version": "0.1.0"
        }
    })
}

#[test]
fn retired_headache_is_archived_and_an_invalid_score_rejects_the_following_page() -> TestResult {
    let root = tempfile::tempdir()?;
    let db = root.path().join("retired-headache.sqlite3");
    let mut store = Store::open(&db)?;
    let historical = retired_headache(1, MOBILE_A, 6);
    let body = pull_body(
        &[historical.clone(), record(2, SECOND_ID, None)],
        CURSOR_ONE,
        true,
    )?;
    let page = receive_page(&mut store, &body, pull_request(PullPosition::Start, 2)?)?;
    assert_eq!(page.last_seq(), 2);
    store.close()?;

    let mut store = Store::open(&db)?;
    let (cursor, last_seq) = checkpoint(&store, &db)?;
    let archived = journal_rows(&db)?;
    assert_eq!(archived.len(), 2);
    assert_eq!(
        archived.first().map(|row| &row.3),
        historical.get("payload")
    );
    let body = pull_body(
        &[record(3, THIRD_ID, None), retired_headache(4, MOBILE_B, 11)],
        "rejected cursor",
        false,
    )?;
    let position = PullPosition::Resume {
        cursor: &cursor,
        last_seq,
    };
    let error = receive_page(&mut store, &body, pull_request(position, 2)?)
        .err()
        .ok_or("The invalid retired indicator reached the store")?;
    assert_eq!(error.downcast::<SyncError>()?.code, "bad_response");
    store.close()?;

    let store = Store::open(&db)?;
    assert_eq!(checkpoint(&store, &db)?, (CURSOR_ONE.into(), 2));
    assert_eq!(journal_rows(&db)?, archived);
    let records = store.list_records(ListRecordsInput::default())?;
    assert_eq!(records.len(), 1);
    assert_eq!(
        records.first().map(|row| row.record_id.as_str()),
        Some(SECOND_ID)
    );
    Ok(())
}

#[test]
fn real_profile_rejects_valid_page_for_another_owner_before_binding() -> TestResult {
    let root = tempfile::tempdir()?;
    let db = root.path().join("profile-owner.sqlite3");
    let mut store = Store::open(&db)?;
    let profile = json!({
        "astronaut": {"astronaut_id": OWNER},
        "medical_profile": {"profile_version": 1},
        "medical_conditions": []
    });
    store.upsert_profile(&profile, false, now()?)?;
    let body = pull_body(
        &[
            record_for_owner(1, FIRST_ID, OTHER_OWNER)?,
            record_for_owner(2, SECOND_ID, OTHER_OWNER)?,
        ],
        "other cursor",
        false,
    )?;
    let request = pull_request_for(OTHER_OWNER, PullPosition::Start, 2)?;
    assert_conflict(receive_page(&mut store, &body, request), "astronaut_id")?;
    store.close()?;

    let store = Store::open(&db)?;
    assert_eq!(store.get_profile()?.profile, Some(profile));
    assert!(store.get_cursor()?.is_none());
    assert!(journal_rows(&db)?.is_empty());
    assert!(store.list_records(ListRecordsInput::default())?.is_empty());
    Ok(())
}

#[test]
fn durable_binding_rejects_owner_change_between_pages_without_a_profile() -> TestResult {
    let root = tempfile::tempdir()?;
    let db = root.path().join("bound-owner.sqlite3");
    let mut store = Store::open(&db)?;
    receive_page(
        &mut store,
        &pull_body(&[record(1, FIRST_ID, None)], CURSOR_ONE, true)?,
        pull_request(PullPosition::Start, 2)?,
    )?;
    let before = journal_rows(&db)?;
    store.close()?;

    let mut store = Store::open(&db)?;
    assert!(store.get_profile()?.profile.is_none());
    let (cursor, last_seq) = checkpoint(&store, &db)?;
    let foreign_body = pull_body(
        &[
            record_for_owner(2, SECOND_ID, OTHER_OWNER)?,
            record_for_owner(3, THIRD_ID, OTHER_OWNER)?,
        ],
        "other cursor",
        false,
    )?;
    let position = PullPosition::Resume {
        cursor: &cursor,
        last_seq,
    };
    let foreign = pull_request_for(OTHER_OWNER, position, 2)?;
    assert_conflict(
        receive_page(&mut store, &foreign_body, foreign),
        "astronaut_id",
    )?;
    store.close()?;

    let store = Store::open(&db)?;
    assert_eq!(checkpoint(&store, &db)?, (cursor, last_seq));
    assert_eq!(journal_rows(&db)?, before);
    assert_eq!(store.list_records(ListRecordsInput::default())?.len(), 1);
    Ok(())
}

#[test]
fn repeated_analysis_id_on_a_later_sequence_rolls_back_the_whole_page() -> TestResult {
    let root = tempfile::tempdir()?;
    let db = root.path().join("duplicate-analysis.sqlite3");
    let mut store = Store::open(&db)?;
    receive_page(
        &mut store,
        &pull_body(&[analysis(1, FIRST_ID)], CURSOR_ONE, true)?,
        pull_request(PullPosition::Start, 2)?,
    )?;
    let before = journal_rows(&db)?;
    store.close()?;

    let mut store = Store::open(&db)?;
    let (cursor, last_seq) = checkpoint(&store, &db)?;
    let position = PullPosition::Resume {
        cursor: &cursor,
        last_seq,
    };
    let body = pull_body(
        &[record(2, SECOND_ID, None), analysis(3, FIRST_ID)],
        "repeated item cursor",
        false,
    )?;
    assert_conflict(
        receive_page(&mut store, &body, pull_request(position, 2)?),
        "id",
    )?;
    store.close()?;

    let store = Store::open(&db)?;
    assert_eq!(checkpoint(&store, &db)?, (cursor, last_seq));
    assert_eq!(journal_rows(&db)?, before);
    assert!(store.list_records(ListRecordsInput::default())?.is_empty());
    Ok(())
}

#[test]
fn late_reply_cannot_overwrite_new_checkpoint_after_reopening() -> TestResult {
    let root = tempfile::tempdir()?;
    let db = root.path().join("stale-reply.sqlite3");
    let mut store = Store::open(&db)?;
    receive_page(
        &mut store,
        &pull_body(&[record(1, FIRST_ID, None)], CURSOR_ONE, true)?,
        pull_request(PullPosition::Start, 2)?,
    )?;
    let request = pull_request(
        PullPosition::Continue {
            cursor: CURSOR_ONE,
            last_seq: 1,
        },
        2,
    )?;
    receive_page(
        &mut store,
        &pull_body(&[record(2, SECOND_ID, None)], "current checkpoint", false)?,
        request,
    )?;
    let before = journal_rows(&db)?;
    store.close()?;

    let mut store = Store::open(&db)?;
    let late = pull_body(&[record(2, THIRD_ID, None)], "late checkpoint", false)?;
    assert_conflict(receive_page(&mut store, &late, request), "cursor")?;
    store.close()?;

    let store = Store::open(&db)?;
    assert_eq!(checkpoint(&store, &db)?, ("current checkpoint".into(), 2));
    assert_eq!(journal_rows(&db)?, before);
    assert_eq!(store.list_records(ListRecordsInput::default())?.len(), 2);
    Ok(())
}

#[test]
fn cross_typed_push_reply_cannot_acknowledge_part_of_a_mixed_batch() -> TestResult {
    let root = tempfile::tempdir()?;
    let db = root.path().join("mixed-batch.sqlite3");
    let mut store = Store::open(&db)?;
    store.log_record(
        LogRecordInput {
            indicator: Indicator::HeartRate,
            value: json!({"bpm": 72}),
            measured_at: None,
            source: None,
            note: None,
            confirm_warnings: true,
        },
        now()?,
        V,
    )?;
    let queued = queue_events(&mut store)?;
    let record = queued
        .iter()
        .find(|row| row.entity == "record")
        .ok_or("Missing queued record")?;
    let event = queued
        .iter()
        .find(|row| row.entity == "event")
        .ok_or("Missing queued event")?;
    let batch = [record.clone(), event.clone()];
    let valid_record = publication("record", &record.entity_id, "accepted", 1);
    let crossed = push_body(&[
        valid_record.clone(),
        publication("record", &event.entity_id, "accepted", 2),
    ])?;
    let error = apply_push_reply(&mut store, &batch, &crossed)
        .err()
        .ok_or("Crossed types accepted")?;
    assert_eq!(error.downcast::<SyncError>()?.code, "bad_response");
    store.close()?;

    let mut store = Store::open(&db)?;
    for item in &batch {
        assert_eq!(
            stored_outbox(&db, item.outbox_id)?,
            ("pending".into(), 0, None, item.payload.clone())
        );
    }
    let correct = push_body(&[
        valid_record,
        publication("event", &event.entity_id, "accepted", 2),
    ])?;
    apply_push_reply(&mut store, &batch, &correct)?;
    for item in &batch {
        assert_eq!(
            stored_outbox(&db, item.outbox_id)?,
            ("synced".into(), 1, None, item.payload.clone())
        );
    }
    Ok(())
}
