use super::{
    FIXTURE_SOURCE, GENESIS_PREV_HASH, HEARTBEAT_MS, LIVE_SOURCE, ListTelemetryInput,
    MIN_CHANGE_INTERVAL_MS, RecordTelemetryInput, RecordTelemetryResult, TelemetryReadingInput,
    list_telemetry_in, record_fixture_in,
};
use crate::{ExportInput, Store, StoreError};
use pulsys_core::time::Timestamp;
use rusqlite::{Connection, params};
use serde_json::{Value, json};

const V: &str = "0.1.0";
const LEGACY_KEY: &str = "fixture:ground:41";
const LEGACY_HASH: &str = "32a77bddd0ec451fb33173716bcfe444537ea0c2e09795fe85742be039105078";
const FIXTURE_KEY: &str = "fixture:ground:42";
const FIXTURE_HASH: &str = "b0c179c6fce74b1d44b51880a6616894403ac27b3e786b2b5e3e6b2ecf16174b";
type TestResult<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn t(offset_ms: i64) -> Timestamp {
    Timestamp::from_millis(1_800_000_000_000 + offset_ms)
}

fn pulse(key: &str, bpm: Value) -> TelemetryReadingInput {
    TelemetryReadingInput {
        astronaut_key: key.into(),
        astronaut_name: "Tripulante ficticio Ñ".into(),
        indicator: "heart_rate".into(),
        value: json!({"bpm": bpm}),
        unit: "bpm".into(),
    }
}

fn variability(key: &str) -> TelemetryReadingInput {
    TelemetryReadingInput {
        astronaut_key: key.into(),
        astronaut_name: "Tripulante ficticio secundario".into(),
        indicator: "hrv".into(),
        value: json!({"ms": 55}),
        unit: "ms".into(),
    }
}

fn list_input(key: &str) -> ListTelemetryInput {
    ListTelemetryInput {
        astronaut_key: key.into(),
        ..Default::default()
    }
}

fn insert_legacy_reading(conn: &Connection) -> TestResult<i64> {
    conn.execute(
        "INSERT INTO telemetry_readings (astronaut_key, astronaut_name, indicator,
             value_json, unit, observed_at, batch_id, source, app_version, prev_hash, row_hash)
         VALUES(?1, 'Tripulante anterior', 'heart_rate', '{\"bpm\":70}', 'bpm', ?2,
             'legacy-batch', 'live_api', ?3, ?4, ?5)",
        params![LEGACY_KEY, t(0).millis(), V, GENESIS_PREV_HASH, LEGACY_HASH],
    )?;
    let id = conn.last_insert_rowid();
    conn.execute(
        "INSERT INTO telemetry_heads(astronaut_key, indicator, last_reading_id, last_hash, count)
         VALUES(?1, 'heart_rate', ?2, ?3, 1)",
        params![LEGACY_KEY, id, LEGACY_HASH],
    )?;
    Ok(id)
}

fn append_fixture(
    store: &mut Store,
    readings: &[TelemetryReadingInput],
    offset_ms: i64,
    batch: &str,
) -> Result<RecordTelemetryResult, StoreError> {
    let tx = store.conn.transaction()?;
    let result = record_fixture_in(&tx, readings, t(offset_ms), V, batch)?;
    tx.commit()?;
    Ok(result)
}

fn require_rejection(result: Result<RecordTelemetryResult, StoreError>, field: &str) -> TestResult {
    let error = result.err().ok_or("expected an invalid telemetry batch")?;
    assert_eq!(error.code, "invalid_value");
    assert_eq!(error.field.as_deref(), Some(field));
    Ok(())
}

