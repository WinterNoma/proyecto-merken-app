//! Exportación de datos locales a un único documento JSON.

mod output;
mod rows;
mod telemetry;

use crate::telemetry::validate_astronaut_key;
use crate::{Store, StoreError};
use pulsys_core::time::Timestamp;
use rusqlite::Connection;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::io::Write;

/// Versión del formato del archivo exportado.
pub const EXPORT_FORMAT_VERSION: u32 = 1;
/// Por encima de este número de lecturas el export exige filtrar por astronauta.
pub const MAX_EXPORT_TELEMETRY_ROWS: i64 = 1_000_000;

#[derive(Clone, Debug, Default, Deserialize)]
pub struct ExportInput {
    pub include_telemetry: Option<bool>,
    pub astronaut_key: Option<String>,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize)]
pub struct ExportCounts {
    pub records: u32,
    pub events: u32,
    pub evaluations: u32,
    pub telemetry_readings: u32,
    pub outbox_pending: u32,
}

fn ts(ms: i64) -> Value {
    Value::String(Timestamp::from_millis(ms).to_rfc3339())
}

fn ts_opt(ms: Option<i64>) -> Value {
    ms.map_or(Value::Null, ts)
}

fn parse_or_raw(text: &str) -> Value {
    serde_json::from_str(text).unwrap_or_else(|_| Value::String(text.to_owned()))
}

fn io_error() -> StoreError {
    StoreError {
        code: "storage_error".into(),
        field: Some("path".into()),
        message: "The export file could not be written".into(),
    }
}

impl Store {
    pub fn export_snapshot(
        &self,
        input: &ExportInput,
        now: Timestamp,
        app_version: &str,
    ) -> Result<(Value, ExportCounts), StoreError> {
        self.with_export_snapshot(input, |conn, profile| {
            output::collect(|output| {
                export_document(output, conn, input, now, app_version, profile)
            })
        })
    }

    /// Escribe las filas directamente en el destino, que solo debe publicarse si
    /// la lectura y la escritura terminan sin error.
    pub fn write_export_json(
        &self,
        input: &ExportInput,
        now: Timestamp,
        app_version: &str,
        mut writer: impl Write,
    ) -> Result<ExportCounts, StoreError> {
        self.with_export_snapshot(input, |conn, profile| {
            output::stream(&mut writer, |output| {
                export_document(output, conn, input, now, app_version, profile)
            })
        })
    }

    fn with_export_snapshot<T>(
        &self,
        input: &ExportInput,
        write: impl FnOnce(&Connection, Value) -> Result<T, StoreError>,
    ) -> Result<T, StoreError> {
        if let Some(key) = &input.astronaut_key {
            validate_astronaut_key(key, "astronaut_key")?;
        }
        let tx = self.conn.unchecked_transaction()?;
        let profile = rows::profile(&tx)?;
        if input.include_telemetry.unwrap_or(true) {
            telemetry::require_within_limit(&tx, input.astronaut_key.as_deref())?;
        }
        let result = write(&tx, profile)?;
        tx.commit()?;
        Ok(result)
    }
}

fn export_document(
    output: &mut output::Object<'_>,
    conn: &Connection,
    input: &ExportInput,
    now: Timestamp,
    app_version: &str,
    profile: Value,
) -> Result<ExportCounts, StoreError> {
    let include_telemetry = input.include_telemetry.unwrap_or(true);
    output.field("format", json!("merken-export"))?;
    output.field("format_version", json!(EXPORT_FORMAT_VERSION))?;
    output.field("exported_at", ts(now.millis()))?;
    output.field("app_version", json!(app_version))?;
    output.field("core_version", json!(pulsys_core::VERSION))?;
    output.field("rules_version", json!(pulsys_core::RULES_VERSION))?;
    output.field(
        "scope",
        json!({"include_telemetry": include_telemetry, "astronaut_key": input.astronaut_key}),
    )?;
    output.field("profile", profile)?;

    let records = rows::records(output, conn)?;
    let events = rows::events(output, conn)?;
    let evaluations = rows::evaluations(output, conn)?;
    let outbox_pending = rows::outbox(output, conn)?;
    rows::pulled_changes(output, conn)?;
    output.field("sync_state", rows::sync_state(conn)?)?;
    let telemetry_readings = if include_telemetry {
        output.object("telemetry", |output| {
            telemetry::export(output, conn, input.astronaut_key.as_deref())
        })?
    } else {
        output.field("telemetry", Value::Null)?;
        0
    };

    Ok(ExportCounts {
        records,
        events,
        evaluations,
        telemetry_readings,
        outbox_pending,
    })
}

