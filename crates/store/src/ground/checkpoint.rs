use super::{GroundSnapshot, SNAPSHOT, expired, fixture_key, load_state, refresh_base, save_state};
use crate::{StoreError, records::err, telemetry};
use pulsys_core::time::Timestamp;
use rusqlite::{Connection, Transaction};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

const FRAME: &str = "ground.frame.v1";

#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(super) struct FrameCheckpoint {
    snapshot_id: String,
    received_at: Timestamp,
    second: bool,
    frame_started: Timestamp,
    heads: BTreeMap<String, String>,
}

impl FrameCheckpoint {
    fn next(&self, now: Timestamp) -> bool {
        let threshold = self
            .frame_started
            .saturating_add_ms(telemetry::MIN_CHANGE_INTERVAL_MS);
        if now >= threshold {
            !self.second
        } else {
            self.second
        }
    }

    fn present(&self, conn: &Connection, only: Option<&str>) -> Result<bool, StoreError> {
        for (key, expected) in &self.heads {
            if only.is_some_and(|selected| selected != key) {
                continue;
            }
            if telemetry::head_digest(conn, key)? != *expected {
                return Ok(false);
            }
        }
        Ok(true)
    }
}

pub(super) fn next_frame(conn: &Connection, now: Timestamp) -> Result<bool, StoreError> {
    Ok(load_state::<FrameCheckpoint>(conn, FRAME)?.is_some_and(|frame| frame.next(now)))
}

pub(crate) fn heads_present(conn: &Connection, only: Option<&str>) -> Result<bool, StoreError> {
    if let Some(frame) = load_state::<FrameCheckpoint>(conn, FRAME)? {
        return frame.present(conn, only);
    }
    Ok(!conn.query_row(
        "SELECT EXISTS(SELECT 1 FROM sync_state WHERE key=?1)",
        [SNAPSHOT],
        |r| r.get::<_, bool>(0),
    )?)
}

// A refresh may repair the display cache. It must never hide the loss of an entire series.
pub(super) fn advance(
    conn: &Connection,
    previous_id: Option<&str>,
    now: Timestamp,
    new_id: &str,
) -> Result<FrameCheckpoint, StoreError> {
    let cached = refresh_base(conn)?;
    let previous = load_state::<FrameCheckpoint>(conn, FRAME)?;
    if let Some(frame) = &previous {
        if !frame.present(conn, None)? {
            return Err(err(
                "integrity_error",
                "telemetry",
                "The simulation history is incomplete",
            ));
        }
        if now < frame.received_at
            || cached
                .as_ref()
                .is_some_and(|cache| cache.snapshot_id != frame.snapshot_id)
            || previous_id.is_some_and(|id| id != frame.snapshot_id)
            || (cached.is_some() && previous_id.is_none())
        {
            return Err(expired());
        }
    } else if previous_id.is_some() || cached.is_some() {
        return Err(expired());
    }
    let second = previous.as_ref().is_some_and(|frame| frame.next(now));
    let frame_started = previous
        .as_ref()
        .filter(|s| s.second == second)
        .map_or(now, |s| s.frame_started);
    Ok(FrameCheckpoint {
        snapshot_id: new_id.to_owned(),
        received_at: now,
        second,
        frame_started,
        heads: BTreeMap::new(),
    })
}

pub(super) fn seal(
    tx: &Transaction<'_>,
    mut frame: FrameCheckpoint,
    snapshot: &GroundSnapshot,
) -> Result<(), StoreError> {
    for member in &snapshot.members {
        let key = fixture_key(member.id);
        let hash = telemetry::head_digest(tx, &key)?;
        frame.heads.insert(key, hash);
    }
    save_state(tx, FRAME, &frame)
}
