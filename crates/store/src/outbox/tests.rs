use crate::{
    OutboxItem, PulledChange, Store, StoreError, api::RaiseEventInput, records::PullCheckpoint,
};
use pulsys_core::{record::EventKind, time::Timestamp};
use rusqlite::OptionalExtension;
use serde_json::json;
use std::error::Error;

type TestResult<T = ()> = Result<T, Box<dyn Error>>;
type OutboxStatus = (String, i64, Option<String>);

const AT: Timestamp = Timestamp::from_millis(1_800_000_000_000);
const CHECKPOINT: PullCheckpoint<'static> = PullCheckpoint {
    astronaut_id: "12345678-1234-4123-8123-000000000001",
    cursor: None,
    last_seq: 0,
};

fn install_local_profile(store: &mut Store) -> TestResult {
    store.upsert_profile(
        &json!({
            "astronaut": {"astronaut_id": CHECKPOINT.astronaut_id},
            "medical_profile": {"profile_version": 1},
            "medical_conditions": [],
        }),
        false,
        AT,
    )?;
    Ok(())
}

fn queue_event(store: &mut Store) -> TestResult<OutboxItem> {
    let raised = store.raise_event(
        RaiseEventInput {
            kind: EventKind::FeelingReport,
            message: None,
            body_zone: None,
            occurred_at: None,
        },
        AT,
        "fixture",
    )?;
    Ok(store
        .pending_outbox(10)?
        .into_iter()
        .find(|item| item.entity_id == raised.event.event_id)
        .ok_or("Pending event missing")?)
}

fn outbox_status(store: &Store, id: i64) -> TestResult<OutboxStatus> {
    Ok(store.conn.query_row(
        "SELECT state, attempts, last_error FROM outbox WHERE outbox_id = ?1",
        [id],
        |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)),
    )?)
}

fn event_receipt(store: &Store, id: &str) -> TestResult<(i64, i64)> {
    Ok(store.conn.query_row(
        "SELECT seq, received_at FROM events WHERE event_id = ?1",
        [id],
        |row| Ok((row.get(0)?, row.get(1)?)),
    )?)
}

fn last_push_at(store: &Store) -> TestResult<Option<String>> {
    Ok(store
        .conn
        .query_row(
            "SELECT value FROM sync_state WHERE key = 'last_push_at'",
            [],
            |row| row.get(0),
        )
        .optional()?)
}

fn assert_conflict<T>(result: Result<T, StoreError>, field: &str) -> TestResult {
    let error = result.err().ok_or("Conflicting publication was accepted")?;
    assert_eq!(error.code, "conflict");
    assert_eq!(error.field.as_deref(), Some(field));
    Ok(())
}

#[test]
fn push_replay_and_late_rejections_preserve_the_first_acknowledgement() -> TestResult {
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("outbox.sqlite");
    let mut store = Store::open(&path)?;
    let event = queue_event(&mut store)?;
    store.mark_synced(event.outbox_id, 41, AT)?;
    let latest_event = queue_event(&mut store)?;
    let latest_at = AT.saturating_add_ms(2);
    store.mark_synced(latest_event.outbox_id, 42, latest_at)?;
    store.close()?;

    let mut store = Store::open(&path)?;
    store.mark_synced(event.outbox_id, 41, AT)?;
    assert_conflict(store.mark_synced(event.outbox_id, 43, AT), "seq")?;
    assert_conflict(
        store.mark_synced(event.outbox_id, 41, AT.saturating_add_ms(1)),
        "received_at",
    )?;
    for retryable in [true, false] {
        store.mark_failed(event.outbox_id, "delayed rejection", retryable)?;
    }

    assert_eq!(event_receipt(&store, &event.entity_id)?, (41, AT.millis()));
    assert_eq!(
        outbox_status(&store, event.outbox_id)?,
        ("synced".into(), 1, None)
    );
    assert_eq!(last_push_at(&store)?, Some(latest_at.to_rfc3339()));
    Ok(())
}

