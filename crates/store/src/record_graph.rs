use crate::{
    StoreError,
    records::{record_zone_matches, validated_record},
};
use pulsys_core::{measurement::Measurement, rules};
use rusqlite::{
    Connection, OptionalExtension,
    functions::{Context, FunctionFlags},
    params,
};

pub(crate) const VALID_RECORD_FUNCTION: &str = "pulsys_valid_history_record";

// UNION deduplica los enlaces visitados para que las cadenas circulares terminen.
const CORRECTION_ROOT: &str = "
WITH RECURSIVE ancestors(record_id, replaces, indicator, body_zone, is_demo) AS (
    SELECT record_id, replaces, indicator, body_zone, is_demo FROM records
    WHERE record_id = ?1 AND is_demo IN (0, 1)
      AND pulsys_valid_graph_record(indicator, value_json, unit, source, body_zone)
    UNION
    SELECT parent.record_id, parent.replaces, parent.indicator, parent.body_zone, parent.is_demo
    FROM ancestors a JOIN records parent ON parent.record_id = a.replaces
    WHERE parent.indicator = a.indicator AND parent.body_zone IS a.body_zone
      AND parent.is_demo = a.is_demo
      AND pulsys_valid_graph_record(parent.indicator, parent.value_json, parent.unit,
                                    parent.source, parent.body_zone)
)
SELECT record_id FROM ancestors WHERE replaces IS NULL";

const WINNING_RECORD: &str = "
WITH RECURSIVE members(record_id, seq, local_order, measured_at, logged_at, received_at,
                       indicator, body_zone, is_demo) AS (
    SELECT record_id, seq, local_order, measured_at, logged_at, received_at,
           indicator, body_zone, is_demo FROM records
    WHERE record_id = ?1 AND replaces IS NULL AND is_demo IN (0, 1)
      AND pulsys_valid_graph_record(indicator, value_json, unit, source, body_zone)
    UNION ALL
    SELECT child.record_id, child.seq, child.local_order, child.measured_at,
           child.logged_at, child.received_at, child.indicator, child.body_zone, child.is_demo
    FROM members m JOIN records child ON child.replaces = m.record_id
    WHERE child.indicator = m.indicator AND child.body_zone IS m.body_zone
      AND child.is_demo = m.is_demo
      AND pulsys_valid_graph_record(child.indicator, child.value_json, child.unit,
                                    child.source, child.body_zone)
)
SELECT record_id FROM members
WHERE measured_at <= min(coalesce(received_at, logged_at), 9223372036854775807 - ?2) + ?2
ORDER BY (seq IS NULL) DESC, seq DESC, local_order DESC, record_id DESC
LIMIT 1";

pub(crate) fn register_record_validation(conn: &Connection) -> Result<(), StoreError> {
    let flags = FunctionFlags::SQLITE_UTF8 | FunctionFlags::SQLITE_DETERMINISTIC;
    conn.create_scalar_function(VALID_RECORD_FUNCTION, 4, flags, valid_record_from_sql)?;
    conn.create_scalar_function("pulsys_valid_graph_record", 5, flags, |context| {
        let zone: Option<String> = context.get(4)?;
        Ok(measurement_from_sql(context)?
            .is_some_and(|measurement| record_zone_matches(&measurement, zone.as_deref())))
    })?;
    Ok(())
}

pub(crate) fn valid_record_from_sql(context: &mut Context<'_>) -> rusqlite::Result<bool> {
    Ok(measurement_from_sql(context)?.is_some())
}

fn measurement_from_sql(context: &Context<'_>) -> rusqlite::Result<Option<Measurement>> {
    let indicator: String = context.get(0)?;
    let value: String = context.get(1)?;
    let unit: String = context.get(2)?;
    let source: String = context.get(3)?;
    Ok(validated_record(&indicator, &value, &unit, &source).map(|(measurement, _, _)| measurement))
}

pub(crate) fn correction_root(
    conn: &Connection,
    record_id: &str,
) -> Result<Option<String>, StoreError> {
    conn.prepare_cached(CORRECTION_ROOT)?
        .query_row([record_id], |row| row.get(0))
        .optional()
        .map_err(StoreError::from)
}

pub(crate) fn winning_record(
    conn: &Connection,
    root_id: &str,
) -> Result<Option<String>, StoreError> {
    conn.prepare_cached(WINNING_RECORD)?
        .query_row(params![root_id, rules::FUTURE], |row| row.get(0))
        .optional()
        .map_err(StoreError::from)
}
