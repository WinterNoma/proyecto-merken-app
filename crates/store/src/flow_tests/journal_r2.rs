use super::{V, log, now, outbox_count, pulled_record, saved_id};
use crate::{
    OutboxItem, Scenario, Store,
    api::{ListRecordsInput, RaiseEventInput},
    records::{PullCheckpoint, PulledChange},
};
use pulsys_core::{catalog::Indicator, record::EventKind};
use serde_json::{Value, json};

const OWNER: &str = "12345678-1234-4123-8123-000000000001";
const OTHER_OWNER: &str = "12345678-1234-4123-8123-000000000002";
const START: PullCheckpoint<'_> = PullCheckpoint {
    astronaut_id: OWNER,
    cursor: None,
    last_seq: 0,
};

fn profile(astronaut_id: &str) -> Value {
    json!({
        "astronaut": {"astronaut_id": astronaut_id, "display_name": "Fictional crew"},
        "medical_profile": {"profile_version": 1},
        "medical_conditions": [],
    })
}

fn echo(outbox: OutboxItem, seq: i64) -> PulledChange {
    let mut payload = outbox.payload;
    payload["astronaut_id"] = json!(OWNER);
    payload["seq"] = json!(seq);
    payload["received_at"] = json!(now());
    PulledChange {
        seq,
        entity: outbox.entity,
        id: outbox.entity_id,
        payload,
    }
}

#[test]
fn pull_checks_full_origin_before_reconciling_the_outbox() {
    let mut store = Store::open_in_memory().unwrap();
    store.upsert_profile(&profile(OWNER), false, now()).unwrap();
    log(&mut store, Indicator::HeartRate, json!({"bpm": 72}), now());
    store
        .raise_event(
            RaiseEventInput {
                kind: EventKind::NeedHelp,
                message: None,
                body_zone: None,
                occurred_at: None,
            },
            now(),
            V,
        )
        .unwrap();
    let queue = store.pending_outbox(10).unwrap();
    let record = echo(
        queue
            .iter()
            .find(|item| item.entity == "record")
            .unwrap()
            .clone(),
        1,
    );
    let event = echo(
        queue
            .iter()
            .find(|item| item.entity == "event")
            .unwrap()
            .clone(),
        2,
    );

    for (row, key, value) in [
        (0, "external_id", json!("foreign-origin")),
        (1, "app_version", json!("changed")),
    ] {
        let mut changes = [record.clone(), event.clone()];
        changes[row].payload[key] = value;
        let conflict = store
            .apply_journal_page(START, &changes, "modified", now())
            .unwrap_err();
        assert_eq!(conflict.code, "conflict");
        assert_eq!(conflict.field.as_deref(), Some("payload"));
        assert_eq!(outbox_count(&store, "record"), 1);
        assert_eq!(outbox_count(&store, "event"), 1);
        assert!(store.get_cursor().unwrap().is_none());
    }

    assert_eq!(
        store
            .apply_journal_page(START, &[record, event], "exact", now())
            .unwrap(),
        0
    );
    assert_eq!(store.get_cursor().unwrap().as_deref(), Some("exact"));
    assert_eq!(outbox_count(&store, "record"), 0);
    assert_eq!(outbox_count(&store, "event"), 0);
}

#[test]
fn pull_rolls_back_demo_removal_on_failure_and_can_replace_it_with_real_data() {
    let mut store = Store::open_in_memory().unwrap();
    store.load_demo(Scenario::AlarmEvent, now(), V).unwrap();
    let original_profile = store.get_profile().unwrap().profile;
    let original_records = store.list_records(ListRecordsInput::default()).unwrap();
    let original_id = &original_records.first().unwrap().record_id;
    let mut real = pulled_record(original_id, 1, 70.0, None);
    real.payload["astronaut_id"] = json!(OWNER);
    let mut invalid = pulled_record("invalid-change", 2, 75.0, None);
    invalid.payload["astronaut_id"] = json!(OWNER);
    invalid.payload["value"] = json!({"bpm": "invalid"});
    assert!(
        store
            .apply_journal_page(START, &[real.clone(), invalid], "failed", now())
            .is_err()
    );
    assert!(store.get_cursor().unwrap().is_none());
    assert_eq!(store.get_profile().unwrap().profile, original_profile);
    let remaining = store.list_records(ListRecordsInput::default()).unwrap();
    assert_eq!(remaining.len(), original_records.len());
    assert!(remaining.iter().all(|row| row.is_demo));

    assert_eq!(
        store
            .apply_journal_page(START, &[real], "recovered", now())
            .unwrap(),
        1
    );
    assert!(store.get_profile().unwrap().profile.is_none());
    let remaining = store.list_records(ListRecordsInput::default()).unwrap();
    assert_eq!(remaining.len(), 1);
    assert_eq!(&remaining[0].record_id, original_id);
    assert!(!remaining[0].is_demo);
    assert!(store.load_scenario(Scenario::Routine, now(), V).is_err());
}