#[cfg(test)]
#[allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing
)]
mod tests {
    use super::*;
    use crate::{
        Scenario,
        api::{CorrectRecordInput, LogRecordInput, LogResult, RaiseEventInput},
        telemetry::{RecordTelemetryInput, TelemetryReadingInput},
    };
    use pulsys_core::{catalog::Indicator, record::EventKind};
    use sha2::{Digest, Sha256};

    const V: &str = "0.1.0";

    fn t(ms: i64) -> Timestamp {
        Timestamp::from_millis(1_800_000_000_000 + ms)
    }

    fn reading(key: &str, indicator: &str, value: Value, unit: &str) -> TelemetryReadingInput {
        TelemetryReadingInput {
            astronaut_key: key.to_owned(),
            astronaut_name: format!("Astronaut {key}"),
            indicator: indicator.to_owned(),
            value,
            unit: unit.to_owned(),
        }
    }

    fn telemetry(store: &mut Store, at: i64, readings: Vec<TelemetryReadingInput>) {
        store
            .record_telemetry(RecordTelemetryInput { readings }, t(at), V)
            .unwrap();
    }

    fn log(store: &mut Store, value: Value, at: i64) -> String {
        match store
            .log_record(
                LogRecordInput {
                    indicator: Indicator::HeartRate,
                    value,
                    measured_at: Some(t(at)),
                    source: None,
                    note: None,
                    confirm_warnings: true,
                },
                t(at),
                V,
            )
            .unwrap()
        {
            LogResult::Saved { record, .. } => record.record_id,
            LogResult::NeedsConfirmation { .. } => panic!("expected saved"),
        }
    }

    fn mixed_store() -> Store {
        let mut store = Store::open_in_memory().unwrap();
        let first = log(&mut store, json!({"bpm": 72}), 0);
        log(&mut store, json!({"bpm": 75}), 1_000);
        store
            .correct_record(
                CorrectRecordInput {
                    replaces: first,
                    value: json!({"bpm": 70}),
                    measured_at: None,
                    note: Some("typo".into()),
                    confirm_warnings: true,
                },
                t(2_000),
                V,
            )
            .unwrap();
        store
            .raise_event(
                RaiseEventInput {
                    kind: EventKind::FeelingReport,
                    message: Some("dizzy".into()),
                    body_zone: None,
                    occurred_at: Some(t(3_000)),
                },
                t(3_000),
                V,
            )
            .unwrap();
        telemetry(
            &mut store,
            10_000,
            vec![
                reading("1", "heart_rate", json!({"bpm": 70}), "bpm"),
                reading("2", "heart_rate", json!({"bpm": 80}), "bpm"),
                reading("2", "oxygen_in_blood", json!({"percentage": 97}), "%"),
            ],
        );
        telemetry(
            &mut store,
            80_000,
            vec![
                reading("1", "heart_rate", json!({"bpm": 71}), "bpm"),
                reading("2", "heart_rate", json!({"bpm": 82}), "bpm"),
            ],
        );
        store
    }

    fn export(store: &Store, input: &ExportInput) -> (Value, ExportCounts) {
        let snapshot = store.export_snapshot(input, t(100_000), V).unwrap();
        let mut bytes = Vec::new();
        let counts = store
            .write_export_json(input, t(100_000), V, &mut bytes)
            .unwrap();
        assert_eq!(counts, snapshot.1);
        assert_eq!(serde_json::from_slice::<Value>(&bytes).unwrap(), snapshot.0);
        snapshot
    }

