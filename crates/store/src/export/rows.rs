use super::{output::Object, parse_or_raw, ts, ts_opt};
use crate::{StoreError, record_graph::correction_root};
use rusqlite::{Connection, OptionalExtension, Row};
use serde_json::{Map, Value, json};

fn sync_label(
    is_demo: bool,
    outbox_state: Option<String>,
    seq: Option<i64>,
    received_at: Option<i64>,
) -> &'static str {
    match (is_demo, outbox_state.as_deref(), seq, received_at) {
        (false, Some("pending"), _, _) => "pending",
        (false, Some("failed"), _, _) => "failed",
        (false, _, Some(seq), Some(_)) if seq > 0 => "synced",
        _ => "local_only",
    }
}

pub(super) fn profile(conn: &Connection) -> Result<Value, StoreError> {
    let row: Option<(String, String, String, bool, i64)> = conn
        .query_row(
            "SELECT astronaut_json, medical_profile_json, medical_conditions_json, is_demo, updated_at
             FROM profile WHERE id = 1",
            [],
            |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?, r.get(4)?)),
        )
        .optional()?;
    Ok(match row {
        None => Value::Null,
        Some((astronaut, medical, conditions, is_demo, updated_at)) => json!({
            "astronaut": parse_or_raw(&astronaut),
            "medical_profile": parse_or_raw(&medical),
            "medical_conditions": parse_or_raw(&conditions),
            "is_demo": is_demo,
            "updated_at": ts(updated_at),
        }),
    })
}

pub(super) fn records(output: &mut Object<'_>, conn: &Connection) -> Result<u32, StoreError> {
    output.rows(
        "records",
        conn,
        "SELECT r.record_id, r.indicator, r.body_zone, r.value_json, r.unit, r.measured_at,
                r.logged_at, r.source, r.interpreted_by_json, r.replaces, r.note,
                r.seq, r.received_at, r.is_demo, o.state
         FROM records r
         LEFT JOIN outbox o ON o.entity = 'record' AND o.entity_id = r.record_id
         ORDER BY r.local_order",
        [],
        |row| record(conn, row),
    )
}

fn record(conn: &Connection, row: &Row<'_>) -> Result<Value, StoreError> {
    let record_id: String = row.get(0)?;
    let value_json: String = row.get(3)?;
    let interpreted_by: Option<String> = row.get(8)?;
    let replaces: Option<String> = row.get(9)?;
    let seq: Option<i64> = row.get(11)?;
    let received_at: Option<i64> = row.get(12)?;
    let is_demo: bool = row.get(13)?;
    let root_id = if replaces.is_some() {
        correction_root(conn, &record_id)?
    } else {
        None
    };
    Ok(json!({
        "record_id": record_id,
        "indicator": row.get::<_, String>(1)?,
        "body_zone": row.get::<_, Option<String>>(2)?,
        "value": parse_or_raw(&value_json),
        "unit": row.get::<_, String>(4)?,
        "measured_at": ts(row.get(5)?),
        "logged_at": ts(row.get(6)?),
        "source": row.get::<_, String>(7)?,
        "interpreted_by": interpreted_by.as_deref().map_or(Value::Null, parse_or_raw),
        "replaces": replaces,
        "root_id": root_id.as_deref().unwrap_or(&record_id),
        "note": row.get::<_, Option<String>>(10)?,
        "seq": seq,
        "received_at": ts_opt(received_at),
        "is_demo": is_demo,
        "sync": sync_label(is_demo, row.get(14)?, seq, received_at),
    }))
}

