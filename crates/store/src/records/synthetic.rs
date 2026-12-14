use super::{PreparedImport, ensure_demo_allowed, err, insert_record};
use crate::{StoreError, api::ImportResult, profile::ASTRONAUT_ID_FIELD};
use pulsys_core::{
    catalog::BodyZone, measurement::Measurement, record::RecordDto, rules::FUTURE, time::Timestamp,
    validate_text,
};
use rusqlite::Transaction;
use serde::Deserialize;
use serde_json::{Value, json};
use std::collections::HashSet;

pub(crate) fn prepare_synthetic(
    astronaut_id: &str,
    display_name: &str,
    records: &[Value],
    now: Timestamp,
) -> Result<PreparedImport, StoreError> {
    validate_text("display_name", display_name, 200)?;
    if display_name.trim().is_empty() {
        return Err(err(
            "invalid_value",
            "display_name",
            "Display name is empty",
        ));
    }
    if astronaut_id.trim().is_empty() {
        return Err(err(
            "invalid_schema",
            ASTRONAUT_ID_FIELD,
            "The profile needs a stable astronaut ID",
        ));
    }

    // Evaluation can otherwise interpret measurements from a different clock as recent.
    let latest = now.saturating_add_ms(FUTURE);
    let mut seen = HashSet::new();
    let accepted: Vec<_> = records
        .iter()
        .filter_map(|raw| prepare_record(astronaut_id, raw, latest))
        .filter(|(record, _)| seen.insert(record.record_id.clone()))
        .collect();
    let result = ImportResult {
        astronaut_id: astronaut_id.to_owned(),
        display_name: display_name.to_owned(),
        imported: accepted.len(),
        rejected: records.len() - accepted.len(),
        first_measured_at: accepted.iter().map(|(record, _)| record.measured_at).min(),
        last_measured_at: accepted.iter().map(|(record, _)| record.measured_at).max(),
    };
    Ok(PreparedImport {
        result,
        records: accepted,
    })
}

fn prepare_record(
    astronaut_id: &str,
    raw: &Value,
    latest: Timestamp,
) -> Option<(RecordDto, Option<BodyZone>)> {
    if raw.get("astronaut_id").and_then(Value::as_str) != Some(astronaut_id) {
        return None;
    }
    let mut record = RecordDto::deserialize(raw).ok()?;
    if !synthetic_dto_ok(&record, latest) {
        return None;
    }
    let measurement =
        Measurement::validate(record.indicator, &record.value, Some(&record.unit)).ok()?;
    // Imported readings stand alone since the source may omit correction ancestors.
    record.replaces = None;
    record.value = measurement.to_value();
    Some((record, measurement.body_zone()))
}

pub(crate) fn install_synthetic_in(
    tx: &Transaction<'_>,
    prepared: PreparedImport,
    now: Timestamp,
) -> Result<ImportResult, StoreError> {
    ensure_demo_allowed(tx, "astronaut_id")?;
    let PreparedImport { result, records } = prepared;
    if records.is_empty() {
        return Ok(result);
    }
    let profile = json!({
        "astronaut": {
            "astronaut_id": result.astronaut_id,
            "display_name": format!("SIMULATION {}", result.display_name),
        },
        "medical_profile": {"profile_version": 1},
        "medical_conditions": [],
    });
    crate::clear_demo_in(tx)?;
    crate::upsert_profile_in(tx, &profile, true, now)?;
    for (record, zone) in &records {
        insert_record(tx, record, *zone, &record.record_id, true)?;
    }
    Ok(result)
}

fn synthetic_dto_ok(dto: &RecordDto, latest: Timestamp) -> bool {
    let id_ok = |id: &str| !id.trim().is_empty() && id.chars().count() <= 64;
    let text_ok = |text: &Option<String>, max: usize| {
        text.as_deref()
            .is_none_or(|text| validate_text("text", text, max).is_ok())
    };
    dto.schema_version == 1
        && id_ok(&dto.record_id)
        && dto.external_id.as_deref().is_none_or(id_ok)
        && text_ok(&dto.note, 2000)
        && text_ok(&dto.app_version, 64)
        && dto.measured_at <= latest
        && dto.logged_at <= latest
}