    /// Recalcula el hash SOLO con el algoritmo documentado y el JSON exportado.
    fn hash_from_json(r: &Value) -> String {
        let mut h = Sha256::new();
        h.update(b"merken-telemetry-v1");
        let mut feed = |b: &[u8]| {
            h.update((b.len() as u64).to_be_bytes());
            h.update(b);
        };
        feed(r["astronaut_key"].as_str().unwrap().as_bytes());
        feed(r["indicator"].as_str().unwrap().as_bytes());
        feed(r["value_json"].as_str().unwrap().as_bytes());
        feed(r["unit"].as_str().unwrap().as_bytes());
        feed(&r["observed_at_ms"].as_i64().unwrap().to_be_bytes());
        feed(r["batch_id"].as_str().unwrap().as_bytes());
        feed(r["source"].as_str().unwrap().as_bytes());
        feed(r["app_version"].as_str().unwrap().as_bytes());
        feed(r["prev_hash"].as_str().unwrap().as_bytes());
        h.finalize().iter().map(|b| format!("{b:02x}")).collect()
    }

    /// Recorre las lecturas del JSON y devuelve el primer `reading_id` malo.
    fn first_bad(doc: &Value) -> Option<i64> {
        let genesis = "0".repeat(64);
        let mut last: std::collections::BTreeMap<(String, String), String> =
            std::collections::BTreeMap::new();
        for r in doc["telemetry"]["readings"].as_array().unwrap() {
            let key = (
                r["astronaut_key"].as_str().unwrap().to_owned(),
                r["indicator"].as_str().unwrap().to_owned(),
            );
            let expected_prev = last.get(&key).cloned().unwrap_or_else(|| genesis.clone());
            let id = r["reading_id"].as_i64().unwrap();
            if r["prev_hash"].as_str().unwrap() != expected_prev
                || r["row_hash"].as_str().unwrap() != hash_from_json(r)
            {
                return Some(id);
            }
            last.insert(key, r["row_hash"].as_str().unwrap().to_owned());
        }
        None
    }

    #[test]
    fn export_has_expected_keys_and_counts() {
        let store = mixed_store();
        let (doc, counts) = export(&store, &ExportInput::default());
        assert_eq!(doc["format"], "merken-export");
        assert_eq!(doc["format_version"], 1);
        assert_eq!(doc["exported_at"], t(100_000).to_rfc3339());
        assert_eq!(
            doc["scope"],
            json!({"include_telemetry": true, "astronaut_key": null})
        );
        for key in [
            "app_version",
            "core_version",
            "rules_version",
            "profile",
            "records",
            "events",
            "evaluations",
            "outbox",
            "pulled_changes",
            "sync_state",
            "telemetry",
        ] {
            assert!(doc.get(key).is_some(), "missing key {key}");
        }
        assert_eq!(counts.records, 3);
        assert_eq!(counts.events, 1);
        assert_eq!(counts.telemetry_readings, 5);
        assert_eq!(doc["records"].as_array().unwrap().len(), 3);
        assert_eq!(doc["events"].as_array().unwrap().len(), 1);
        assert_eq!(
            doc["evaluations"].as_array().unwrap().len(),
            counts.evaluations as usize
        );
        let pending = doc["outbox"]
            .as_array()
            .unwrap()
            .iter()
            .filter(|o| o["state"] == "pending")
            .count();
        assert_eq!(counts.outbox_pending as usize, pending);
        assert!(pending > 0);
        // La corrección apunta a su original y los valores salen ya parseados.
        let records = doc["records"].as_array().unwrap();
        assert_eq!(records[2]["replaces"], records[0]["record_id"]);
        assert_eq!(records[0]["value"]["bpm"], 72.0);
        assert_eq!(records[0]["sync"], "pending");
        assert!(records[0]["measured_at"].as_str().unwrap().ends_with('Z'));
        assert!(records[0]["note"].is_null());
    }

