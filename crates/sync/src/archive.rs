use std::collections::HashSet;

use pulsys_core::measurement::Measurement;
use pulsys_core::record::{RecordDto, RecordSource};
use pulsys_core::time::Timestamp;
use serde::Deserialize;
use serde_json::{Value, json};

use crate::SyncError;
use crate::simulation::{
    MAX_RECORDS, MAX_RESPONSE_BYTES, MAX_TOTAL_BYTES, SimAstronaut, parse_astronauts,
    parse_records_page, status_error, valid_astronaut_id,
};

mod fixtures;

pub fn sample_astronauts() -> Result<Vec<SimAstronaut>, SyncError> {
    read_astronauts(&fixtures::astronauts_response()?)
}

fn read_astronauts(raw: &[u8]) -> Result<Vec<SimAstronaut>, SyncError> {
    let mut bytes_read = 0;
    let body = decode_response(raw, &mut bytes_read)?;
    let astronauts = parse_astronauts(&body)?;
    let mut ids = HashSet::new();
    if body.get("simulation").and_then(Value::as_bool) != Some(true)
        || astronauts.is_empty()
        || astronauts.iter().any(|astronaut| {
            astronaut.display_name.trim().is_empty() || !ids.insert(&astronaut.astronaut_id)
        })
    {
        return Err(bad_response("Invalid archived simulation astronaut list"));
    }
    Ok(astronauts)
}

pub fn sample_records(astronaut_id: &str, anchor: Timestamp) -> Result<Vec<Value>, SyncError> {
    if !valid_astronaut_id(astronaut_id) {
        return Err(SyncError::new("invalid_value", "Invalid astronaut_id"));
    }
    let astronaut = fixtures::astronaut(astronaut_id).ok_or_else(|| status_error(404))?;
    read_records(astronaut_id, anchor, |cursor| {
        astronaut.records_response(cursor, anchor)
    })
}

fn read_records(
    astronaut_id: &str,
    anchor: Timestamp,
    mut fetch_page: impl FnMut(u64) -> Result<Vec<u8>, SyncError>,
) -> Result<Vec<Value>, SyncError> {
    let mut cursor = 0;
    let mut bytes_read = 0;
    let mut records = Vec::new();
    let mut ids = HashSet::new();
    loop {
        let body = decode_response(&fetch_page(cursor)?, &mut bytes_read)?;
        let (page, next) = parse_records_page(&body, cursor)?;
        if page.is_empty()
            || (next.is_none()
                && body
                    .get("next_cursor")
                    .is_some_and(|cursor| !cursor.is_null()))
        {
            return Err(bad_response("Incomplete archived simulation pagination"));
        }
        if records.len().saturating_add(page.len()) > MAX_RECORDS {
            return Err(too_much_data());
        }
        for mut record in page {
            let id = validate_record(&record, astronaut_id, anchor)?;
            if !ids.insert(id) {
                return Err(bad_response("Duplicate archived simulation record"));
            }
            let source = record.get_mut("source").ok_or_else(invalid_record)?;
            *source = json!(RecordSource::SimulationArchive);
            records.push(record);
        }
        match next {
            Some(next) => cursor = next,
            None => return Ok(records),
        }
    }
}

fn validate_record(
    record: &Value,
    astronaut_id: &str,
    anchor: Timestamp,
) -> Result<String, SyncError> {
    let dto = RecordDto::deserialize(record).map_err(|_| invalid_record())?;
    if record.get("astronaut_id").and_then(Value::as_str) != Some(astronaut_id)
        || !valid_astronaut_id(&dto.record_id)
        || dto.schema_version != 1
        || dto.source != RecordSource::Garmin
        || dto.measured_at > dto.logged_at
        || dto.logged_at > anchor
    {
        return Err(invalid_record());
    }
    Measurement::validate(dto.indicator, &dto.value, Some(&dto.unit))
        .map_err(|_| invalid_record())?;
    Ok(dto.record_id)
}

fn decode_response(raw: &[u8], bytes_read: &mut usize) -> Result<Value, SyncError> {
    *bytes_read = bytes_read.saturating_add(raw.len());
    if raw.len() > MAX_RESPONSE_BYTES as usize || *bytes_read > MAX_TOTAL_BYTES {
        return Err(too_much_data());
    }
    serde_json::from_slice(raw).map_err(|_| bad_response("Invalid archived simulation JSON"))
}

fn invalid_record() -> SyncError {
    bad_response("Invalid archived simulation record")
}

fn bad_response(message: &str) -> SyncError {
    SyncError::new("bad_response", message)
}

fn too_much_data() -> SyncError {
    SyncError::new(
        "too_much_data",
        "The archived simulation exceeds its data limits",
    )
}

#[cfg(test)]
mod tests;
