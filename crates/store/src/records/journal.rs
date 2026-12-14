use super::{
    PulledChange, bad_payload, ensure_demo_allowed, err, has_real_data_in, pull_event, pull_record,
    set_state,
};
use crate::{
    Store, StoreError, clear_demo_in,
    outbox::check_publication,
    profile::{ASTRONAUT_ID_FIELD, ProfileIdentity, profile_identity},
};
use pulsys_core::{
    measurement::Measurement,
    record::{EventDto, RecordDto},
    time::Timestamp,
};
use rusqlite::{Connection, OptionalExtension, Transaction, TransactionBehavior, params};
use serde::Deserialize;
use serde_json::Value;

const JOURNAL_OWNER: &str = "journal_astronaut_id";
const PULL_CURSOR: &str = "pull_cursor";

#[derive(Clone, Copy, Debug)]
pub struct PullCheckpoint<'a> {
    pub astronaut_id: &'a str,
    pub cursor: Option<&'a str>,
    pub last_seq: i64,
}

impl Store {
    /// Confirms a validated page only if its owner and starting position still match SQLite.
    pub fn apply_journal_page(
        &mut self,
        checkpoint: PullCheckpoint<'_>,
        changes: &[PulledChange],
        next_cursor: &str,
        now: Timestamp,
    ) -> Result<usize, StoreError> {
        let tx = self
            .conn
            .transaction_with_behavior(TransactionBehavior::Immediate)?;
        let bind_owner = verify_checkpoint(&tx, checkpoint)?;
        verify_page(checkpoint, changes, next_cursor)?;
        let applied = apply_page_in(&tx, changes, next_cursor, now, true)?;
        if bind_owner {
            set_state(&tx, JOURNAL_OWNER, checkpoint.astronaut_id)?;
        }
        tx.commit()?;
        Ok(applied)
    }

    #[cfg(test)]
    pub(crate) fn apply_pull_page(
        &mut self,
        changes: &[PulledChange],
        next_cursor: &str,
        now: Timestamp,
    ) -> Result<usize, StoreError> {
        let tx = self
            .conn
            .transaction_with_behavior(TransactionBehavior::Immediate)?;
        let applied = apply_page_in(&tx, changes, next_cursor, now, false)?;
        tx.commit()?;
        Ok(applied)
    }
}

pub(crate) fn ensure_profile_journal_owner(
    conn: &Connection,
    astronaut_id: &str,
    is_demo: bool,
) -> Result<(), StoreError> {
    if is_demo {
        return ensure_demo_allowed(conn, ASTRONAUT_ID_FIELD);
    }
    let bound = state_value(conn, JOURNAL_OWNER)?;
    if let Some(owner) = &bound {
        check_owner(owner, astronaut_id, ASTRONAUT_ID_FIELD)?;
    }
    if super::has_journal_entries(conn)? {
        match profile_identity(conn)? {
            Some(ProfileIdentity::Local(current)) => {
                check_owner(&current, astronaut_id, ASTRONAUT_ID_FIELD)?
            }
            None if bound.is_some() => {}
            _ => {
                return Err(err(
                    "conflict",
                    ASTRONAUT_ID_FIELD,
                    "Existing journal entries have no verified local owner",
                ));
            }
        }
    }
    Ok(())
}

fn state_value(conn: &Connection, key: &str) -> Result<Option<String>, StoreError> {
    Ok(conn
        .query_row(
            "SELECT value FROM sync_state WHERE key = ?1",
            [key],
            |row| row.get(0),
        )
        .optional()?)
}

fn check_owner(expected: &str, actual: &str, field: &str) -> Result<(), StoreError> {
    if actual != expected {
        return Err(err(
            "conflict",
            field,
            "The journal belongs to a different astronaut",
        ));
    }
    Ok(())
}

