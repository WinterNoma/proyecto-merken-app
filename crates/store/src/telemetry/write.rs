use super::{
    FIXTURE_KEY_PREFIX, GENESIS_PREV_HASH, HEARTBEAT_MS, HashFields, MAX_BATCH_READINGS,
    MIN_CHANGE_INTERVAL_MS, PreparedReading, RecordTelemetryResult, TelemetryReadingInput,
    TelemetrySource, compute_row_hash, invalid, is_fixture_key, validate_reading, values_equal,
};
use crate::StoreError;
use pulsys_core::time::Timestamp;
use rusqlite::{OptionalExtension, Transaction, params};
use serde_json::Value;
use std::collections::BTreeSet;

fn prepare_batch<'a>(
    tx: &Transaction<'_>,
    readings: &'a [TelemetryReadingInput],
    source: TelemetrySource,
) -> Result<Vec<PreparedReading<'a>>, StoreError> {
    if readings.is_empty() || readings.len() > MAX_BATCH_READINGS {
        return Err(invalid(
            "readings",
            "Telemetry batch must contain between 1 and 64 readings",
        ));
    }

    let mut other_source = tx.prepare_cached(
        "SELECT EXISTS (
             SELECT 1 FROM telemetry_readings WHERE astronaut_key = ?1 AND source != ?2
         )",
    )?;
    let mut checked_keys = BTreeSet::new();
    let mut prepared = Vec::with_capacity(readings.len());
    for (index, reading) in readings.iter().enumerate() {
        let item = validate_reading(index, reading)?;
        let key = reading.astronaut_key.as_str();
        let message = match source {
            TelemetrySource::LiveApi if key.starts_with(FIXTURE_KEY_PREFIX) => {
                Some("Astronaut key is reserved for simulated fixture telemetry")
            }
            TelemetrySource::SimulatedFixture if !is_fixture_key(key) => {
                Some("Fixture astronaut key must use fixture:ground:<positive decimal i64>")
            }
            _ => None,
        };
        if let Some(message) = message {
            return Err(invalid(format!("readings[{index}].astronaut_key"), message));
        }
        if checked_keys.insert(key)
            && other_source.query_row(params![key, source.as_str()], |row| row.get::<_, bool>(0))?
        {
            return Err(invalid(
                format!("readings[{index}].astronaut_key"),
                "Astronaut key already belongs to a different telemetry source",
            ));
        }
        prepared.push(item);
    }
    Ok(prepared)
}

struct PreviousReading {
    value_json: String,
    unit: String,
    observed_at_ms: i64,
    row_hash: String,
}

impl PreviousReading {
    fn should_store(&self, reading: &TelemetryReadingInput, observed_at_ms: i64) -> bool {
        let elapsed_ms = i128::from(observed_at_ms) - i128::from(self.observed_at_ms);
        let same_value = serde_json::from_str::<Value>(&self.value_json)
            .ok()
            .is_some_and(|last_value| values_equal(&last_value, &reading.value))
            && self.unit == reading.unit;
        (!same_value && elapsed_ms >= i128::from(MIN_CHANGE_INTERVAL_MS))
            || elapsed_ms >= i128::from(HEARTBEAT_MS)
    }
}

pub(super) fn record_in(
    tx: &Transaction<'_>,
    readings: &[TelemetryReadingInput],
    now: Timestamp,
    app_version: &str,
    batch_id: &str,
    source: TelemetrySource,
) -> Result<RecordTelemetryResult, StoreError> {
    let prepared = prepare_batch(tx, readings, source)?;
    let observed_at_ms = now.millis();
    let mut result = RecordTelemetryResult {
        stored: 0,
        skipped: 0,
        batch_id: batch_id.to_owned(),
    };
    let mut last_stmt = tx.prepare_cached(
        "SELECT value_json, unit, observed_at, row_hash
         FROM telemetry_readings
         WHERE astronaut_key = ?1 AND indicator = ?2
         ORDER BY reading_id DESC LIMIT 1",
    )?;
    let mut insert_stmt = tx.prepare_cached(
        "INSERT INTO telemetry_readings (
             astronaut_key, astronaut_name, indicator, value_json, unit,
             observed_at, batch_id, source, app_version, prev_hash, row_hash
         ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11)",
    )?;
    let mut update_head_stmt = tx.prepare_cached(
        "UPDATE telemetry_heads SET last_reading_id = ?3, last_hash = ?4, count = count + 1
         WHERE astronaut_key = ?1 AND indicator = ?2",
    )?;
    let mut insert_head_stmt = tx.prepare_cached(
        "INSERT INTO telemetry_heads (astronaut_key, indicator, last_reading_id, last_hash, count)
         VALUES (?1, ?2, ?3, ?4, 1)",
    )?;

    for item in prepared {
        let reading = item.reading;
        let previous = last_stmt
            .query_row(params![reading.astronaut_key, reading.indicator], |row| {
                Ok(PreviousReading {
                    value_json: row.get(0)?,
                    unit: row.get(1)?,
                    observed_at_ms: row.get(2)?,
                    row_hash: row.get(3)?,
                })
            })
            .optional()?;
        if previous
            .as_ref()
            .is_some_and(|last| !last.should_store(reading, observed_at_ms))
        {
            result.skipped += 1;
            continue;
        }
        let prev_hash = previous
            .as_ref()
            .map_or(GENESIS_PREV_HASH, |last| last.row_hash.as_str());
        let row_hash = compute_row_hash(&HashFields {
            astronaut_key: &reading.astronaut_key,
            astronaut_name: &reading.astronaut_name,
            indicator: &reading.indicator,
            value_json: &item.value_json,
            unit: &reading.unit,
            observed_at_ms,
            batch_id,
            source,
            app_version,
            prev_hash,
        });

        insert_stmt.execute(params![
            reading.astronaut_key,
            reading.astronaut_name,
            reading.indicator,
            item.value_json,
            reading.unit,
            observed_at_ms,
            batch_id,
            source.as_str(),
            app_version,
            prev_hash,
            row_hash,
        ])?;
        let reading_id = tx.last_insert_rowid();
        let head = params![
            reading.astronaut_key,
            reading.indicator,
            reading_id,
            row_hash
        ];
        if update_head_stmt.execute(head)? == 0 {
            insert_head_stmt.execute(head)?;
        }
        result.stored += 1;
    }
    Ok(result)
}
