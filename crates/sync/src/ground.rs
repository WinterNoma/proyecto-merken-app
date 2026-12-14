mod fixture;
mod row;

use std::collections::{HashMap, HashSet};
use std::fmt;

use pulsys_core::observation::{ContextAction, CrewSample};
use serde::de::{self, DeserializeOwned, SeqAccess, Visitor};
use serde::{Deserialize, Deserializer};
use serde_json::value::RawValue;

use crate::SyncError;
use row::GroundRow;

pub use fixture::sample_snapshot;

const MAX_CREW: usize = 100;
const MAX_SNAPSHOT_BYTES: usize = 2 * 1024 * 1024;
const MAX_CONTEXT_BYTES: usize = 32 * 1024;

struct RosterRows<'a>(Vec<&'a RawValue>);

impl<'de> Deserialize<'de> for RosterRows<'de> {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        deserializer.deserialize_seq(RosterVisitor)
    }
}

struct RosterVisitor;

impl<'de> Visitor<'de> for RosterVisitor {
    type Value = RosterRows<'de>;

    fn expecting(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(formatter, "an array of 1 to {MAX_CREW} astronaut rows")
    }

    fn visit_seq<A: SeqAccess<'de>>(self, mut rows: A) -> Result<Self::Value, A::Error> {
        let mut roster = Vec::new();
        while let Some(row) = rows.next_element()? {
            if roster.len() == MAX_CREW {
                return Err(de::Error::invalid_length(MAX_CREW + 1, &self));
            }
            roster.push(row);
        }
        if roster.is_empty() {
            return Err(de::Error::invalid_length(0, &self));
        }
        Ok(RosterRows(roster))
    }
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct GroundContext {
    core_action: String,
}

pub fn parse_snapshot(
    roster: &[u8],
    contexts: &[(i64, &[u8])],
) -> Result<Vec<CrewSample>, SyncError> {
    check_input_limits(roster, contexts)?;

    let RosterRows(roster) =
        serde_json::from_slice(roster).map_err(|_| bad("Invalid historical astronaut roster"))?;

    let mut contexts_by_id = HashMap::with_capacity(contexts.len());
    for &(id, body) in contexts {
        if contexts_by_id.insert(id, body).is_some() {
            return Err(bad("Duplicate astronaut context"));
        }
    }

    let mut ids = HashSet::with_capacity(roster.len());
    let mut crew = Vec::with_capacity(roster.len());
    for raw in roster {
        let row =
            parse_object::<GroundRow>(raw.get().as_bytes(), "Invalid historical astronaut row")?;
        if row.id <= 0 || !ids.insert(row.id) {
            return Err(bad("Astronaut IDs must be positive and unique"));
        }
        let context = contexts_by_id.remove(&row.id);
        let assessment = parse_context(row.garmin_linked, context)?;
        crew.push(row.into_sample(assessment)?);
    }
    if !contexts_by_id.is_empty() {
        return Err(bad("Context supplied for an unknown astronaut"));
    }
    Ok(crew)
}

fn check_input_limits(roster: &[u8], contexts: &[(i64, &[u8])]) -> Result<(), SyncError> {
    let mut remaining = MAX_SNAPSHOT_BYTES
        .checked_sub(roster.len())
        .ok_or_else(too_large)?;
    if contexts.len() > MAX_CREW {
        return Err(bad("Too many astronaut contexts"));
    }
    for &(_, body) in contexts {
        if body.len() > MAX_CONTEXT_BYTES {
            return Err(too_large());
        }
        remaining = remaining.checked_sub(body.len()).ok_or_else(too_large)?;
    }
    Ok(())
}

fn parse_context(linked: bool, body: Option<&[u8]>) -> Result<Option<ContextAction>, SyncError> {
    match (linked, body) {
        (true, Some(body)) => parse_action(body).map(Some),
        (true, None) => Err(bad("Missing linked astronaut context")),
        (false, Some(_)) => Err(bad("Context supplied for an unlinked astronaut")),
        (false, None) => Ok(None),
    }
}

fn parse_action(body: &[u8]) -> Result<ContextAction, SyncError> {
    let context = parse_object::<GroundContext>(body, "Invalid linked astronaut context")?;
    match context.core_action.as_str() {
        "NOT_ASSESSED" => Ok(ContextAction::NotAssessed),
        "REVIEW_MEDICAL" => Ok(ContextAction::ReviewMedical),
        "IMMEDIATE_PROTOCOL" => Ok(ContextAction::ImmediateProtocol),
        _ => Err(bad("Unknown linked astronaut action")),
    }
}

fn parse_object<T: DeserializeOwned>(body: &[u8], message: &str) -> Result<T, SyncError> {
    if body.iter().find(|byte| !byte.is_ascii_whitespace()) != Some(&b'{') {
        return Err(bad(message));
    }
    serde_json::from_slice(body).map_err(|_| bad(message))
}

fn bad(message: &str) -> SyncError {
    SyncError::new("bad_response", message)
}

fn too_large() -> SyncError {
    SyncError::new("too_much_data", "Astronaut snapshot exceeds the byte limit")
}

#[cfg(test)]
mod tests;
