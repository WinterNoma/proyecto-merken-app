use super::{MAX_EXPORT_TELEMETRY_ROWS, output::Object, ts};
use crate::{StoreError, telemetry::verify_telemetry_in};
use rusqlite::Connection;
use serde_json::{Value, json};

pub(super) fn require_within_limit(
    conn: &Connection,
    astronaut_key: Option<&str>,
) -> Result<(), StoreError> {
    let total: i64 = match astronaut_key {
        Some(key) => conn.query_row(
            "SELECT COUNT(*) FROM telemetry_readings WHERE astronaut_key = ?1",
            [key],
            |r| r.get(0),
        )?,
        None => conn.query_row("SELECT COUNT(*) FROM telemetry_readings", [], |r| r.get(0))?,
    };
    if total > MAX_EXPORT_TELEMETRY_ROWS {
        return Err(StoreError {
            code: "invalid_value".into(),
            field: Some("include_telemetry".into()),
            message: "Too many telemetry readings to export in one file; filter by astronaut_key"
                .into(),
        });
    }
    Ok(())
}

pub(super) fn export(
    output: &mut Object<'_>,
    conn: &Connection,
    astronaut_key: Option<&str>,
) -> Result<u32, StoreError> {
    let filter = if astronaut_key.is_some() {
        "WHERE astronaut_key = ?1"
    } else {
        ""
    };
    let readings_sql = format!(
        "SELECT reading_id, astronaut_key, astronaut_name, indicator, value_json, unit,
                observed_at, batch_id, source, app_version, prev_hash, row_hash
         FROM telemetry_readings {filter} ORDER BY reading_id ASC"
    );
    let heads_sql = format!(
        "SELECT astronaut_key, indicator, last_reading_id, last_hash, count
         FROM telemetry_heads {filter} ORDER BY astronaut_key ASC, indicator ASC"
    );

    let count = output.rows(
        "readings",
        conn,
        &readings_sql,
        rusqlite::params_from_iter(astronaut_key),
        |r| {
            let value_json: String = r.get(4)?;
            let observed_at_ms: i64 = r.get(6)?;
            Ok(json!({
                "reading_id": r.get::<_, i64>(0)?,
                "astronaut_key": r.get::<_, String>(1)?,
                "astronaut_name": r.get::<_, String>(2)?,
                "indicator": r.get::<_, String>(3)?,
                "value": serde_json::from_str::<Value>(&value_json).unwrap_or(Value::Null),
                "value_json": value_json,
                "unit": r.get::<_, String>(5)?,
                "observed_at": ts(observed_at_ms),
                "observed_at_ms": observed_at_ms,
                "batch_id": r.get::<_, String>(7)?,
                "source": r.get::<_, String>(8)?,
                "app_version": r.get::<_, String>(9)?,
                "prev_hash": r.get::<_, String>(10)?,
                "row_hash": r.get::<_, String>(11)?,
            }))
        },
    )?;
    output.rows(
        "heads",
        conn,
        &heads_sql,
        rusqlite::params_from_iter(astronaut_key),
        |r| {
            Ok(json!({
                "astronaut_key": r.get::<_, String>(0)?,
                "indicator": r.get::<_, String>(1)?,
                "last_reading_id": r.get::<_, i64>(2)?,
                "last_hash": r.get::<_, String>(3)?,
                "count": r.get::<_, i64>(4)?,
            }))
        },
    )?;
    let verified = verify_telemetry_in(conn, astronaut_key.map(str::to_owned))?;
    output.field("verification", serde_json::to_value(verified)?)?;
    Ok(count)
}