    #[test]
    fn telemetry_chain_can_be_recomputed_from_the_json_alone() {
        let store = mixed_store();
        let (doc, _) = export(&store, &ExportInput::default());
        assert_eq!(first_bad(&doc), None);
        assert_eq!(doc["telemetry"]["verification"]["ok"], true);
        // `heads` coincide con la última lectura de cada serie.
        let readings = doc["telemetry"]["readings"].as_array().unwrap();
        let heads = doc["telemetry"]["heads"].as_array().unwrap();
        assert_eq!(heads.len(), 3);
        for h in heads {
            let series: Vec<&Value> = readings
                .iter()
                .filter(|r| {
                    r["astronaut_key"] == h["astronaut_key"] && r["indicator"] == h["indicator"]
                })
                .collect();
            let last = series.last().unwrap();
            assert_eq!(last["reading_id"], h["last_reading_id"]);
            assert_eq!(last["row_hash"], h["last_hash"]);
            assert_eq!(series.len() as i64, h["count"].as_i64().unwrap());
        }
    }

    #[test]
    fn tampering_with_the_exported_json_is_detected() {
        let store = mixed_store();
        let (mut doc, _) = export(&store, &ExportInput::default());
        let target = doc["telemetry"]["readings"][1]["reading_id"]
            .as_i64()
            .unwrap();
        doc["telemetry"]["readings"][1]["value_json"] = json!("{\"bpm\":999.0}");
        assert_eq!(first_bad(&doc), Some(target));
        // Cambiar la unidad de otra lectura también se detecta.
        let (mut doc, _) = export(&store, &ExportInput::default());
        doc["telemetry"]["readings"][4]["unit"] = json!("x");
        assert!(first_bad(&doc).is_some());
    }

    #[test]
    fn include_telemetry_false_and_astronaut_filter() {
        let store = mixed_store();
        let (doc, counts) = export(
            &store,
            &ExportInput {
                include_telemetry: Some(false),
                astronaut_key: None,
            },
        );
        assert!(doc["telemetry"].is_null());
        assert_eq!(counts.telemetry_readings, 0);
        assert_eq!(doc["scope"]["include_telemetry"], false);

        let (doc, counts) = export(
            &store,
            &ExportInput {
                include_telemetry: None,
                astronaut_key: Some("2".into()),
            },
        );
        assert_eq!(counts.telemetry_readings, 3);
        assert_eq!(counts.records, 3, "el filtro solo afecta a la telemetría");
        assert!(
            doc["telemetry"]["readings"]
                .as_array()
                .unwrap()
                .iter()
                .all(|r| r["astronaut_key"] == "2")
        );
        assert_eq!(doc["telemetry"]["heads"].as_array().unwrap().len(), 2);
        assert_eq!(doc["telemetry"]["verification"]["ok"], true);
        assert_eq!(first_bad(&doc), None);
        assert_eq!(doc["scope"]["astronaut_key"], "2");

        let err = store
            .export_snapshot(
                &ExportInput {
                    include_telemetry: None,
                    astronaut_key: Some("  ".into()),
                },
                t(0),
                V,
            )
            .unwrap_err();
        assert_eq!(err.code, "invalid_value");
    }

    #[test]
    fn empty_database_exports_empty_lists() {
        let store = Store::open_in_memory().unwrap();
        let (doc, counts) = export(&store, &ExportInput::default());
        assert_eq!(counts, ExportCounts::default());
        assert!(doc["profile"].is_null());
        for key in [
            "records",
            "events",
            "evaluations",
            "outbox",
            "pulled_changes",
        ] {
            assert_eq!(doc[key], json!([]), "{key}");
        }
        assert_eq!(doc["sync_state"], json!({}));
        assert_eq!(doc["telemetry"]["readings"], json!([]));
        assert_eq!(doc["telemetry"]["heads"], json!([]));
        assert_eq!(doc["telemetry"]["verification"]["ok"], true);
    }