#[test]
fn profile_cannot_change_the_bound_owner_after_reopening() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("journal-owner.sqlite");
    let mut store = Store::open(&path).unwrap();
    let mut record = pulled_record("original", 1, 70.0, None);
    record.payload["astronaut_id"] = json!(OWNER);
    store
        .apply_journal_page(START, &[record], "first", now())
        .unwrap();
    store.upsert_profile(&profile(OWNER), false, now()).unwrap();
    store.close().unwrap();

    let mut store = Store::open(&path).unwrap();
    let conflict = store
        .upsert_profile(&profile(OTHER_OWNER), false, now())
        .unwrap_err();
    assert_eq!(conflict.code, "conflict");
    assert_eq!(store.get_profile().unwrap().profile, Some(profile(OWNER)));
    let demo_conflict = store
        .upsert_profile(&profile(OTHER_OWNER), true, now())
        .unwrap_err();
    assert_eq!(demo_conflict.code, "real_data_present");
    assert_eq!(store.get_cursor().unwrap().as_deref(), Some("first"));
}

#[test]
fn pull_does_not_assign_anonymous_local_records_to_the_requested_owner() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("unassigned.sqlite");
    let mut store = Store::open(&path).unwrap();
    let real = log(&mut store, Indicator::HeartRate, json!({"bpm": 72}), now());
    store.close().unwrap();
    let mut store = Store::open(&path).unwrap();
    let change = store
        .upsert_profile(&profile(OWNER), false, now())
        .unwrap_err();
    assert_eq!(change.code, "conflict");
    assert!(store.get_profile().unwrap().profile.is_none());
    let mut incoming = pulled_record("remote", 1, 70.0, None);
    incoming.payload["astronaut_id"] = json!(OWNER);
    let conflict = store
        .apply_journal_page(START, &[incoming], "first", now())
        .unwrap_err();
    assert_eq!(conflict.field.as_deref(), Some("astronaut_id"));
    assert!(store.get_cursor().unwrap().is_none());
    let remaining = store.list_records(ListRecordsInput::default()).unwrap();
    assert_eq!(remaining.len(), 1);
    assert_eq!(remaining[0].record_id, saved_id(&real));
    assert_eq!(outbox_count(&store, "record"), 1);
}

#[test]
fn first_event_keeps_its_owner_before_the_first_pull() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("event-owner.sqlite");
    let mut store = Store::open(&path).unwrap();
    store.upsert_profile(&profile(OWNER), false, now()).unwrap();
    let event = store
        .raise_event(
            RaiseEventInput {
                kind: EventKind::FeelingReport,
                message: None,
                body_zone: None,
                occurred_at: None,
            },
            now(),
            V,
        )
        .unwrap()
        .event;
    store.close().unwrap();
    let mut store = Store::open(&path).unwrap();
    store.upsert_profile(&profile(OWNER), false, now()).unwrap();
    let change = store
        .upsert_profile(&profile(OTHER_OWNER), false, now())
        .unwrap_err();
    assert_eq!(change.code, "conflict");
    let other = PullCheckpoint {
        astronaut_id: OTHER_OWNER,
        ..START
    };
    let mut row = pulled_record("other", 1, 76., None);
    row.payload["astronaut_id"] = json!(OTHER_OWNER);
    assert!(
        store
            .apply_journal_page(other, &[row], "foreign", now())
            .is_err()
    );
    assert_eq!(store.get_profile().unwrap().profile, Some(profile(OWNER)));
    assert_eq!(
        store.pending_outbox(1).unwrap()[0].entity_id,
        event.event_id
    );
    assert!(
        store
            .list_records(ListRecordsInput::default())
            .unwrap()
            .is_empty()
    );
    assert!(store.get_cursor().unwrap().is_none());
}