#[test]
fn legacy_v6_reserved_key_still_lists_and_verifies_and_blocks_fixture() -> TestResult {
    let directory = tempfile::tempdir()?;
    let path = directory.path().join("reserved-legacy.sqlite");
    let store = Store::open(&path)?;
    let legacy_id = insert_legacy_reading(&store.conn)?;
    store.close()?;

    let mut store = Store::open(&path)?;
    let version: i64 = store
        .conn
        .pragma_query_value(None, "user_version", |row| row.get(0))?;
    assert_eq!(version, 6);
    let legacy_rows = store.list_telemetry(list_input(LEGACY_KEY))?;
    let [legacy] = legacy_rows.as_slice() else {
        return Err("expected a single legacy row".into());
    };
    assert_eq!(legacy.source, LIVE_SOURCE);
    assert_eq!(legacy.row_hash, LEGACY_HASH);
    assert!(store.verify_telemetry(None)?.ok);

    let tx = store.conn.transaction()?;
    let result = record_fixture_in(
        &tx,
        &[pulse(FIXTURE_KEY, json!(72)), variability(LEGACY_KEY)],
        t(HEARTBEAT_MS),
        V,
        "fixture-on-legacy",
    );
    require_rejection(result, "readings[1].astronaut_key")?;
    tx.commit()?;

    assert!(store.list_telemetry(list_input(FIXTURE_KEY))?.is_empty());
    assert_eq!(store.list_telemetry(list_input(LEGACY_KEY))?, legacy_rows);
    let verified = store.verify_telemetry(None)?;
    assert!(verified.ok);
    assert_eq!(verified.checked_through_reading_id, Some(legacy_id));
    assert_eq!((verified.checked, verified.series_checked), (1, 1));
    Ok(())
}

#[test]
fn fixture_origin_prevents_an_atomic_live_batch_using_its_key() -> TestResult {
    let mut store = Store::open_in_memory()?;
    append_fixture(&mut store, &[pulse(FIXTURE_KEY, json!(72))], 0, "fixture")?;
    let before = store.list_telemetry(list_input(FIXTURE_KEY))?;

    let result = store.record_telemetry(
        RecordTelemetryInput {
            readings: vec![pulse("lone-live", json!(68)), variability(FIXTURE_KEY)],
        },
        t(HEARTBEAT_MS),
        V,
    );
    require_rejection(result, "readings[1].astronaut_key")?;

    assert!(store.list_telemetry(list_input("lone-live"))?.is_empty());
    assert_eq!(store.list_telemetry(list_input(FIXTURE_KEY))?, before);
    let verified = store.verify_telemetry(None)?;
    assert!(verified.ok);
    assert_eq!((verified.checked, verified.series_checked), (1, 1));
    Ok(())
}

#[test]
fn fixture_batch_requires_canonical_ids_and_one_to_sixty_four_readings() -> TestResult {
    let mut store = Store::open_in_memory()?;
    for key in [
        "local-profile",
        "fixture:ground:",
        "fixture:ground:0",
        "fixture:ground:01",
        "fixture:ground:-1",
        "fixture:ground:+1",
        "fixture:ground:1 ",
        "fixture:ground:１",
        "fixture:ground:9223372036854775808",
    ] {
        require_rejection(
            append_fixture(&mut store, &[variability(key)], 0, "invalid"),
            "readings[0].astronaut_key",
        )?;
    }
    let mut readings = (1..=63)
        .map(|id| variability(&format!("fixture:ground:{id}")))
        .collect::<Vec<_>>();
    let max_key = format!("fixture:ground:{}", i64::MAX);
    readings.push(variability(&max_key));
    require_rejection(append_fixture(&mut store, &[], 0, "empty"), "readings")?;
    let mut oversized = readings.clone();
    oversized.push(variability("fixture:ground:64"));
    require_rejection(
        append_fixture(&mut store, &oversized, 0, "oversized"),
        "readings",
    )?;
    assert_eq!(store.verify_telemetry(None)?.checked, 0);

    let result = append_fixture(&mut store, &readings, 0, "max-batch")?;
    assert_eq!((result.stored, result.skipped), (64, 0));
    assert_eq!(store.list_telemetry(list_input(&max_key))?.len(), 1);
    Ok(())
}

