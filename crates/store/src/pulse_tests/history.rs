use super::{TestResult, VERSION, counts, draft, failure, now, saved};
use crate::{
    PulledChange, Store,
    api::{CorrectRecordInput, ListRecordsInput, LogResult},
    pulse::{PreparedPulse, PulseDraft, PulsePoint},
    record_graph::{VALID_RECORD_FUNCTION, correction_root, valid_record_from_sql, winning_record},
};
use pulsys_core::{catalog::BodyZone, time::Timestamp};
use rusqlite::functions::FunctionFlags;
use serde_json::json;
use std::sync::{
    Arc,
    atomic::{AtomicUsize, Ordering},
};

fn pull_pulse(store: &mut Store, id: &str, replaces: Option<&str>, seq: i64) -> TestResult {
    let at = now().saturating_add_ms((seq - 4) * 1_000);
    let change = PulledChange {
        seq,
        entity: "record".into(),
        id: id.into(),
        payload: json!({
            "record_id": id,
            "indicator": "heart_rate",
            "value": {"bpm": 73.0},
            "unit": "bpm",
            "source": "earth",
            "measured_at": at,
            "logged_at": at,
            "received_at": now(),
            "replaces": replaces,
            "schema_version": 1,
            "seq": seq,
        }),
    };
    assert_eq!(
        store.apply_pull_page(&[change], &format!("cursor-{id}"), now())?,
        1
    );
    Ok(())
}

fn winner_ids(points: &[PulsePoint]) -> Vec<(&str, &str)> {
    points
        .iter()
        .map(|point| (point.record_id.as_str(), point.root_id.as_str()))
        .collect()
}

fn correction_of_c(number: u32) -> PulseDraft {
    PulseDraft {
        replaces: Some("C".into()),
        ..draft(number)
    }
}

fn restore_orphan_correction(store: &Store) -> Result<PreparedPulse, Box<dyn std::error::Error>> {
    let action = store.prepare_pulse(draft(1), now())?;
    // La preparación anterior permitía guardar replaces con una raíz pendiente de resolver.
    let mut persisted = serde_json::to_value(action)?;
    *persisted
        .get_mut("replaces")
        .ok_or("Expected a replaces field")? = json!("C");
    Ok(serde_json::from_value(persisted)?)
}

#[test]
fn orphan_correction_is_rejected_before_its_ancestor_arrives() -> TestResult {
    let mut store = Store::open_in_memory()?;
    pull_pulse(&mut store, "C", Some("B"), 3)?;
    let before = store.effective_pulse_history(None, None, None)?;
    assert_eq!(winner_ids(&before), [("C", "C")]);
    let restored = restore_orphan_correction(&store)?;
    let changes_before = store.conn.total_changes();

    let attempt = store.confirm_pulse(restored, || Ok(now()), VERSION);
    assert_eq!(counts(&store.conn)?, (1, 0, 0));
    assert_eq!(store.conn.total_changes(), changes_before);
    let confirm_error = failure(attempt)?;
    let prepare_error = store
        .prepare_pulse(correction_of_c(1), now())
        .err()
        .ok_or("Expected an unresolved correction root")?;
    for error in [confirm_error, prepare_error] {
        assert_eq!(error.code, "unresolved_root");
        assert_eq!(error.field.as_deref(), Some("replaces"));
    }
    assert_eq!(store.effective_pulse_history(None, None, None)?, before);
    Ok(())
}

#[test]
fn out_of_order_corrections_share_the_resolved_root() -> TestResult {
    let mut store = Store::open_in_memory()?;
    pull_pulse(&mut store, "A", None, 1)?;
    pull_pulse(&mut store, "C", Some("B"), 3)?;
    let before = store.effective_pulse_history(None, None, None)?;
    assert_eq!(winner_ids(&before), [("C", "C"), ("A", "A")]);
    let stale = restore_orphan_correction(&store)?;

    pull_pulse(&mut store, "B", Some("A"), 2)?;
    let cached_root: String = store.conn.query_row(
        "SELECT root_id FROM records WHERE record_id = 'C'",
        [],
        |row| row.get(0),
    )?;
    assert_eq!(cached_root, "B");
    let linked = store.effective_pulse_history(None, None, None)?;
    assert_eq!(winner_ids(&linked), [("C", "A")]);
    let error = failure(store.confirm_pulse(stale, || Ok(now()), VERSION))?;
    assert_eq!(error.code, "action_expired");
    assert_eq!(counts(&store.conn)?, (3, 0, 0));

    let ready = store.prepare_pulse(correction_of_c(2), now())?;
    let receipt = saved(store.confirm_pulse(ready, || Ok(now()), VERSION)?)?;
    assert_eq!(receipt.replaces.as_deref(), Some("C"));
    assert_eq!(receipt.root_id, "A");
    let effective = store.effective_pulse_history(None, None, None)?;
    assert_eq!(
        winner_ids(&effective),
        [(receipt.record_id.as_str(), receipt.root_id.as_str())],
    );
    let old_interval = store.effective_pulse_history(
        None,
        Some(Timestamp::from_millis(now().millis() - 1)),
        None,
    )?;
    assert!(old_interval.is_empty());
    assert_eq!(counts(&store.conn)?, (4, 1, 1));
    Ok(())
}

