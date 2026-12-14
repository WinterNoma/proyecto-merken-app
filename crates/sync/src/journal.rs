//! Validación local del diario v0.3.1 (§§1, 3, 4, 7 y 9).
//!
//! Los resultados describen únicamente lo que declaran los bytes recibidos.
//! El cursor opaco se conserva tal cual: su contenido y la firma solo se
//! pueden comprobar en el servidor que lo emitió.

mod json;
mod payload;
mod pull;
mod push;

pub use pull::{JournalChange, PullPage, PullPosition, PullRequest, validate_pull};
pub use push::{Publication, PushOutcome, PushRejection, PushResult, validate_push};

use crate::SyncError;
use pulsys_core::time::Timestamp;
use serde::Deserialize;
use uuid::Uuid;

pub const MAX_JOURNAL_ITEMS: usize = 50;
pub const MAX_PULL_RESPONSE_BYTES: usize = 512 * 1024;
pub const MAX_ENTITY_BYTES: usize = 32 * 1024;
/// El contrato acota la petición de push. Se usa el mismo tope local para
/// impedir que una respuesta sin límite documentado agote la memoria.
pub const MAX_PUSH_RESPONSE_BYTES: usize = 1024 * 1024;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum JournalEntity {
    Record,
    Event,
    Evaluation,
    Suggestion,
    SuggestionReview,
    Analysis,
}

impl JournalEntity {
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Record => "record",
            Self::Event => "event",
            Self::Evaluation => "evaluation",
            Self::Suggestion => "suggestion",
            Self::SuggestionReview => "suggestion_review",
            Self::Analysis => "analysis",
        }
    }

    const fn id_field(self) -> &'static str {
        match self {
            Self::Record => "record_id",
            Self::Event => "event_id",
            Self::Evaluation => "evaluation_id",
            Self::Suggestion => "suggestion_id",
            Self::SuggestionReview => "review_id",
            Self::Analysis => "analysis_id",
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct EntityKey {
    pub entity: JournalEntity,
    pub id: Uuid,
}

fn response<'a, T: Deserialize<'a>>(body: &'a [u8], limit: usize) -> Result<T, SyncError> {
    if body.len() > limit {
        return Err(too_much("Journal response is too large"));
    }
    serde_json::from_slice(body).map_err(|_| bad("Malformed journal response"))
}

fn uuid(value: &str) -> Result<Uuid, SyncError> {
    let id = Uuid::parse_str(value).map_err(|_| bad("Invalid journal UUID"))?;
    if id.hyphenated().to_string() != value || id.is_nil() {
        return Err(bad("Invalid journal UUID"));
    }
    Ok(id)
}

fn timestamp(value: &str) -> Result<Timestamp, SyncError> {
    let timestamp =
        Timestamp::parse_rfc3339(value).map_err(|_| bad("Invalid journal timestamp"))?;
    if timestamp.to_rfc3339() != value {
        return Err(bad("Journal timestamp must use UTC with milliseconds"));
    }
    Ok(timestamp)
}

fn bad(message: &str) -> SyncError {
    SyncError::new("bad_response", message)
}

fn too_much(message: &str) -> SyncError {
    SyncError::new("too_much_data", message)
}

fn invalid_request(message: &str) -> SyncError {
    SyncError::new("invalid_value", message)
}