fn verify_checkpoint(
    tx: &Transaction<'_>,
    checkpoint: PullCheckpoint<'_>,
) -> Result<bool, StoreError> {
    if checkpoint.astronaut_id.trim().is_empty() {
        return Err(err(
            "invalid_schema",
            "astronaut_id",
            "The journal owner is missing",
        ));
    }
    let owner = state_value(tx, JOURNAL_OWNER)?;
    if let Some(owner) = owner.as_deref() {
        check_owner(owner, checkpoint.astronaut_id, "astronaut_id")?;
    }
    let local = profile_identity(tx)?;
    if let Some(ProfileIdentity::Local(id)) = &local {
        check_owner(id, checkpoint.astronaut_id, "astronaut_id")?;
    }
    let cursor = state_value(tx, PULL_CURSOR)?;
    let archived_last_seq: Option<i64> =
        tx.query_row("SELECT MAX(seq) FROM pulled_changes", [], |row| row.get(0))?;
    if owner.is_none()
        && (cursor.is_some()
            || archived_last_seq.is_some()
            || (!matches!(local, Some(ProfileIdentity::Local(_))) && has_real_data_in(tx)?))
    {
        return Err(err(
            "conflict",
            "astronaut_id",
            "The existing local journal has no verified owner",
        ));
    }
    if cursor.as_deref() != checkpoint.cursor
        || archived_last_seq.unwrap_or(0) != checkpoint.last_seq
    {
        return Err(err(
            "conflict",
            "cursor",
            "The local journal checkpoint has changed",
        ));
    }
    Ok(owner.is_none())
}

fn verify_page(
    checkpoint: PullCheckpoint<'_>,
    changes: &[PulledChange],
    next_cursor: &str,
) -> Result<(), StoreError> {
    if next_cursor.is_empty() || (!changes.is_empty() && Some(next_cursor) == checkpoint.cursor) {
        return Err(err(
            "invalid_schema",
            "next_cursor",
            "The next journal cursor is invalid",
        ));
    }
    let mut last_seq = checkpoint.last_seq;
    for change in changes {
        if last_seq.checked_add(1) != Some(change.seq) {
            return Err(err(
                "invalid_schema",
                "seq",
                "The journal page is not contiguous",
            ));
        }
        let owner = change
            .payload
            .get("astronaut_id")
            .and_then(Value::as_str)
            .ok_or_else(|| bad_payload(change))?;
        check_owner(checkpoint.astronaut_id, owner, "astronaut_id")?;
        let id_field = match change.entity.as_str() {
            "record" => "record_id",
            "event" => "event_id",
            "evaluation" => "evaluation_id",
            "suggestion" => "suggestion_id",
            "suggestion_review" => "review_id",
            "analysis" => "analysis_id",
            _ => return Err(bad_payload(change)),
        };
        if change.id.is_empty()
            || change.payload.get(id_field).and_then(Value::as_str) != Some(change.id.as_str())
        {
            return Err(bad_payload(change));
        }
        last_seq = change.seq;
    }
    Ok(())
}

fn apply_page_in(
    tx: &Transaction<'_>,
    changes: &[PulledChange],
    next_cursor: &str,
    now: Timestamp,
    require_publication: bool,
) -> Result<usize, StoreError> {
    if !changes.is_empty() {
        // A simulated row may use a real row's ID. This deletion rolls back if the page fails.
        clear_demo_in(tx)?;
    }
    let mut applied = 0;
    for change in changes {
        applied += apply_change_in(tx, change, now, require_publication)?;
    }
    set_state(tx, PULL_CURSOR, next_cursor)?;
    set_state(tx, "last_pull_at", &now.to_rfc3339())?;
    Ok(applied)
}