#[test]
fn an_indicator_change_cannot_hide_an_original_pulse() -> TestResult {
    let mut store = Store::open_in_memory()?;
    pull_pulse(&mut store, "A", None, 1)?;
    store.conn.execute_batch(
        r#"INSERT INTO records(record_id, indicator, value_json, unit, measured_at, logged_at,
                               source, replaces, root_id, seq, is_demo)
           SELECT 'wrong-indicator', 'mood', '{"score":5}', 'score_0_10', measured_at + 1000,
                  logged_at + 1000, 'earth', 'A', 'A', 2, 0 FROM records WHERE record_id = 'A';"#,
    )?;
    let status = store.status(now(), VERSION)?;
    let pulse = status
        .indicators
        .iter()
        .find(|eval| eval.indicator == "heart_rate")
        .ok_or("Expected a heart rate evaluation")?;
    assert_eq!(pulse.input_record_ids, ["A"]);

    pull_pulse(&mut store, "C", Some("wrong-indicator"), 3)?;
    let points = store.effective_pulse_history(None, None, None)?;
    assert_eq!(winner_ids(&points), [("C", "C"), ("A", "A")]);
    let records = store.list_records(ListRecordsInput::default())?;
    assert_eq!(
        records
            .iter()
            .map(|r| r.root_id.as_str())
            .collect::<Vec<_>>(),
        ["C", "wrong-indicator", "A"]
    );
    assert_eq!(
        records.first().and_then(|r| r.replaces.as_deref()),
        Some("wrong-indicator")
    );
    let error = store
        .prepare_pulse(correction_of_c(4), now())
        .err()
        .ok_or("Expected an unresolved correction root")?;
    assert_eq!(error.code, "unresolved_root");
    assert_eq!(error.field.as_deref(), Some("replaces"));
    Ok(())
}

#[test]
fn demo_pulse_edges_cannot_hide_or_join_real_readings() -> TestResult {
    let mut store = Store::open_in_memory()?;
    pull_pulse(&mut store, "A", None, 1)?;
    pull_pulse(&mut store, "B", Some("A"), 2)?;
    pull_pulse(&mut store, "C", Some("B"), 3)?;
    store
        .conn
        .execute("UPDATE records SET is_demo = 1 WHERE record_id = 'B'", [])?;

    let interval_end = now().saturating_add_ms(-3000);
    let points = store.effective_pulse_history(None, Some(interval_end), Some(1))?;
    assert_eq!(winner_ids(&points), [("A", "A")]);
    let points = store.effective_pulse_history(None, None, None)?;
    assert_eq!(winner_ids(&points), [("C", "C"), ("B", "B"), ("A", "A")]);
    let records = store.list_records(ListRecordsInput::default())?;
    assert_eq!(
        records
            .iter()
            .map(|r| r.root_id.as_str())
            .collect::<Vec<_>>(),
        ["C", "B", "A"]
    );
    Ok(())
}

