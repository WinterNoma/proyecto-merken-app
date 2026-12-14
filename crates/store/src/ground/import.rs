use super::{
    CrewKey, expired, fixture_key, invalid_sample, load_state, save_state, selected_member,
    state::digest,
};
use crate::{
    ListTelemetryInput, Store, StoreError,
    pulse::target::action_context,
    records::{PreparedImport, ensure_demo_allowed, err, install_synthetic_in, prepare_synthetic},
    telemetry,
};
use pulsys_core::{catalog::Indicator, time::Timestamp};
use rusqlite::{Connection, TransactionBehavior};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

pub(crate) const LAST_IMPORT: &str = "ground.import.v1";
const PER_METRIC: u32 = 48;
const FEED_METRICS: [Indicator; 6] = [
    Indicator::HeartRate,
    Indicator::BloodPressure,
    Indicator::Glucose,
    Indicator::OxygenInBlood,
    Indicator::BodyTemperature,
    Indicator::DistanceFromEarth,
];

#[derive(Debug, Serialize)]
pub enum ImportInput {
    Feed(CrewKey),
    Archive {
        astronaut_id: String,
        display_name: String,
        records: Vec<Value>,
    },
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ImportApproval {
    pub anchor: Timestamp,
    pub token: String,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImportPreview {
    pub approval: ImportApproval,
    pub name: String,
    pub accepted: u32,
    pub excluded: u32,
    pub replaces_demo: bool,
    pub from: Timestamp,
    pub to: Timestamp,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum CrewOrigin {
    SimulatedFeed,
    SimulationArchive,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ImportReceipt {
    pub origin: CrewOrigin,
    pub name: String,
    pub imported: u32,
    pub excluded: u32,
}

#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct LastImport {
    approval: ImportApproval,
    input_digest: String,
    installed_revision: String,
    receipt: ImportReceipt,
}

struct Batch {
    id: String,
    name: String,
    rows: Vec<Value>,
    skipped: u32,
}

impl Store {
    pub fn last_simulation_import(
        &self,
        token: Option<&str>,
    ) -> Result<Option<ImportReceipt>, StoreError> {
        let tx = self.conn.unchecked_transaction()?;
        let active = revision(&tx)?;
        let receipt = load_state::<LastImport>(&tx, LAST_IMPORT)?
            .filter(|last| {
                last.installed_revision == active
                    && token.is_none_or(|token| token == last.approval.token)
            })
            .map(|last| last.receipt);
        tx.commit()?;
        Ok(receipt)
    }

    pub fn preview_simulation(
        &self,
        input: ImportInput,
        now: Timestamp,
    ) -> Result<ImportPreview, StoreError> {
        let tx = self.conn.unchecked_transaction()?;
        ensure_demo_allowed(&tx, "astronaut_id")?;
        let (preview, _) = prepare(&tx, input, now)?;
        tx.commit()?;
        Ok(preview)
    }

    pub fn confirm_simulation(
        &mut self,
        input: ImportInput,
        approval: ImportApproval,
        now: Timestamp,
    ) -> Result<ImportReceipt, StoreError> {
        let tx = self
            .conn
            .transaction_with_behavior(TransactionBehavior::Immediate)?;
        ensure_demo_allowed(&tx, "astronaut_id")?;
        let input_digest = digest(&input)?;
        let previous = match load_state::<LastImport>(&tx, LAST_IMPORT) {
            Err(error)
                if error.code == "integrity_error"
                    && error.field.as_deref() == Some(LAST_IMPORT) =>
            {
                None
            }
            result => result?,
        };
        if let Some(last) = previous
            && last.approval == approval
            && last.input_digest == input_digest
            && last.installed_revision == revision(&tx)?
        {
            tx.commit()?;
            return Ok(last.receipt);
        }
        if approval.anchor > now {
            return Err(expired());
        }
        let origin = match &input {
            ImportInput::Feed(_) => CrewOrigin::SimulatedFeed,
            ImportInput::Archive { .. } => CrewOrigin::SimulationArchive,
        };
        let (preview, prepared) = prepare(&tx, input, approval.anchor)?;
        if preview.approval != approval {
            return Err(expired());
        }
        let result = install_synthetic_in(&tx, prepared, now)?;
        let receipt = ImportReceipt {
            origin,
            name: result.display_name,
            imported: count(result.imported)?,
            excluded: preview.excluded,
        };
        let last = LastImport {
            approval,
            input_digest,
            installed_revision: revision(&tx)?,
            receipt,
        };
        save_state(&tx, LAST_IMPORT, &last)?;
        tx.commit()?;
        Ok(last.receipt)
    }
}

// A correction can change a DEMO without changing the profile or its generation.
fn revision(conn: &Connection) -> Result<String, StoreError> {
    let state: (String, i64, i64) = conn.query_row(
        "SELECT (SELECT value FROM sync_state WHERE key='demo_generation'),
                COALESCE((SELECT MAX(local_order) FROM records), 0),
                COALESCE((SELECT MAX(rowid) FROM events), 0)",
        [],
        |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)),
    )?;
    digest(&(action_context(conn, None)?, state))
}

fn count(n: usize) -> Result<u32, StoreError> {
    u32::try_from(n).map_err(|_| invalid_sample())
}

fn prepare(
    conn: &Connection,
    input: ImportInput,
    anchor: Timestamp,
) -> Result<(ImportPreview, PreparedImport), StoreError> {
    let request = digest(&input)?;
    let batch = match input {
        ImportInput::Feed(member) => feed(conn, &member)?,
        ImportInput::Archive {
            astronaut_id,
            display_name,
            records,
        } => {
            if records.len() > 5000
                || records.iter().any(|row| {
                    row.get("source").and_then(Value::as_str) != Some("simulation_archive")
                })
            {
                return Err(invalid_sample());
            }
            Batch {
                id: astronaut_id,
                name: display_name,
                rows: records,
                skipped: 0,
            }
        }
    };
    let prepared = prepare_synthetic(&batch.id, &batch.name, &batch.rows, anchor)?;
    let result = &prepared.result;
    let (Some(from), Some(to)) = (result.first_measured_at, result.last_measured_at) else {
        return Err(err(
            "invalid_value",
            "readings",
            "No compatible readings in this simulation",
        ));
    };
    let accepted = count(result.imported)?;
    let excluded = batch
        .skipped
        .checked_add(count(result.rejected)?)
        .ok_or_else(invalid_sample)?;
    let token = digest(&(
        "ground-v1",
        request,
        anchor,
        revision(conn)?,
        &batch.name,
        &batch.rows,
        accepted,
        excluded,
    ))?;
    let preview = ImportPreview {
        approval: ImportApproval { anchor, token },
        name: batch.name,
        accepted,
        excluded,
        replaces_demo: action_context(conn, None)?.demo_to_replace.is_some(),
        from,
        to,
    };
    Ok((preview, prepared))
}

fn feed(conn: &Connection, key: &CrewKey) -> Result<Batch, StoreError> {
    let member = selected_member(conn, key)?;
    let id = fixture_key(member.id);
    let check = telemetry::verify_telemetry_in(conn, Some(id.clone()))?;
    if !check.ok {
        return Err(err(
            "integrity_error",
            "telemetry",
            "The local simulation history failed verification",
        ));
    }
    let mut rows = Vec::new();
    for indicator in FEED_METRICS {
        let points = telemetry::list_telemetry_in(
            conn,
            ListTelemetryInput {
                astronaut_key: id.clone(),
                indicator: Some(indicator.as_str().into()),
                limit: Some(PER_METRIC),
                ..Default::default()
            },
        )?;
        for item in points.into_iter().rev() {
            if item.source != telemetry::FIXTURE_SOURCE || item.astronaut_name != member.name {
                return Err(invalid_sample());
            }
            rows.push(json!({
                "record_id": format!("sim-feed-{}", item.reading_id),
                "astronaut_id": id,
                "indicator": item.indicator,
                "value": item.value,
                "unit": item.unit,
                "measured_at": item.observed_at,
                "logged_at": item.observed_at,
                "source": "simulated_feed",
                "note": format!(
                    "The original simulation was observed at {}. No sensor time was provided.",
                    item.observed_at.to_rfc3339()
                ),
                "schema_version": 1,
                "app_version": item.app_version,
            }));
        }
    }
    let skipped = check
        .checked
        .checked_sub(count(rows.len())?)
        .ok_or_else(invalid_sample)?;
    Ok(Batch {
        id,
        name: member.name,
        rows,
        skipped,
    })
}