#[test]
fn push_after_pull_cannot_change_the_acknowledgement_or_queue() -> TestResult {
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("outbox.sqlite");
    let mut store = Store::open(&path)?;
    install_local_profile(&mut store)?;
    let event = queue_event(&mut store)?;
    let mut change = PulledChange {
        seq: 1,
        entity: event.entity,
        id: event.entity_id,
        payload: event.payload,
    };
    let fields = change
        .payload
        .as_object_mut()
        .ok_or("Missing event payload")?;
    fields.insert("astronaut_id".into(), json!(CHECKPOINT.astronaut_id));
    fields.insert("seq".into(), json!(1));
    fields.insert("received_at".into(), json!(AT));
    store.apply_journal_page(CHECKPOINT, std::slice::from_ref(&change), "pulled", AT)?;
    store.close()?;

    let mut store = Store::open(&path)?;
    store.mark_synced(event.outbox_id, 1, AT)?;
    assert_conflict(store.mark_synced(event.outbox_id, 2, AT), "seq")?;
    assert_conflict(
        store.mark_synced(event.outbox_id, 1, AT.saturating_add_ms(1)),
        "received_at",
    )?;
    store.mark_failed(event.outbox_id, "delayed rejection", true)?;

    assert_eq!(event_receipt(&store, &change.id)?, (1, AT.millis()));
    assert_eq!(
        outbox_status(&store, event.outbox_id)?,
        ("synced".into(), 0, None)
    );
    assert_eq!(last_push_at(&store)?, None);
    assert_eq!(store.get_cursor()?.as_deref(), Some("pulled"));
    Ok(())
}

#[test]
fn pull_cannot_reuse_an_events_push_sequence_for_another_record() -> TestResult {
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("outbox.sqlite");
    let mut store = Store::open(&path)?;
    install_local_profile(&mut store)?;
    let event = queue_event(&mut store)?;
    store.mark_synced(event.outbox_id, 1, AT)?;
    store.close()?;

    let mut store = Store::open(&path)?;
    let record_id = "11111111-1111-5111-8111-000000000001";
    let record = PulledChange {
        seq: 1,
        entity: "record".into(),
        id: record_id.into(),
        payload: json!({
            "astronaut_id": CHECKPOINT.astronaut_id,
            "record_id": record_id, "indicator": "heart_rate", "value": {"bpm": 70},
            "unit": "bpm", "measured_at": AT, "logged_at": AT, "source": "earth",
            "schema_version": 1, "seq": 1, "received_at": AT,
        }),
    };
    assert_conflict(
        store.apply_journal_page(CHECKPOINT, &[record], "colliding", AT),
        "seq",
    )?;

    let pulled_rows: i64 =
        store
            .conn
            .query_row("SELECT COUNT(*) FROM pulled_changes", [], |row| row.get(0))?;
    assert_eq!(pulled_rows, 0);
    assert_eq!(store.get_cursor()?, None);
    assert_eq!(event_receipt(&store, &event.entity_id)?, (1, AT.millis()));
    Ok(())
}

#[test]
fn unmaterialized_push_reserves_its_sequence_and_timestamp_across_reopen() -> TestResult {
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("outbox.sqlite");
    let mut store = Store::open(&path)?;
    store.conn.execute(
        "INSERT INTO outbox(entity, entity_id, payload_json, state, created_at)
         VALUES ('evaluation', 'evaluation-fixture', '{}', 'pending', ?1)",
        [AT.millis()],
    )?;
    let unmaterialized = store.conn.last_insert_rowid();
    store.mark_synced(unmaterialized, 1, AT)?;
    store.close()?;

    let mut store = Store::open(&path)?;
    store.mark_synced(unmaterialized, 1, AT)?;
    assert_conflict(store.mark_synced(unmaterialized, 2, AT), "seq")?;
    assert_conflict(
        store.mark_synced(unmaterialized, 1, AT.saturating_add_ms(1)),
        "received_at",
    )?;
    let event = queue_event(&mut store)?;
    assert_conflict(store.mark_synced(event.outbox_id, 1, AT), "seq")?;
    assert_eq!(
        outbox_status(&store, unmaterialized)?,
        ("synced".into(), 1, None)
    );
    assert_eq!(
        outbox_status(&store, event.outbox_id)?,
        ("pending".into(), 0, None)
    );
    Ok(())
}

#[test]
fn archived_pull_reserves_its_sequence_for_any_later_push() -> TestResult {
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("outbox.sqlite");
    let mut store = Store::open(&path)?;
    let analysis_id = "11111111-1111-5111-8111-000000000002";
    let analysis = PulledChange {
        seq: 1,
        entity: "analysis".into(),
        id: analysis_id.into(),
        payload: json!({
            "astronaut_id": CHECKPOINT.astronaut_id, "analysis_id": analysis_id,
            "schema_version": 1, "seq": 1, "received_at": AT,
        }),
    };
    store.apply_journal_page(CHECKPOINT, &[analysis], "analysis-page", AT)?;
    store.close()?;

    let mut store = Store::open(&path)?;
    let event = queue_event(&mut store)?;
    assert_conflict(store.mark_synced(event.outbox_id, 1, AT), "seq")?;
    assert_eq!(
        outbox_status(&store, event.outbox_id)?,
        ("pending".into(), 0, None)
    );
    Ok(())
}