#[test]
fn fixture_deduplicates_until_change_interval_and_keeps_exact_heartbeat() -> TestResult {
    let mut store = Store::open_in_memory()?;
    let tx = store.conn.transaction()?;
    let initial = record_fixture_in(
        &tx,
        &[pulse(FIXTURE_KEY, json!(72))],
        t(0),
        V,
        "fixture-baseline",
    )?;
    let rows = list_telemetry_in(&tx, list_input(FIXTURE_KEY))?;
    let [baseline] = rows.as_slice() else {
        return Err("expected the fixture baseline in its transaction".into());
    };
    assert_eq!(baseline.source, FIXTURE_SOURCE);
    assert_eq!(baseline.row_hash, FIXTURE_HASH);
    assert_eq!((initial.stored, initial.skipped), (1, 0));
    tx.commit()?;

    for (offset_ms, value, stored, skipped) in [
        (MIN_CHANGE_INTERVAL_MS - 1, json!(74), 0, 1),
        (MIN_CHANGE_INTERVAL_MS, json!(74), 1, 0),
        (MIN_CHANGE_INTERVAL_MS + HEARTBEAT_MS - 1, json!(74.0), 0, 1),
        (MIN_CHANGE_INTERVAL_MS + HEARTBEAT_MS, json!(74), 1, 0),
    ] {
        let batch = format!("fixture-{offset_ms}");
        let result = append_fixture(&mut store, &[pulse(FIXTURE_KEY, value)], offset_ms, &batch)?;
        assert_eq!((result.stored, result.skipped), (stored, skipped));
        assert_eq!(result.batch_id, batch);
    }
    let current_rows = store.list_telemetry(list_input(FIXTURE_KEY))?;
    let [heartbeat, changed, baseline] = current_rows.as_slice() else {
        return Err("expected the baseline, change, and heartbeat".into());
    };
    assert_eq!(changed.prev_hash, baseline.row_hash);
    assert_eq!(heartbeat.prev_hash, changed.row_hash);
    assert_eq!(
        heartbeat.observed_at,
        t(MIN_CHANGE_INTERVAL_MS + HEARTBEAT_MS)
    );
    let verified = store.verify_telemetry(Some(FIXTURE_KEY.into()))?;
    assert!(verified.ok);
    assert_eq!((verified.checked, verified.series_checked), (3, 1));
    Ok(())
}

#[test]
fn fixture_verification_rejects_name_edits_and_source_swaps() -> TestResult {
    for update in [
        "UPDATE telemetry_readings SET astronaut_name = 'Nombre alterado' WHERE reading_id = 2",
        "UPDATE telemetry_readings SET source = 'live_api' WHERE reading_id = 2",
        "UPDATE telemetry_readings SET source = 'unknown' WHERE reading_id = 2",
    ] {
        let mut store = Store::open_in_memory()?;
        let sample = pulse(FIXTURE_KEY, json!(72));
        append_fixture(&mut store, std::slice::from_ref(&sample), 0, "initial")?;
        append_fixture(&mut store, &[sample], HEARTBEAT_MS, "heartbeat")?;
        assert!(store.verify_telemetry(None)?.ok);
        store
            .conn
            .execute_batch("DROP TRIGGER telemetry_readings_no_update")?;
        store.conn.execute(update, [])?;

        let verified = store.verify_telemetry(None)?;
        assert!(!verified.ok);
        assert_eq!(verified.first_bad_reading_id, Some(2));
        assert_eq!(verified.problem.as_deref(), Some("hash_mismatch"));
    }
    Ok(())
}

#[test]
fn verify_detects_mixed_origins_with_individually_valid_series() -> TestResult {
    let mut store = Store::open_in_memory()?;
    append_fixture(
        &mut store,
        &[variability(LEGACY_KEY)],
        0,
        "separate-fixture",
    )?;
    let live_id = insert_legacy_reading(&store.conn)?;

    let verified = store.verify_telemetry(Some(LEGACY_KEY.into()))?;
    assert!(!verified.ok);
    assert_eq!(verified.first_bad_reading_id, Some(live_id));
    assert_eq!(verified.problem.as_deref(), Some("hash_mismatch"));
    assert_eq!((verified.checked, verified.series_checked), (2, 2));
    Ok(())
}

