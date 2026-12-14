use crate::StoreError;
use pulsys_core::time::Timestamp;
use rusqlite::{Connection, OptionalExtension, Transaction, params};
use serde_json::Value;

pub(crate) fn check_publication(
    conn: &Connection,
    entity: &str,
    id: &str,
    seq: i64,
    received_at: Timestamp,
) -> Result<(), StoreError> {
    publication(entity, id, seq, received_at).check(conn)?;
    Ok(())
}

pub(super) fn record_push(
    tx: &Transaction<'_>,
    entity: &str,
    id: &str,
    seq: i64,
    received_at: Timestamp,
) -> Result<(), StoreError> {
    let publication = publication(entity, id, seq, received_at);
    let known = publication.check(tx)?;
    match known.materialized {
        Some((Some(_), Some(_))) => Ok(()),
        Some(_) => publication.update_materialized(tx),
        None if known.stored_elsewhere => Ok(()),
        None => publication.store_in_sync_state(tx),
    }
}

struct Publication<'a> {
    entity: &'a str,
    id: &'a str,
    seq: i64,
    received_at_ms: i64,
}

type MaterializedReceipt = (Option<i64>, Option<i64>);

struct CheckedReceipt {
    materialized: Option<MaterializedReceipt>,
    stored_elsewhere: bool,
}

fn publication<'a>(
    entity: &'a str,
    id: &'a str,
    seq: i64,
    received_at: Timestamp,
) -> Publication<'a> {
    Publication {
        entity,
        id,
        seq,
        received_at_ms: received_at.millis(),
    }
}

impl Publication<'_> {
    fn check(&self, conn: &Connection) -> Result<CheckedReceipt, StoreError> {
        let entity_key = self.entity_key()?;
        self.check_sequence_owner(conn, &entity_key)?;
        let materialized = self.materialized_receipt(conn)?;
        if let Some((seq, received_at_ms)) = materialized {
            self.check_receipt(seq, received_at_ms)?;
        }
        let archived = self.check_archive(conn)?;
        let pushed = self.check_push_state(conn, &entity_key)?;
        Ok(CheckedReceipt {
            materialized,
            stored_elsewhere: archived || pushed,
        })
    }

    fn check_sequence_owner(&self, conn: &Connection, entity_key: &str) -> Result<(), StoreError> {
        let pinned = read_state(conn, &self.seq_key())?;
        let used_by_another: bool = conn.query_row(
            "SELECT EXISTS (SELECT 1 FROM records WHERE seq = ?1
                                AND (?2 <> 'record' OR record_id <> ?3))
                 OR EXISTS (SELECT 1 FROM events WHERE seq = ?1
                                AND (?2 <> 'event' OR event_id <> ?3))
                 OR EXISTS (SELECT 1 FROM pulled_changes WHERE seq = ?1
                                AND (entity <> ?2 OR entity_id <> ?3))",
            params![self.seq, self.entity, self.id],
            |row| row.get(0),
        )?;
        if used_by_another || pinned.is_some_and(|known| known != entity_key) {
            return Err(conflict(
                "seq",
                "The sequence belongs to a different entity",
            ));
        }
        Ok(())
    }

    fn materialized_receipt(
        &self,
        conn: &Connection,
    ) -> Result<Option<MaterializedReceipt>, StoreError> {
        let query = match self.entity {
            "record" => "SELECT seq, received_at FROM records WHERE record_id = ?1",
            "event" => "SELECT seq, received_at FROM events WHERE event_id = ?1",
            _ => return Ok(None),
        };
        Ok(conn
            .query_row(query, [self.id], |row| Ok((row.get(0)?, row.get(1)?)))
            .optional()?)
    }

    fn check_archive(&self, conn: &Connection) -> Result<bool, StoreError> {
        let mut query = conn.prepare(
            "SELECT seq, payload_json FROM pulled_changes
             WHERE entity = ?1 AND entity_id = ?2 ORDER BY seq LIMIT 2",
        )?;
        let mut rows = query.query(params![self.entity, self.id])?;
        let mut complete = false;
        while let Some(row) = rows.next()? {
            let payload: Value = serde_json::from_str(&row.get::<_, String>(1)?)?;
            let received_at_ms = payload
                .get("received_at")
                .and_then(Value::as_str)
                .and_then(|raw| Timestamp::parse_rfc3339(raw).ok())
                .map(Timestamp::millis);
            self.check_receipt(Some(row.get(0)?), received_at_ms)?;
            complete = received_at_ms.is_some();
        }
        Ok(complete)
    }

    fn check_push_state(&self, conn: &Connection, entity_key: &str) -> Result<bool, StoreError> {
        let Some(raw) = read_state(conn, entity_key)? else {
            return Ok(false);
        };
        let (seq, received_at_ms) = serde_json::from_str::<(i64, i64)>(&raw)?;
        self.check_receipt(Some(seq), Some(received_at_ms))?;
        Ok(true)
    }

    fn check_receipt(
        &self,
        seq: Option<i64>,
        received_at_ms: Option<i64>,
    ) -> Result<(), StoreError> {
        if seq.is_some_and(|known| known != self.seq) {
            return Err(conflict(
                "seq",
                "The entity already has a different sequence",
            ));
        }
        if received_at_ms.is_some_and(|known| known != self.received_at_ms) {
            return Err(conflict(
                "received_at",
                "The entity already has a different receipt timestamp",
            ));
        }
        Ok(())
    }

    fn update_materialized(&self, conn: &Connection) -> Result<(), StoreError> {
        let query = match self.entity {
            "record" => "UPDATE records SET seq = ?1, received_at = ?2 WHERE record_id = ?3",
            "event" => "UPDATE events SET seq = ?1, received_at = ?2 WHERE event_id = ?3",
            _ => return Err(StoreError::storage()),
        };
        conn.execute(query, params![self.seq, self.received_at_ms, self.id])?;
        Ok(())
    }

    fn store_in_sync_state(&self, conn: &Connection) -> Result<(), StoreError> {
        let entity_key = self.entity_key()?;
        let receipt = serde_json::to_string(&(self.seq, self.received_at_ms))?;
        conn.execute(
            "INSERT INTO sync_state(key, value) VALUES (?1, ?2), (?3, ?4)",
            params![self.seq_key(), entity_key, entity_key, receipt],
        )?;
        Ok(())
    }

    fn entity_key(&self) -> Result<String, StoreError> {
        let identity = serde_json::to_string(&(self.entity, self.id))?;
        Ok(format!("journal.publication.v1.entity.{identity}"))
    }

    fn seq_key(&self) -> String {
        format!("journal.publication.v1.seq.{}", self.seq)
    }
}

fn read_state(conn: &Connection, key: &str) -> Result<Option<String>, StoreError> {
    Ok(conn
        .query_row(
            "SELECT value FROM sync_state WHERE key = ?1",
            [key],
            |row| row.get(0),
        )
        .optional()?)
}

fn conflict(field: &str, message: &str) -> StoreError {
    StoreError {
        code: "conflict".into(),
        field: Some(field.into()),
        message: message.into(),
    }
}