    #[test]
    fn export_sync_state_omits_internal_keys() -> Result<(), Box<dyn std::error::Error>> {
        let store = Store::open_in_memory()?;
        let internal_keys: i64 = store.conn.query_row(
            "SELECT count(*) FROM sync_state WHERE key IN ('pulse_store_id', 'demo_generation')",
            [],
            |r| r.get(0),
        )?;
        assert_eq!(internal_keys, 2);
        store.conn.execute_batch(
            "INSERT INTO sync_state(key, value) VALUES
                ('pull_cursor', 'test-cursor'),
                ('last_pull_at', '2027-01-15T08:00:00.000Z'),
                ('last_push_at', '2027-01-15T08:10:00.000Z');",
        )?;

        let (doc, _) = export(&store, &ExportInput::default());
        assert_eq!(
            doc["sync_state"],
            json!({
                "pull_cursor": "test-cursor",
                "last_pull_at": "2027-01-15T08:00:00.000Z",
                "last_push_at": "2027-01-15T08:10:00.000Z",
            })
        );
        Ok(())
    }

    #[test]
    fn demo_data_is_marked_local_only() {
        let mut store = Store::open_in_memory().unwrap();
        store.load_demo(Scenario::Routine, t(0), V).unwrap();
        let (doc, counts) = export(&store, &ExportInput::default());
        assert!(counts.records > 0);
        assert!(
            doc["records"]
                .as_array()
                .unwrap()
                .iter()
                .all(|r| r["is_demo"] == true && r["sync"] == "local_only")
        );
        assert_eq!(doc["profile"]["is_demo"], true);
    }

    #[test]
    fn export_does_not_modify_the_database() {
        let store = mixed_store();
        let (a, _) = export(&store, &ExportInput::default());
        let (b, _) = export(&store, &ExportInput::default());
        assert_eq!(a, b);
    }

