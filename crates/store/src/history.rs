use crate::{
    Store, StoreError,
    pulse::checked_timestamp,
    reading::{RecordPoint, RecordQuery, RecordValue},
    record_graph::{correction_root, winning_record},
    records::{DEFAULT_LIMIT, err, validated_record},
};
use pulsys_core::{
    catalog::{BodyZone, Indicator},
    measurement::Measurement,
    record::RecordSource,
    rules,
    time::Timestamp,
};
use rusqlite::{Connection, Row, params};
use std::collections::HashMap;

#[cfg(test)]
mod tests;

const MAX_HISTORY_LIMIT: usize = 2_000;

const HISTORY_CANDIDATES: &str = "
SELECT record_id, replaces, value_json, unit, source, measured_at, logged_at, is_demo, note,
       measured_at > min(coalesce(received_at, logged_at), 9223372036854775807 - ?5) + ?5
           AS future_timestamp
FROM records INDEXED BY records_indicator_history
WHERE indicator = ?1 AND measured_at BETWEEN ?2 AND ?3 AND is_demo IN (0, 1)
  AND (?4 IS NULL OR body_zone = ?4)
  AND (?6 OR NOT future_timestamp)
  AND CASE WHEN indicator = 'symptom'
           THEN pulsys_valid_graph_record(indicator, value_json, unit, source, body_zone)
           ELSE body_zone IS NULL AND pulsys_valid_history_record(indicator, value_json, unit, source)
      END
ORDER BY measured_at DESC, local_order DESC";

pub(super) struct HistoryFilter {
    pub indicator: Indicator,
    pub body_zone: Option<BodyZone>,
    pub from: Option<Timestamp>,
    pub to: Option<Timestamp>,
    pub limit: Option<usize>,
    pub include_superseded: bool,
}

impl TryFrom<RecordQuery> for HistoryFilter {
    type Error = StoreError;

    fn try_from(query: RecordQuery) -> Result<Self, Self::Error> {
        let from = query
            .from_ms
            .map(|ms| checked_timestamp(ms, "from_ms"))
            .transpose()?;
        let to = query
            .to_ms
            .map(|ms| checked_timestamp(ms, "to_ms"))
            .transpose()?;
        if matches!((from, to), (Some(from), Some(to)) if from > to) {
            return Err(err(
                "invalid_value",
                "to_ms",
                "The end of the interval precedes its start",
            ));
        }
        if query.body_zone.is_some() && query.indicator != Indicator::Symptom {
            return Err(err(
                "invalid_value",
                "body_zone",
                "A body zone can only be selected for symptoms",
            ));
        }
        Ok(Self {
            indicator: query.indicator,
            body_zone: query.body_zone,
            from,
            to,
            limit: query.limit,
            include_superseded: query.include_superseded,
        })
    }
}

pub(super) struct HistoryVersion {
    pub record_id: String,
    pub root_id: String,
    pub replaces: Option<String>,
    effective: bool,
    superseded_by: Option<String>,
    future_timestamp: bool,
}

pub(super) struct HistoryMeasurement {
    pub value: Measurement,
    pub unit: String,
    pub source: RecordSource,
    pub measured_at_ms: i64,
    pub logged_at_ms: i64,
    pub is_demo: bool,
}

impl HistoryMeasurement {
    pub(super) fn read(indicator: Indicator, row: &Row<'_>) -> Result<Self, StoreError> {
        let value: String = row.get("value_json")?;
        let unit: String = row.get("unit")?;
        let source: String = row.get("source")?;
        let Some((value, _, source)) = validated_record(indicator.as_str(), &value, &unit, &source)
        else {
            return Err(StoreError::storage());
        };
        Ok(Self {
            value,
            unit,
            source,
            measured_at_ms: row.get("measured_at")?,
            logged_at_ms: row.get("logged_at")?,
            is_demo: row.get("is_demo")?,
        })
    }
}

impl Store {
    pub fn record_history(&self, query: RecordQuery) -> Result<Vec<RecordPoint>, StoreError> {
        let filter = HistoryFilter::try_from(query)?;
        let indicator = filter.indicator;
        self.history_points(filter, |row, version| record_point(indicator, row, version))
    }

    pub(super) fn history_points<T>(
        &self,
        filter: HistoryFilter,
        project: impl Fn(&Row<'_>, HistoryVersion) -> Result<T, StoreError>,
    ) -> Result<Vec<T>, StoreError> {
        let limit = filter
            .limit
            .unwrap_or(DEFAULT_LIMIT)
            .clamp(1, MAX_HISTORY_LIMIT);
        let tx = self.conn.unchecked_transaction()?;
        let mut statement = tx.prepare_cached(HISTORY_CANDIDATES)?;
        let mut rows = statement.query(params![
            filter.indicator.as_str(),
            filter.from.map_or(i64::MIN, Timestamp::millis),
            filter.to.map_or(i64::MAX, Timestamp::millis),
            filter.body_zone.map(BodyZone::as_str),
            rules::FUTURE,
            filter.include_superseded,
        ])?;
        let mut winners = HashMap::new();
        let mut points = Vec::new();
        while points.len() < limit {
            let Some(row) = rows.next()? else { break };
            let version = history_version(&tx, &mut winners, row)?;
            if filter.include_superseded || version.effective {
                points.push(project(row, version)?);
            }
        }
        Ok(points)
    }
}

fn history_version(
    conn: &Connection,
    winners: &mut HashMap<String, Option<String>>,
    row: &Row<'_>,
) -> Result<HistoryVersion, StoreError> {
    let record_id: String = row.get("record_id")?;
    let replaces: Option<String> = row.get("replaces")?;
    let future_timestamp: bool = row.get("future_timestamp")?;
    let root = if replaces.is_some() {
        correction_root(conn, &record_id)?
    } else {
        Some(record_id.clone())
    };
    let winner = match root.as_deref() {
        _ if future_timestamp => None,
        Some(root_id) => cached_winner(conn, winners, root_id)?,
        None => Some(record_id.clone()),
    };
    let effective = winner.as_deref() == Some(record_id.as_str());
    Ok(HistoryVersion {
        root_id: root.unwrap_or_else(|| record_id.clone()),
        record_id,
        replaces,
        effective,
        superseded_by: winner.filter(|_| !effective),
        future_timestamp,
    })
}

fn cached_winner(
    conn: &Connection,
    winners: &mut HashMap<String, Option<String>>,
    root_id: &str,
) -> Result<Option<String>, StoreError> {
    if let Some(winner) = winners.get(root_id) {
        return Ok(winner.clone());
    }
    let winner = winning_record(conn, root_id)?;
    if winners.len() < MAX_HISTORY_LIMIT {
        winners.insert(root_id.to_owned(), winner.clone());
    }
    Ok(winner)
}

fn record_point(
    indicator: Indicator,
    row: &Row<'_>,
    version: HistoryVersion,
) -> Result<RecordPoint, StoreError> {
    let reading = HistoryMeasurement::read(indicator, row)?;
    Ok(RecordPoint {
        record_id: version.record_id,
        root_id: version.root_id,
        replaces: version.replaces,
        value: RecordValue::try_from(&reading.value)?,
        note: row.get("note")?,
        source: reading.source,
        measured_at_ms: reading.measured_at_ms,
        logged_at_ms: reading.logged_at_ms,
        is_demo: reading.is_demo,
        effective: version.effective,
        superseded_by: version.superseded_by,
        future_timestamp: version.future_timestamp,
    })
}