#[test]
fn telemetry_report_verifies_both_sources_and_filters_fixture_history() -> TestResult {
    let mut store = Store::open_in_memory()?;
    insert_legacy_reading(&store.conn)?;
    append_fixture(
        &mut store,
        &[pulse(FIXTURE_KEY, json!(72))],
        0,
        "fixture-baseline",
    )?;
    let all = ExportInput {
        include_telemetry: Some(true),
        astronaut_key: None,
    };
    let (snapshot, counts) = store.export_snapshot(&all, t(0), V)?;
    let mut stream = Vec::new();
    assert_eq!(store.write_export_json(&all, t(0), V, &mut stream)?, counts);
    assert_eq!(serde_json::from_slice::<Value>(&stream)?, snapshot);
    assert_eq!(counts.telemetry_readings, 2);
    let telemetry = snapshot.get("telemetry").ok_or("telemetry missing")?;
    let readings = telemetry
        .get("readings")
        .and_then(Value::as_array)
        .ok_or("no readings")?;
    let [live, fixture] = readings.as_slice() else {
        return Err("expected one live and one fixture reading".into());
    };
    assert_eq!(live.get("source"), Some(&json!(LIVE_SOURCE)));
    assert_eq!(live.get("row_hash"), Some(&json!(LEGACY_HASH)));
    assert_eq!(fixture.get("source"), Some(&json!(FIXTURE_SOURCE)));
    assert_eq!(fixture.get("row_hash"), Some(&json!(FIXTURE_HASH)));
    assert_eq!(telemetry.pointer("/verification/ok"), Some(&json!(true)));

    let (filtered, counts) = store.export_snapshot(
        &ExportInput {
            astronaut_key: Some(FIXTURE_KEY.into()),
            ..all
        },
        t(0),
        V,
    )?;
    assert_eq!(counts.telemetry_readings, 1);
    assert_eq!(
        filtered.pointer("/telemetry/readings/0/source"),
        Some(&json!(FIXTURE_SOURCE))
    );
    assert_eq!(
        filtered.pointer("/telemetry/verification/ok"),
        Some(&json!(true))
    );
    Ok(())
}

#[test]
fn unrelated_legacy_export_survives_an_unreadable_simulation_checkpoint() -> TestResult {
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("mixed.sqlite");
    let mut store = Store::open(&path)?;
    insert_legacy_reading(&store.conn)?;
    let sample = pulsys_core::observation::CrewSample {
        id: 42,
        name: "Demo 42".into(),
        linked: false,
        assessment: None,
        excluded: 0,
        readings: vec![pulsys_core::observation::Observation::HeartRate { bpm: 72. }],
    };
    store.replace_fixture(None, vec![sample], t(0), V)?;
    store.conn.execute(
        "UPDATE sync_state SET value='broken' WHERE key='ground.frame.v1'",
        [],
    )?;
    store.close()?;
    let store = Store::open(&path)?;
    assert!(store.verify_telemetry(Some(LEGACY_KEY.into()))?.ok);
    let input = ExportInput {
        include_telemetry: Some(true),
        astronaut_key: Some(LEGACY_KEY.into()),
    };
    let (snapshot, counts) = store.export_snapshot(&input, t(0), V)?;
    assert_eq!(counts.telemetry_readings, 1);
    assert_eq!(
        snapshot.pointer("/telemetry/verification/ok"),
        Some(&json!(true))
    );
    for key in [None, Some(FIXTURE_KEY.to_owned())] {
        let error = store
            .verify_telemetry(key)
            .err()
            .ok_or("Simulation checkpoint damage went unreported")?;
        assert_eq!(error.code, "integrity_error");
    }
    Ok(())
}
