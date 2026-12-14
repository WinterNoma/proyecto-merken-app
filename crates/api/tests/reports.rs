use pulsys_api::{
    ApiError, App, Timestamp, open_store,
    reports::{ExportReceipt, export_json},
};
use pulsys_core::{catalog::Indicator, record::EventKind};
use pulsys_store::{
    RecordTelemetryInput, Store, TelemetryReadingInput,
    api::{LogRecordInput, RaiseEventInput},
};
use rusqlite::Connection;
use serde_json::{Value, json};
use std::{error::Error, fs, path::Path};

const NOW_MS: i64 = 1_800_000_000_000;
const APP_VERSION: &str = "test-version";
const DATABASE_FILE: &str = "pulsys.sqlite3";
type TestResult = Result<(), Box<dyn Error>>;

fn app(directory: &Path) -> Result<App, ApiError> {
    open_store(
        directory,
        APP_VERSION.into(),
        Box::new(|| Ok(Timestamp::from_millis(NOW_MS))),
    )
}

fn seed(directory: &Path) -> TestResult {
    let mut store = Store::open(&directory.join(DATABASE_FILE))?;
    let now = Timestamp::from_millis(NOW_MS);
    store.log_record(
        LogRecordInput {
            indicator: Indicator::HeartRate,
            value: json!({"bpm": 72}),
            measured_at: Some(now),
            source: None,
            note: None,
            confirm_warnings: true,
        },
        now,
        APP_VERSION,
    )?;
    store.raise_event(
        RaiseEventInput {
            kind: EventKind::FeelingReport,
            message: Some("Synthetic report".into()),
            body_zone: None,
            occurred_at: Some(now),
        },
        now,
        APP_VERSION,
    )?;
    store.record_telemetry(
        RecordTelemetryInput {
            readings: vec![TelemetryReadingInput {
                astronaut_key: "test-crew".into(),
                astronaut_name: "Synthetic Crew".into(),
                indicator: "heart_rate".into(),
                value: json!({"bpm": 74}),
                unit: "bpm".into(),
            }],
        },
        now,
        APP_VERSION,
    )?;
    store.close()?;
    Ok(())
}

fn listed(value: &Value, key: &str) -> Option<i64> {
    i64::try_from(value.get(key)?.as_array()?.len()).ok()
}

fn completed_document(receipt: &ExportReceipt, exports: &Path) -> Result<Value, Box<dyn Error>> {
    let output = Path::new(&receipt.path);
    assert_eq!(output.parent(), Some(exports));
    assert_eq!(
        output.extension().and_then(|ext| ext.to_str()),
        Some("json")
    );
    let bytes = fs::read(output)?;
    assert_eq!(receipt.bytes, i64::try_from(bytes.len())?);
    assert_eq!(receipt.generated_at_ms, NOW_MS);
    let document = serde_json::from_slice(&bytes)?;
    assert_eq!(listed(&document, "records"), Some(receipt.records));
    assert_eq!(listed(&document, "events"), Some(receipt.events));
    assert_eq!(listed(&document, "evaluations"), Some(receipt.evaluations));
    Ok(document)
}

#[test]
fn reports_publish_distinct_complete_files_and_telemetry_follows_the_explicit_choice() -> TestResult
{
    let directory = tempfile::tempdir()?;
    seed(directory.path())?;
    let app = app(directory.path())?;
    let exports = directory.path().join("exports");

    let without = export_json(&app, false)?;
    let in_scope = export_json(&app, true)?;
    assert_ne!(without.path, in_scope.path);
    let without_document = completed_document(&without, &exports)?;
    let in_scope_document = completed_document(&in_scope, &exports)?;
    assert_eq!(without_document.get("telemetry"), Some(&Value::Null));
    assert_eq!(without.telemetry, 0);
    assert_eq!(in_scope.telemetry, 1);
    assert_eq!(in_scope.records, 1);
    assert_eq!(in_scope.events, 1);
    assert!(in_scope.evaluations > 0);
    let telemetry = in_scope_document
        .get("telemetry")
        .ok_or("Expected telemetry")?;
    assert_eq!(listed(telemetry, "readings"), Some(in_scope.telemetry));
    assert_eq!(
        telemetry
            .get("verification")
            .and_then(|verified| verified.get("ok")),
        Some(&json!(true))
    );
    assert_eq!(fs::read_dir(exports)?.count(), 2);
    Ok(())
}

#[test]
fn storage_failure_discards_the_temporary_file_and_export_can_be_retried() -> TestResult {
    let directory = tempfile::tempdir()?;
    let app = app(directory.path())?;
    let conn = Connection::open(directory.path().join(DATABASE_FILE))?;
    conn.execute_batch("ALTER TABLE events RENAME TO unavailable_events")?;
    let error = export_json(&app, false)
        .err()
        .ok_or("Expected a storage error")?;
    assert_eq!(error.code, "storage_error");
    let exports = directory.path().join("exports");
    assert_eq!(fs::read_dir(&exports)?.count(), 0);
    conn.execute_batch("ALTER TABLE unavailable_events RENAME TO events")?;

    let receipt = export_json(&app, false)?;
    completed_document(&receipt, &exports)?;
    assert_eq!(fs::read_dir(&exports)?.count(), 1);
    Ok(())
}

#[test]
fn a_blocked_export_directory_does_not_truncate_the_existing_file() -> TestResult {
    let directory = tempfile::tempdir()?;
    let app = app(directory.path())?;
    let exports = directory.path().join("exports");
    fs::write(&exports, b"already present")?;
    let error = export_json(&app, false)
        .err()
        .ok_or("Expected a path error")?;
    assert_eq!(error.code, "storage_error");
    assert_eq!(error.field.as_deref(), Some("path"));
    assert_eq!(fs::read(exports)?, b"already present");
    Ok(())
}
