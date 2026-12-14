mod checkpoint;
mod import;
pub(crate) use checkpoint::heads_present;
mod state;
#[cfg(test)]
mod tests;

pub(crate) use import::LAST_IMPORT;
pub use import::{CrewOrigin, ImportApproval, ImportInput, ImportPreview, ImportReceipt};
use state::{load_state, save_state};

use crate::{
    ListTelemetryInput, Store, StoreError, TelemetryItem, TelemetryReadingInput,
    VerifyTelemetryResult, records::err, telemetry,
};
use pulsys_core::{
    observation::{CrewSample, Observation, TelemetryMetric},
    time::Timestamp,
    validate_text,
};
use rusqlite::{Connection, TransactionBehavior};
use serde::{Deserialize, Serialize};
use std::collections::HashSet;

const SNAPSHOT: &str = "ground.fixture.v1";

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct GroundSnapshot {
    pub snapshot_id: String,
    pub received_at: Timestamp,
    pub members: Vec<CrewSample>,
    pub stored: u32,
    pub skipped: u32,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct CrewKey {
    pub snapshot_id: String,
    pub member_id: i64,
}

#[derive(Clone, Debug)]
pub struct TelemetryQuery {
    pub member: CrewKey,
    pub metric: Option<TelemetryMetric>,
    pub from: Option<Timestamp>,
    pub to: Option<Timestamp>,
    pub limit: u32,
}

#[derive(Debug)]
pub struct TelemetryPoint {
    pub reading_id: i64,
    pub reading: Observation,
    pub observed_at: Timestamp,
    pub batch_id: String,
    pub previous_hash: String,
    pub row_hash: String,
}

impl GroundSnapshot {
    fn validate(&self) -> Result<(), StoreError> {
        let mut ids = HashSet::new();
        if self.members.is_empty() || self.members.len() > 100 {
            return Err(invalid_sample());
        }
        for member in &self.members {
            validate_text("name", &member.name, 100)?;
            if member.name.trim().is_empty()
                || member.id <= 0
                || !ids.insert(member.id)
                || member.linked != member.assessment.is_some()
                || member.readings.len() > 10
            {
                return Err(invalid_sample());
            }
            let mut metrics = HashSet::new();
            for reading in &member.readings {
                let (key, unit, value) = reading.telemetry();
                if !metrics.insert(key)
                    || Observation::from_telemetry(key, unit, &value).as_ref() != Some(reading)
                {
                    return Err(invalid_sample());
                }
            }
        }
        Ok(())
    }

    fn readings(&self) -> Vec<TelemetryReadingInput> {
        self.members
            .iter()
            .flat_map(|member| {
                member.readings.iter().map(move |reading| {
                    let (indicator, unit, value) = reading.telemetry();
                    TelemetryReadingInput {
                        astronaut_key: fixture_key(member.id),
                        astronaut_name: member.name.clone(),
                        indicator: indicator.into(),
                        unit: unit.into(),
                        value,
                    }
                })
            })
            .collect()
    }
}

fn invalid_sample() -> StoreError {
    err(
        "invalid_value",
        "snapshot",
        "Inconsistent simulated readings",
    )
}

fn expired() -> StoreError {
    err(
        "action_expired",
        "snapshot",
        "Read the current simulation and review the change again",
    )
}

fn fixture_key(id: i64) -> String {
    format!("fixture:ground:{id}")
}

fn read_snapshot(conn: &Connection) -> Result<Option<GroundSnapshot>, StoreError> {
    let snapshot = load_state::<GroundSnapshot>(conn, SNAPSHOT)?;
    if let Some(sample) = &snapshot {
        sample.validate()?;
    }
    Ok(snapshot)
}

// A manual refresh may rebuild a corrupt cache, but it cannot authorize a journal import.
fn refresh_base(conn: &Connection) -> Result<Option<GroundSnapshot>, StoreError> {
    match read_snapshot(conn) {
        Err(error)
            if error.code == "integrity_error" && error.field.as_deref() == Some(SNAPSHOT) =>
        {
            Ok(None)
        }
        result => result,
    }
}

fn selected_member(conn: &Connection, key: &CrewKey) -> Result<CrewSample, StoreError> {
    read_snapshot(conn)?
        .filter(|snapshot| snapshot.snapshot_id == key.snapshot_id)
        .and_then(|snapshot| {
            snapshot
                .members
                .into_iter()
                .find(|row| row.id == key.member_id)
        })
        .ok_or_else(expired)
}

impl Store {
    pub fn cached_snapshot(&self) -> Result<Option<GroundSnapshot>, StoreError> {
        read_snapshot(&self.conn)
    }

    pub fn next_fixture_frame(&self, now: Timestamp) -> Result<bool, StoreError> {
        checkpoint::next_frame(&self.conn, now)
    }

    pub fn replace_fixture(
        &mut self,
        previous_id: Option<&str>,
        members: Vec<CrewSample>,
        now: Timestamp,
        app_version: &str,
    ) -> Result<GroundSnapshot, StoreError> {
        let snapshot_id = self.new_id(now)?;
        let tx = self
            .conn
            .transaction_with_behavior(TransactionBehavior::Immediate)?;
        let frame = checkpoint::advance(&tx, previous_id, now, &snapshot_id)?;
        let mut snapshot = GroundSnapshot {
            snapshot_id,
            received_at: now,
            members,
            stored: 0,
            skipped: 0,
        };
        snapshot.validate()?;
        let readings = snapshot.readings();
        if readings.is_empty() {
            return Err(invalid_sample());
        }
        for batch in readings.chunks(64) {
            let result =
                telemetry::record_fixture_in(&tx, batch, now, app_version, &snapshot.snapshot_id)?;
            snapshot.stored += result.stored;
            snapshot.skipped += result.skipped;
        }
        checkpoint::seal(&tx, frame, &snapshot)?;
        save_state(&tx, SNAPSHOT, &snapshot)?;
        tx.commit()?;
        Ok(snapshot)
    }

    pub fn list_fixture_telemetry(
        &self,
        query: TelemetryQuery,
    ) -> Result<Vec<TelemetryPoint>, StoreError> {
        if !(1..=1000).contains(&query.limit)
            || matches!((query.from, query.to),(Some(a),Some(b)) if a>b)
        {
            return Err(err("invalid_value", "query", "Invalid telemetry bounds"));
        }
        let tx = self.conn.unchecked_transaction()?;
        let member = selected_member(&tx, &query.member)?;
        let rows = telemetry::list_telemetry_in(
            &tx,
            ListTelemetryInput {
                astronaut_key: fixture_key(member.id),
                indicator: query.metric.map(|m| m.key().into()),
                from: query.from,
                to: query.to,
                limit: Some(query.limit),
            },
        )?;
        let points = rows
            .into_iter()
            .map(|row| point(row, &member))
            .collect::<Result<_, _>>()?;
        tx.commit()?;
        Ok(points)
    }

    pub fn verify_fixture(&self, member: &CrewKey) -> Result<VerifyTelemetryResult, StoreError> {
        let tx = self.conn.unchecked_transaction()?;
        let selected = selected_member(&tx, member)?;
        let result = telemetry::verify_telemetry_in(&tx, Some(fixture_key(selected.id)))?;
        tx.commit()?;
        Ok(result)
    }
}

fn point(row: TelemetryItem, member: &CrewSample) -> Result<TelemetryPoint, StoreError> {
    if row.source != telemetry::FIXTURE_SOURCE || row.astronaut_name != member.name {
        return Err(invalid_sample());
    }
    let reading = Observation::from_telemetry(&row.indicator, &row.unit, &row.value)
        .ok_or_else(invalid_sample)?;
    Ok(TelemetryPoint {
        reading_id: row.reading_id,
        reading,
        observed_at: row.observed_at,
        batch_id: row.batch_id,
        previous_hash: row.prev_hash,
        row_hash: row.row_hash,
    })
}