    #[test]
    fn export_resolves_late_ancestors_and_preserves_cross_scope_edges()
    -> Result<(), Box<dyn std::error::Error>> {
        let store = Store::open_in_memory()?;
        store.conn.execute_batch(
            r#"INSERT INTO records(record_id, indicator, value_json, unit, measured_at, logged_at,
                                  source, replaces, root_id, seq, is_demo)
                VALUES ('A', 'heart_rate', '{"bpm":72}', 'bpm', 1800000000000, 1800000000000,
                        'earth', NULL, 'A', 1, 0),
                       ('C', 'heart_rate', '{"bpm":73}', 'bpm', 1800000001000, 1800000001000,
                        'earth', 'B', 'B', 3, 0),
                       ('B', 'heart_rate', '{"bpm":74}', 'bpm', 1800000002000, 1800000002000,
                        'earth', 'A', 'A', 2, 0),
                       ('X', 'mood', '{"score":5}', 'score_0_10', 1800000003000, 1800000003000,
                        'earth', 'B', 'A', 4, 0),
                       ('Y', 'heart_rate', '{"bpm":75}', 'bpm', 1800000004000, 1800000004000,
                        'earth', 'X', 'A', 5, 0);"#,
        )?;
        let (doc, _) = export(&store, &ExportInput::default());
        let records = doc["records"].as_array().ok_or("Expected records")?;
        let roots: Vec<_> = records
            .iter()
            .map(|row| {
                (
                    row["record_id"].as_str(),
                    row["root_id"].as_str(),
                    row["replaces"].as_str(),
                )
            })
            .collect();
        assert_eq!(
            roots,
            [
                (Some("A"), Some("A"), None),
                (Some("C"), Some("A"), Some("B")),
                (Some("B"), Some("A"), Some("A")),
                (Some("X"), Some("X"), Some("B")),
                (Some("Y"), Some("Y"), Some("X")),
            ]
        );
        let history = store.effective_pulse_history(None, None, None)?;
        assert_eq!(
            history
                .iter()
                .map(|row| (row.record_id.as_str(), row.root_id.as_str()))
                .collect::<Vec<_>>(),
            [("Y", "Y"), ("C", "A")]
        );
        Ok(())
    }

    #[test]
    fn export_requires_remote_acknowledgment_for_synced_records_and_events()
    -> Result<(), Box<dyn std::error::Error>> {
        let mut store = mixed_store();
        store.conn.execute_batch(
            "UPDATE outbox SET state = 'synced' WHERE entity = 'event';
             UPDATE outbox SET state = 'synced' WHERE entity = 'record'
                 AND entity_id = (SELECT record_id FROM records WHERE local_order = 1);
             DELETE FROM outbox WHERE entity = 'record'
                 AND entity_id = (SELECT record_id FROM records WHERE local_order = 2);",
        )?;
        let acknowledged = store.conn.query_row(
            "SELECT outbox_id FROM outbox WHERE entity = 'record' AND entity_id =
                (SELECT record_id FROM records WHERE local_order = 3)",
            [],
            |r| r.get(0),
        )?;
        store.mark_synced(acknowledged, 10, t(10_000))?;
        let (doc, _) = export(&store, &ExportInput::default());
        assert_eq!(doc["records"][0]["sync"], "local_only");
        assert_eq!(doc["records"][1]["sync"], "local_only");
        assert_eq!(doc["records"][2]["sync"], "synced");
        assert_eq!(doc["events"][0]["sync"], "local_only");
        Ok(())
    }

    #[test]
    fn telemetry_limit_is_inclusive_and_only_applies_when_requested()
    -> Result<(), Box<dyn std::error::Error>> {
        let store = Store::open_in_memory()?;
        store.conn.execute_batch(
            "CREATE TEMP VIEW telemetry_readings AS
             WITH RECURSIVE rows(n) AS (SELECT 0 UNION ALL SELECT n+1 FROM rows WHERE n < 1000000)
             SELECT CASE WHEN n = 0 THEN '1' ELSE '2' END AS astronaut_key FROM rows;",
        )?;
        telemetry::require_within_limit(&store.conn, Some("2"))?;
        let mut bytes = Vec::new();
        let error = store
            .write_export_json(&ExportInput::default(), t(0), V, &mut bytes)
            .expect_err("expected telemetry limit");
        assert_eq!(error.code, "invalid_value");
        assert_eq!(error.field.as_deref(), Some("include_telemetry"));
        assert!(bytes.is_empty());
        let (doc, _) = export(
            &store,
            &ExportInput {
                include_telemetry: Some(false),
                astronaut_key: None,
            },
        );
        assert!(doc["telemetry"].is_null());
        Ok(())
    }

    struct ConcurrentWriter {
        other: Option<Store>,
        bytes: Vec<u8>,
    }

    impl Write for ConcurrentWriter {
        fn write(&mut self, bytes: &[u8]) -> std::io::Result<usize> {
            if let Some(other) = self.other.take() {
                other.conn.execute(
                    "INSERT INTO pulled_changes(seq, entity, entity_id, payload_json, applied_at)
                     VALUES (1, 'analysis', 'late-1', '{}', 1800000000000)",
                    [],
                ).map_err(std::io::Error::other)?;
            }
            self.bytes.write(bytes)
        }

        fn flush(&mut self) -> std::io::Result<()> {
            Ok(())
        }
    }

    #[test]
    fn streaming_export_keeps_the_snapshot_when_another_connection_writes()
    -> Result<(), Box<dyn std::error::Error>> {
        let directory = tempfile::tempdir()?;
        let database = directory.path().join("export.sqlite3");
        let store = Store::open(&database)?;
        let mut writer = ConcurrentWriter {
            other: Some(Store::open(&database)?),
            bytes: Vec::new(),
        };
        let input = ExportInput {
            include_telemetry: Some(false),
            astronaut_key: None,
        };
        store.write_export_json(&input, t(0), V, &mut writer)?;
        let during: Value = serde_json::from_slice(&writer.bytes)?;
        assert_eq!(during["pulled_changes"], json!([]));
        let (after, _) = export(&store, &input);
        assert_eq!(after["pulled_changes"][0]["entity_id"], "late-1");
        Ok(())
    }
}
