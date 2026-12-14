use super::{
    EntityKey, JournalEntity, MAX_ENTITY_BYTES, MAX_JOURNAL_ITEMS, MAX_PULL_RESPONSE_BYTES, bad,
    invalid_request, json::UniqueJson, payload, response, too_much, uuid,
};
use crate::SyncError;
use serde::Deserialize;
use serde_json::{Value, value::RawValue};
use std::collections::HashSet;
use uuid::Uuid;

#[derive(Clone, Copy, Debug)]
pub enum PullPosition<'a> {
    Start,
    /// Punto recuperado o guardado al terminar el recorrido anterior.
    Resume {
        cursor: &'a str,
        last_seq: i64,
    },
    /// Continúa una página que afirmó que quedaban cambios.
    Continue {
        cursor: &'a str,
        last_seq: i64,
    },
}

#[derive(Clone, Copy, Debug)]
pub struct PullRequest<'a> {
    pub astronaut_id: Uuid,
    pub position: PullPosition<'a>,
    pub limit: usize,
}

#[derive(Debug)]
pub struct PullPage {
    changes: Vec<JournalChange>,
    next_cursor: String,
    has_more: bool,
    last_seq: i64,
}

impl PullPage {
    pub fn changes(&self) -> &[JournalChange] {
        &self.changes
    }

    pub fn next_cursor(&self) -> &str {
        &self.next_cursor
    }

    pub fn has_more(&self) -> bool {
        self.has_more
    }

    pub fn last_seq(&self) -> i64 {
        self.last_seq
    }
}

#[derive(Debug)]
pub struct JournalChange {
    pub key: EntityKey,
    pub seq: i64,
    pub payload: Value,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct WirePage<'a> {
    #[serde(borrow)]
    changes: Vec<WireChange<'a>>,
    next_cursor: String,
    has_more: bool,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct WireChange<'a> {
    seq: i64,
    entity: JournalEntity,
    id: String,
    #[serde(borrow)]
    payload: &'a RawValue,
}

/// Valida toda la página antes de devolver cambios. El orden clínico del
/// historial lo define la secuencia, no la fecha de recepción.
pub fn validate_pull(body: &[u8], request: PullRequest<'_>) -> Result<PullPage, SyncError> {
    if !(1..=MAX_JOURNAL_ITEMS).contains(&request.limit) || request.astronaut_id.is_nil() {
        return Err(invalid_request("Invalid pull request metadata"));
    }
    let (cursor, mut last_seq) = match request.position {
        PullPosition::Start => (None, 0),
        PullPosition::Resume { cursor, last_seq } if !cursor.is_empty() && last_seq >= 0 => {
            (Some(cursor), last_seq)
        }
        PullPosition::Continue { cursor, last_seq } if !cursor.is_empty() && last_seq > 0 => {
            (Some(cursor), last_seq)
        }
        _ => return Err(invalid_request("Invalid pull position")),
    };
    let page: WirePage<'_> = response(body, MAX_PULL_RESPONSE_BYTES)?;
    let has_changes = !page.changes.is_empty();
    if page.changes.len() > request.limit {
        return Err(too_much("Pull page exceeds the requested limit"));
    }
    if page.next_cursor.is_empty()
        || (has_changes && cursor == Some(page.next_cursor.as_str()))
        || (!has_changes
            && (page.has_more || matches!(request.position, PullPosition::Continue { .. })))
    {
        return Err(bad("Pull cursor does not progress with the page"));
    }
    let mut changes = Vec::with_capacity(page.changes.len());
    let mut keys = HashSet::new();
    for change in page.changes {
        if last_seq.checked_add(1) != Some(change.seq) {
            return Err(bad("Pull changes are not consecutive"));
        }
        let parsed = change.validate(request.astronaut_id)?;
        if !keys.insert(parsed.key) {
            return Err(bad("Pull page repeats an entity"));
        }
        last_seq = parsed.seq;
        changes.push(parsed);
    }
    if page.has_more && last_seq == i64::MAX {
        return Err(bad("Pull continuation cannot advance the sequence"));
    }
    Ok(PullPage {
        changes,
        next_cursor: page.next_cursor,
        has_more: page.has_more,
        last_seq,
    })
}

impl WireChange<'_> {
    fn validate(self, expected_owner: Uuid) -> Result<JournalChange, SyncError> {
        if self.payload.get().len() > MAX_ENTITY_BYTES {
            return Err(too_much("Pull entity is too large"));
        }
        let id = uuid(&self.id)?;
        let UniqueJson(payload) = serde_json::from_str(self.payload.get())
            .map_err(|_| bad("Invalid or ambiguous pull payload"))?;
        let owner = uuid(payload::field(&payload, "astronaut_id")?)?;
        if owner != expected_owner
            || payload::field(&payload, self.entity.id_field())? != self.id
            || payload.get("seq").and_then(Value::as_i64) != Some(self.seq)
            || payload.get("schema_version").and_then(Value::as_i64) != Some(1)
        {
            return Err(bad(
                "Pull payload identity, sequence or schema does not match",
            ));
        }
        let key = EntityKey {
            entity: self.entity,
            id,
        };
        payload::validate(&payload, key, owner)?;
        Ok(JournalChange {
            key,
            seq: self.seq,
            payload,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn sleep_dates_are_validated_without_losing_zero_hours() -> Result<(), SyncError> {
        let timestamp = "2026-11-14T08:00:00.000Z";
        let owner = "12345678-1234-4123-8123-000000000001";
        let id = "0193aaaa-0000-7000-8000-000000000001";
        let request = PullRequest {
            astronaut_id: uuid(owner)?,
            position: PullPosition::Start,
            limit: 1,
        };
        for (start, valid) in [
            ("2026-11-14T00:00:00.000Z", true),
            ("2026-11-14T00:00:00Z", false),
        ] {
            let body = json!({
                "next_cursor": "opaque", "has_more": false,
                "changes": [{"seq": 1, "entity": "record", "id": id, "payload": {
                    "astronaut_id": owner, "seq": 1, "record_id": id, "schema_version": 1,
                    "source": "form", "indicator": "sleep", "unit": "h",
                    "received_at": timestamp, "measured_at": timestamp, "logged_at": timestamp,
                    "created_by": {"type": "astronaut", "id": owner},
                    "value": {"hours": 0, "quality": null, "window_start": start, "window_end": timestamp}
                }}]
            });
            let result = validate_pull(body.to_string().as_bytes(), request);
            assert_eq!(result.is_ok(), valid);
            if let Ok(page) = result {
                let hours = page
                    .changes()
                    .first()
                    .and_then(|change| change.payload.pointer("/value/hours"));
                assert_eq!(hours, Some(&json!(0)));
            }
        }
        Ok(())
    }
}