#[test]
fn symptom_corrections_cannot_cross_zones_or_use_inconsistent_rows() -> TestResult {
    let mut store = Store::open_in_memory()?;
    store.conn.execute_batch(
        r#"INSERT INTO records(record_id, indicator, body_zone, value_json, unit, measured_at,
                               logged_at, source, replaces, root_id, is_demo)
           VALUES
             ('head', 'symptom', 'head', '{"body_zone":"head","score":2}',
              'score_0_10', 1000, 1000, 'form', NULL, 'head', 0),
             ('neck', 'symptom', 'neck', '{"body_zone":"neck","score":2}',
              'score_0_10', 1100, 1100, 'form', 'head', 'head', 0),
             ('inconsistent', 'symptom', 'head', '{"body_zone":"neck","score":2}',
              'score_0_10', 1200, 1200, 'form', 'head', 'head', 0),
             ('after-inconsistent', 'symptom', 'head', '{"body_zone":"head","score":2}',
              'score_0_10', 1300, 1300, 'form', 'inconsistent', 'head', 0);"#,
    )?;

    let history = store.list_records(ListRecordsInput::default())?;
    assert_eq!(
        history
            .iter()
            .map(|r| (r.record_id.as_str(), r.root_id.as_str(), r.body_zone))
            .collect::<Vec<_>>(),
        [
            (
                "after-inconsistent",
                "after-inconsistent",
                Some(BodyZone::Head)
            ),
            ("neck", "neck", Some(BodyZone::Neck)),
            ("head", "head", Some(BodyZone::Head)),
        ]
    );
    let status = store.status(Timestamp::from_millis(1300), VERSION)?;
    assert!(
        status
            .symptoms
            .iter()
            .any(|e| e.body_zone == Some(BodyZone::Head))
    );
    assert!(
        status
            .symptoms
            .iter()
            .any(|e| e.body_zone == Some(BodyZone::Neck))
    );
    for id in ["neck", "inconsistent", "after-inconsistent"] {
        assert_eq!(correction_root(&store.conn, id)?, None, "{id}");
    }
    assert_eq!(
        winning_record(&store.conn, "head")?.as_deref(),
        Some("head")
    );

    let before = counts(&store.conn)?;
    let changes_before = store.conn.total_changes();
    let rejected = store.correct_record(
        CorrectRecordInput {
            replaces: "neck".into(),
            value: json!({"body_zone": "neck", "score": 3}),
            measured_at: None,
            note: None,
            confirm_warnings: true,
        },
        Timestamp::from_millis(1400),
        VERSION,
    );
    let error = rejected
        .err()
        .ok_or("A correction through the wrong zone must be rejected")?;
    assert_eq!(error.code, "unresolved_root");
    assert_eq!(error.field.as_deref(), Some("replaces"));
    assert_eq!(counts(&store.conn)?, before);
    assert_eq!(store.conn.total_changes(), changes_before);

    store.conn.execute_batch(
        "UPDATE records SET replaces = NULL WHERE record_id = 'inconsistent';
         UPDATE records SET is_demo = 2 WHERE record_id = 'head';",
    )?;
    assert_eq!(winning_record(&store.conn, "inconsistent")?, None);
    assert_eq!(winning_record(&store.conn, "head")?, None);
    Ok(())
}

#[test]
fn legacy_correction_uses_the_root_resolved_after_an_out_of_order_pull() -> TestResult {
    let mut store = Store::open_in_memory()?;
    pull_pulse(&mut store, "C", Some("B"), 3)?;
    pull_pulse(&mut store, "A", None, 1)?;
    pull_pulse(&mut store, "B", Some("A"), 2)?;

    let LogResult::Saved { record, .. } = store.correct_record(
        CorrectRecordInput {
            replaces: "C".into(),
            value: json!({"bpm": 76}),
            measured_at: None,
            note: None,
            confirm_warnings: true,
        },
        now(),
        VERSION,
    )?
    else {
        return Err("A correction through the recovered ancestor must be saved".into());
    };
    let stored_root: String = store.conn.query_row(
        "SELECT root_id FROM records WHERE record_id = ?1",
        [&record.record_id],
        |row| row.get(0),
    )?;
    assert_eq!(stored_root, "A");
    assert_eq!(record.root_id, "A");
    assert_eq!(record.replaces.as_deref(), Some("C"));
    let effective = store.effective_pulse_history(None, None, None)?;
    assert_eq!(winner_ids(&effective), [(record.record_id.as_str(), "A")]);
    Ok(())
}

#[test]
fn history_limit_stops_candidate_validation() -> TestResult {
    let store = Store::open_in_memory()?;
    store.conn.execute_batch(
        r#"WITH RECURSIVE numbers(n) AS (
            VALUES (1) UNION ALL SELECT n + 1 FROM numbers WHERE n < 2004
        )
        INSERT INTO records(record_id, indicator, value_json, unit, measured_at, logged_at,
                            source, root_id, is_demo)
        SELECT 'pulse-' || n, 'heart_rate', '{"bpm":73}', 'bpm', n, n,
               'form', 'pulse-' || n, 0 FROM numbers;"#,
    )?;
    let validations = Arc::new(AtomicUsize::new(0));
    let calls = Arc::clone(&validations);
    store.conn.create_scalar_function(
        VALID_RECORD_FUNCTION,
        4,
        FunctionFlags::SQLITE_UTF8,
        move |context| {
            calls.fetch_add(1, Ordering::Relaxed);
            valid_record_from_sql(context)
        },
    )?;

    let result = store.effective_pulse_history(None, None, Some(1))?;
    assert_eq!(winner_ids(&result), [("pulse-2004", "pulse-2004")]);
    assert_eq!(validations.load(Ordering::Relaxed), 1);

    validations.store(0, Ordering::Relaxed);
    let result = store.effective_pulse_history(None, None, Some(2_001))?;
    assert_eq!(result.len(), 2_000);
    assert_eq!(
        result.first().map(|point| point.record_id.as_str()),
        Some("pulse-2004"),
    );
    assert_eq!(
        result.last().map(|point| point.record_id.as_str()),
        Some("pulse-5"),
    );
    assert_eq!(validations.load(Ordering::Relaxed), 2_000);
    Ok(())
}