pub(super) fn events(output: &mut Object<'_>, conn: &Connection) -> Result<u32, StoreError> {
    output.rows(
        "events",
        conn,
        "SELECT e.event_id, e.kind, e.certainty, e.message, e.body_zone, e.priority,
                e.occurred_at, e.logged_at, e.seq, e.received_at, e.is_demo, o.state
         FROM events e
         LEFT JOIN outbox o ON o.entity = 'event' AND o.entity_id = e.event_id
         ORDER BY e.occurred_at ASC, e.rowid ASC",
        [],
        |r| {
            let seq: Option<i64> = r.get(8)?;
            let received_at: Option<i64> = r.get(9)?;
            let is_demo: bool = r.get(10)?;
            Ok(json!({
                "event_id": r.get::<_, String>(0)?,
                "kind": r.get::<_, String>(1)?,
                "certainty": r.get::<_, String>(2)?,
                "message": r.get::<_, Option<String>>(3)?,
                "body_zone": r.get::<_, Option<String>>(4)?,
                "priority": r.get::<_, String>(5)?,
                "occurred_at": ts(r.get(6)?),
                "logged_at": ts(r.get(7)?),
                "seq": seq,
                "received_at": ts_opt(received_at),
                "is_demo": is_demo,
                "sync": sync_label(is_demo, r.get(11)?, seq, received_at),
            }))
        },
    )
}

pub(super) fn evaluations(output: &mut Object<'_>, conn: &Connection) -> Result<u32, StoreError> {
    output.rows(
        "evaluations",
        conn,
        "SELECT evaluation_id, series_key, payload_json, evaluated_at, is_demo
         FROM evaluations ORDER BY evaluated_at ASC, rowid ASC",
        [],
        |r| {
            let payload: String = r.get(2)?;
            Ok(json!({
                "evaluation_id": r.get::<_, String>(0)?,
                "series_key": r.get::<_, String>(1)?,
                "evaluated_at": ts(r.get(3)?),
                "is_demo": r.get::<_, bool>(4)?,
                "payload": parse_or_raw(&payload),
            }))
        },
    )
}

pub(super) fn outbox(output: &mut Object<'_>, conn: &Connection) -> Result<u32, StoreError> {
    let mut pending: u32 = 0;
    output.rows(
        "outbox",
        conn,
        "SELECT outbox_id, entity, entity_id, payload_json, state, attempts, last_error, created_at
         FROM outbox ORDER BY outbox_id ASC",
        [],
        |r| {
            let payload: String = r.get(3)?;
            let state: String = r.get(4)?;
            if state == "pending" {
                pending = pending.saturating_add(1);
            }
            Ok(json!({
                "outbox_id": r.get::<_, i64>(0)?,
                "entity": r.get::<_, String>(1)?,
                "entity_id": r.get::<_, String>(2)?,
                "state": state,
                "attempts": r.get::<_, i64>(5)?,
                "last_error": r.get::<_, Option<String>>(6)?,
                "created_at": ts(r.get(7)?),
                "payload": parse_or_raw(&payload),
            }))
        },
    )?;
    Ok(pending)
}

pub(super) fn pulled_changes(output: &mut Object<'_>, conn: &Connection) -> Result<(), StoreError> {
    output.rows(
        "pulled_changes",
        conn,
        "SELECT seq, entity, entity_id, payload_json, applied_at FROM pulled_changes ORDER BY seq ASC",
        [],
        |r| {
            let payload: String = r.get(3)?;
            Ok(json!({
                "seq": r.get::<_, i64>(0)?,
                "entity": r.get::<_, String>(1)?,
                "entity_id": r.get::<_, String>(2)?,
                "applied_at": ts(r.get(4)?),
                "payload": parse_or_raw(&payload),
            }))
        },
    )?;
    Ok(())
}

pub(super) fn sync_state(conn: &Connection) -> Result<Value, StoreError> {
    let mut stmt = conn.prepare(
        "SELECT key, value FROM sync_state
         WHERE key IN ('pull_cursor', 'last_pull_at', 'last_push_at')
         ORDER BY key ASC",
    )?;
    let rows = stmt.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?)))?;
    let mut map = Map::new();
    for row in rows {
        let (key, value) = row?;
        map.insert(key, Value::String(value));
    }
    Ok(Value::Object(map))
}
