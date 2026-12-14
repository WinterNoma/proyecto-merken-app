use crate::{StoreError, records::set_state};
use rusqlite::{Connection, OptionalExtension, Transaction, params};
use serde::{Serialize, de::DeserializeOwned};
use sha2::{Digest, Sha256};

const MAX_STATE_BYTES: u32 = 256 * 1024;

pub(super) fn digest(value: &impl Serialize) -> Result<String, StoreError> {
    Ok(format!("{:x}", Sha256::digest(serde_json::to_vec(value)?)))
}

pub(super) fn save_state(
    tx: &Transaction<'_>,
    key: &str,
    data: &impl Serialize,
) -> Result<(), StoreError> {
    let raw = serde_json::to_string(&(digest(&(key, data))?, data))?;
    if raw.len() > MAX_STATE_BYTES as usize {
        return Err(StoreError::storage());
    }
    set_state(tx, key, &raw)
}

pub(super) fn load_state<T: DeserializeOwned + Serialize>(
    conn: &Connection,
    key: &str,
) -> Result<Option<T>, StoreError> {
    let raw: Option<Vec<u8>> = conn
        .query_row(
            "SELECT CASE WHEN length(CAST(value AS BLOB)) <= ?2 THEN CAST(value AS BLOB) ELSE X'' END
         FROM sync_state WHERE key = ?1",
            params![key, MAX_STATE_BYTES],
            |row| row.get(0),
        )
        .optional()?;
    let Some(raw) = raw else { return Ok(None) };
    let corrupt = || {
        crate::records::err(
            "integrity_error",
            key,
            "The cached simulation failed verification",
        )
    };
    let (checksum, data): (String, T) = serde_json::from_slice(&raw).map_err(|_| corrupt())?;
    if digest(&(key, &data))? != checksum {
        return Err(corrupt());
    }
    Ok(Some(data))
}