fn apply_change_in(
    tx: &Transaction<'_>,
    change: &PulledChange,
    now: Timestamp,
    require_publication: bool,
) -> Result<usize, StoreError> {
    if change.payload.get("seq").and_then(Value::as_i64) != Some(change.seq) {
        return Err(err(
            "invalid_schema",
            "seq",
            "Change seq does not match its payload",
        ));
    }
    let received_at = change
        .payload
        .get("received_at")
        .and_then(Value::as_str)
        .and_then(|value| Timestamp::parse_rfc3339(value).ok());
    let published = require_publication || matches!(change.entity.as_str(), "record" | "event");
    if published
        && (received_at.is_none()
            || change.payload.get("schema_version").and_then(Value::as_i64) != Some(1))
    {
        return Err(bad_payload(change));
    }
    if archive_contains_change(tx, change)? {
        return Ok(0);
    }
    if let Some(received_at) = received_at {
        check_publication(tx, &change.entity, &change.id, change.seq, received_at)?;
    }
    check_outbox_origin(tx, change)?;
    let applied = match (change.entity.as_str(), received_at) {
        ("record", Some(at)) => pull_record(tx, change, at)?,
        ("event", Some(at)) => pull_event(tx, change, at)?,
        _ => 0,
    };
    tx.execute(
        "INSERT INTO pulled_changes(seq, entity, entity_id, payload_json, applied_at)
         VALUES (?1, ?2, ?3, ?4, ?5)",
        params![
            change.seq,
            change.entity,
            change.id,
            serde_json::to_string(&change.payload)?,
            now.millis()
        ],
    )?;
    tx.execute(
        "UPDATE outbox SET state = 'synced', last_error = NULL WHERE entity = ?1 AND entity_id = ?2",
        params![change.entity, change.id],
    )?;
    Ok(applied)
}

fn archive_contains_change(
    tx: &Transaction<'_>,
    change: &PulledChange,
) -> Result<bool, StoreError> {
    let previous: Option<(String, String, String)> = tx
        .query_row(
            "SELECT entity, entity_id, payload_json FROM pulled_changes WHERE seq = ?1",
            [change.seq],
            |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)),
        )
        .optional()?;
    if let Some((entity, id, payload)) = previous {
        let same = entity == change.entity
            && id == change.id
            && serde_json::from_str::<Value>(&payload)? == change.payload;
        if !same {
            return Err(err(
                "conflict",
                "seq",
                "The same seq arrived twice with different content",
            ));
        }
        return Ok(true);
    }
    let duplicate: bool = tx.query_row(
        "SELECT EXISTS(
            SELECT 1 FROM pulled_changes WHERE entity = ?1 AND entity_id = ?2
         )",
        params![change.entity, change.id],
        |row| row.get(0),
    )?;
    if duplicate {
        return Err(err(
            "conflict",
            "id",
            "The same entity was published more than once",
        ));
    }
    Ok(false)
}

fn check_outbox_origin(tx: &Transaction<'_>, change: &PulledChange) -> Result<(), StoreError> {
    let queued: Option<String> = tx
        .query_row(
            "SELECT payload_json FROM outbox WHERE entity = ?1 AND entity_id = ?2",
            params![change.entity, change.id],
            |row| row.get(0),
        )
        .optional()?;
    let Some(queued) = queued else {
        return Ok(());
    };
    let sent: Value = serde_json::from_str(&queued)?;
    let received = &change.payload;
    let same = match change.entity.as_str() {
        "record" if sent.get("indicator").and_then(Value::as_str) == Some("headache") => {
            generic_origin_matches(&sent, received)
        }
        "record" => {
            canonical_record(&sent)?
                == canonical_record(received).map_err(|_| bad_payload(change))?
        }
        "event" => {
            EventDto::deserialize(&sent)?
                == EventDto::deserialize(received).map_err(|_| bad_payload(change))?
        }
        _ => generic_origin_matches(&sent, received),
    };
    if !same {
        return Err(err(
            "conflict",
            "payload",
            "The pulled entity differs from the queued payload",
        ));
    }
    Ok(())
}

fn canonical_record(value: &Value) -> Result<RecordDto, StoreError> {
    let mut record = RecordDto::deserialize(value)?;
    record.value =
        Measurement::validate(record.indicator, &record.value, Some(&record.unit))?.to_value();
    Ok(record)
}

fn generic_origin_matches(sent: &Value, received: &Value) -> bool {
    const SERVER_FIELDS: &[&str] = &[
        "astronaut_id",
        "seq",
        "received_at",
        "created_by",
        "reviewed_at",
        "created_at",
        "indicator_pk",
    ];
    let (Some(sent), Some(received)) = (sent.as_object(), received.as_object()) else {
        return false;
    };
    let matches = |left: &serde_json::Map<String, Value>,
                   right: &serde_json::Map<String, Value>| {
        left.iter().all(|(key, value)| {
            SERVER_FIELDS.contains(&key.as_str()) || right.get(key).unwrap_or(&Value::Null) == value
        })
    };
    matches(sent, received) && matches(received, sent)
}
