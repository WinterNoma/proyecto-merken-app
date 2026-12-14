use super::{
    EntityKey, JournalEntity, MAX_JOURNAL_ITEMS, MAX_PUSH_RESPONSE_BYTES, bad, invalid_request,
    json::UniqueJson, response, timestamp, too_much, uuid,
};
use crate::SyncError;
use pulsys_core::time::Timestamp;
use serde::Deserialize;
use serde_json::Value;
use std::collections::{HashMap, HashSet};
use uuid::Variant;

#[derive(Debug)]
pub struct PushResult {
    pub key: EntityKey,
    pub outcome: PushOutcome,
}

#[derive(Debug)]
pub enum PushOutcome {
    Accepted(Publication),
    Duplicate(Publication),
    IdConflict,
    Rejected {
        code: PushRejection,
        retryable: bool,
    },
}

#[derive(Debug)]
pub struct Publication {
    pub seq: i64,
    pub received_at: Timestamp,
    pub warnings: Vec<Value>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PushRejection {
    InvalidSchema,
    InvalidValue,
    UnknownReference,
    ForbiddenField,
    PayloadTooLarge,
    InternalError,
}

impl PushRejection {
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::InvalidSchema => "invalid_schema",
            Self::InvalidValue => "invalid_value",
            Self::UnknownReference => "unknown_reference",
            Self::ForbiddenField => "forbidden_field",
            Self::PayloadTooLarge => "payload_too_large",
            Self::InternalError => "internal_error",
        }
    }

    const fn retryable(self) -> bool {
        matches!(self, Self::UnknownReference | Self::InternalError)
    }
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct WireBatch {
    results: Vec<WireResult>,
}

#[derive(Deserialize)]
#[serde(tag = "status", rename_all = "snake_case")]
enum WireResult {
    Accepted(WirePublication),
    Duplicate(WirePublication),
    IdConflict(WireConflict),
    Rejected(WireRejection),
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct WirePublication {
    entity: JournalEntity,
    id: String,
    seq: i64,
    received_at: String,
    warnings: Option<Vec<UniqueJson>>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct WireConflict {
    entity: JournalEntity,
    id: String,
    #[serde(rename = "code")]
    _code: Option<ConflictCode>,
    retryable: Option<bool>,
}

#[derive(Deserialize)]
#[serde(rename_all = "snake_case")]
enum ConflictCode {
    IdConflict,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct WireRejection {
    entity: JournalEntity,
    id: String,
    code: PushRejection,
    retryable: bool,
}

/// Devuelve un resultado por par exacto (entidad, id), en el orden de la solicitud.
/// La respuesta documentada carece de un campo de dueño. La correlación usa
/// las claves de esta solicitud y nunca un identificador tomado de la respuesta.
pub fn validate_push(body: &[u8], expected: &[EntityKey]) -> Result<Vec<PushResult>, SyncError> {
    if expected.is_empty() || expected.len() > MAX_JOURNAL_ITEMS {
        return Err(invalid_request("Invalid push batch size"));
    }
    if expected.iter().any(|key| {
        key.id.get_version_num() != 7
            || key.id.get_variant() != Variant::RFC4122
            || matches!(
                key.entity,
                JournalEntity::SuggestionReview | JournalEntity::Analysis
            )
    }) {
        return Err(invalid_request("Invalid push entity key"));
    }
    let expected_keys: HashSet<_> = expected.iter().copied().collect();
    if expected.len() != expected_keys.len() {
        return Err(invalid_request("Push request repeats an entity"));
    }

    let batch: WireBatch = response(body, MAX_PUSH_RESPONSE_BYTES)?;
    if batch.results.len() > MAX_JOURNAL_ITEMS {
        return Err(too_much("Push response exceeds the batch limit"));
    }
    if batch.results.len() != expected.len() {
        return Err(bad("Push response does not cover the batch"));
    }
    let mut results = HashMap::new();
    for result in batch.results {
        let result = result.validate()?;
        if !expected_keys.contains(&result.key) || results.insert(result.key, result).is_some() {
            return Err(bad("Push response has a repeated or unexpected entity"));
        }
    }
    let ordered = expected
        .iter()
        .map(|key| {
            results
                .remove(key)
                .ok_or_else(|| bad("Push response is missing an entity"))
        })
        .collect::<Result<Vec<_>, _>>()?;
    validate_publication_order(&ordered)?;
    Ok(ordered)
}

fn validate_publication_order(results: &[PushResult]) -> Result<(), SyncError> {
    let mut previous_accepted = 0;
    let mut sequences = HashSet::new();
    for result in results {
        let publication = match &result.outcome {
            PushOutcome::Accepted(publication) => {
                if publication.seq <= previous_accepted {
                    return Err(bad("Push accepted sequences disobey request order"));
                }
                previous_accepted = publication.seq;
                publication
            }
            PushOutcome::Duplicate(publication) => publication,
            PushOutcome::IdConflict | PushOutcome::Rejected { .. } => continue,
        };
        if !sequences.insert(publication.seq) {
            return Err(bad(
                "Push response assigned the same sequence to different entities",
            ));
        }
    }
    Ok(())
}

impl WireResult {
    fn validate(self) -> Result<PushResult, SyncError> {
        let (entity, id, outcome) = match self {
            Self::Accepted(row) => (
                row.entity,
                uuid(&row.id)?,
                PushOutcome::Accepted(row.parse()?),
            ),
            Self::Duplicate(row) => (
                row.entity,
                uuid(&row.id)?,
                PushOutcome::Duplicate(row.parse()?),
            ),
            Self::IdConflict(row) => {
                if row.retryable == Some(true) {
                    return Err(bad("Push ID conflict is marked retryable"));
                }
                (row.entity, uuid(&row.id)?, PushOutcome::IdConflict)
            }
            Self::Rejected(row) => {
                if row.retryable != row.code.retryable() {
                    return Err(bad("Push rejection code contradicts retryability"));
                }
                let outcome = PushOutcome::Rejected {
                    code: row.code,
                    retryable: row.retryable,
                };
                (row.entity, uuid(&row.id)?, outcome)
            }
        };
        Ok(PushResult {
            key: EntityKey { entity, id },
            outcome,
        })
    }
}

impl WirePublication {
    fn parse(self) -> Result<Publication, SyncError> {
        if self.seq <= 0 {
            return Err(bad("Invalid push publication sequence"));
        }
        Ok(Publication {
            seq: self.seq,
            received_at: timestamp(&self.received_at)?,
            warnings: self
                .warnings
                .unwrap_or_default()
                .into_iter()
                .map(|value| value.0)
                .collect(),
        })
    }
}
