use super::*;
use crate::{Scenario, pulse::PulseDraft, records::err};
use std::{
    sync::{Arc, Barrier},
    thread,
};

#[test]
fn pulse_records_and_events_share_the_normalized_key_namespace() -> TestResult {
    let mut store = Store::open_in_memory()?;
    let pulse = |number| PulseDraft {
        key: key(number).replace('-', ""),
        bpm: 73.5,
        measured_at_ms: NOW_MS,
        note: None,
        replaces: None,
    };
    let old = store.prepare_pulse(pulse(10), now())?;
    store.confirm_pulse(old, || Ok(now()), VERSION)?;
    let record = store.prepare_action(temperature(10), now())?;
    let help = store
        .prepare_action(event(10, EventKind::NeedHelp), now())?
        .approve();
    for colliding in [record, help] {
        let conflict = rejected(store.confirm_action(colliding, || Ok(now()), VERSION))?;
        assert_eq!(conflict.code, "idempotency_conflict");
        assert_eq!(conflict.field.as_deref(), Some("key"));
    }

    let help = store
        .prepare_action(event(11, EventKind::NeedHelp), now())?
        .approve();
    saved(store.confirm_action(help, || Ok(now()), VERSION)?)?;
    let old = store.prepare_pulse(pulse(11), now())?;
    let conflict = rejected(store.confirm_pulse(old, || Ok(now()), VERSION))?;
    assert_eq!(conflict.code, "idempotency_conflict");
    let record = store.prepare_action(temperature(11), now())?;
    let conflict = rejected(store.confirm_action(record, || Ok(now()), VERSION))?;
    assert_eq!(conflict.code, "idempotency_conflict");
    assert_eq!(counts(&store)?, (1, 1, 2, 2));
    Ok(())
}

#[test]
fn event_receipt_failure_rolls_back_outbox_and_demo_cleanup() -> TestResult {
    let mut store = Store::open_in_memory()?;
    store.load_demo(Scenario::AlarmEvent, now(), VERSION)?;
    let before = counts(&store)?;
    let timeline = store.list_events(10)?;
    let fictional_event = timeline
        .first()
        .ok_or("Expected a DEMO event")?
        .event_id
        .clone();
    let action = store
        .prepare_action(event(1, EventKind::NeedHelp), now())?
        .approve();
    store.conn.execute_batch(
        "CREATE TRIGGER fail_manual_receipt BEFORE INSERT ON pulse_operations
         BEGIN SELECT RAISE(ABORT, 'fixture'); END;",
    )?;
    let error = rejected(store.confirm_action(action.clone(), || Ok(now()), VERSION))?;
    assert_eq!(error.code, "storage_error");
    assert_eq!(counts(&store)?, before);
    assert!(store.get_profile()?.is_demo);
    let timeline = store.list_events(10)?;
    assert_eq!(
        timeline.first().map(|event| &event.event_id),
        Some(&fictional_event)
    );

    store
        .conn
        .execute_batch("DROP TRIGGER fail_manual_receipt")?;
    let receipt = saved(store.confirm_action(action, || Ok(now()), VERSION)?)?;
    assert!(!receipt.is_demo);
    assert_eq!(counts(&store)?, (0, 1, 1, 1));
    Ok(())
}

#[test]
fn concurrent_retries_after_a_lost_response_keep_the_original_record_receipt() -> TestResult {
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("manual.sqlite3");
    let mut first = Store::open(&path)?;
    let mut second = Store::open(&path)?;
    let prepared = first.prepare_action(temperature(1), now())?;
    let restored: PreparedAction = serde_json::from_str(&serde_json::to_string(&prepared)?)?;
    let gate = Arc::new(Barrier::new(2));
    let other_gate = Arc::clone(&gate);
    let left = thread::spawn(move || {
        gate.wait();
        first.confirm_action(prepared, || Ok(now()), VERSION)
    });
    let right_action = restored.clone();
    let right = thread::spawn(move || {
        other_gate.wait();
        second.confirm_action(right_action, || Ok(now()), VERSION)
    });
    let first_receipt = saved(left.join().map_err(|_| "First confirmation unwound")??)?;
    let second_receipt = saved(right.join().map_err(|_| "Second confirmation unwound")??)?;
    assert_eq!(first_receipt, second_receipt);

    let mut reopened = Store::open(&path)?;
    let recovered = reopened.confirm_action(
        restored,
        || {
            Err(err(
                "clock_fixture",
                "now",
                "Replay must not query the clock",
            ))
        },
        "0.2.0",
    )?;
    assert_eq!(saved(recovered)?, first_receipt);
    assert_eq!(counts(&reopened)?, (1, 0, 1, 1));
    Ok(())
}
