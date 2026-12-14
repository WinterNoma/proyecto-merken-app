use super::{DemoTarget, PulseTarget};
use crate::{
    StoreError,
    profile::{ASTRONAUT_ID_FIELD, ProfileIdentity, profile_identity},
    record_graph::correction_root,
    records::err,
};
use pulsys_core::{catalog::BodyZone, effective::SeriesKey};
use rusqlite::{Connection, OptionalExtension};
use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub(crate) struct ActionContext {
    pub(crate) target: PulseTarget,
    pub(crate) correction_root_id: Option<String>,
    pub(crate) demo_to_replace: Option<DemoTarget>,
}

struct Replacement {
    root_id: String,
    is_demo: bool,
}

pub(crate) fn action_context(
    conn: &Connection,
    correction: Option<(&str, SeriesKey)>,
) -> Result<ActionContext, StoreError> {
    let (store_id, generation, has_demo): (String, String, bool) = conn.query_row(
        "SELECT
             (SELECT value FROM sync_state WHERE key = 'pulse_store_id'),
             (SELECT value FROM sync_state WHERE key = 'demo_generation'),
             EXISTS(SELECT 1 FROM records WHERE is_demo = 1)
                 OR EXISTS(SELECT 1 FROM events WHERE is_demo = 1)
                 OR EXISTS(SELECT 1 FROM evaluations WHERE is_demo = 1)",
        [],
        |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)),
    )?;
    let (local_id, demo_id) = match profile_identity(conn)? {
        Some(ProfileIdentity::Local(id)) => (Some(id), None),
        Some(ProfileIdentity::Demo(id)) => (None, Some(id)),
        None => (None, None),
    };
    let demo = (has_demo || demo_id.is_some()).then_some(DemoTarget {
        astronaut_id: demo_id,
        generation,
    });
    let replacement = correction
        .map(|(id, series)| record_replacement(conn, id, series))
        .transpose()?;
    let (target, demo_to_replace) = if replacement.as_ref().is_some_and(|record| record.is_demo) {
        (PulseTarget::Demo(demo.ok_or_else(expired)?), None)
    } else {
        (
            PulseTarget::Local {
                store_id,
                astronaut_id: local_id,
            },
            demo,
        )
    };
    Ok(ActionContext {
        target,
        correction_root_id: replacement.map(|record| record.root_id),
        demo_to_replace,
    })
}

pub(crate) fn revalidate_context(
    conn: &Connection,
    correction: Option<(&str, SeriesKey)>,
    target: &PulseTarget,
    correction_root_id: Option<&str>,
) -> Result<ActionContext, StoreError> {
    let context = action_context(conn, correction).map_err(|error| {
        if error.field.as_deref() == Some(ASTRONAUT_ID_FIELD)
            || (error.code == "not_found" && target.is_demo())
        {
            return expired();
        }
        error
    })?;
    if &context.target != target || context.correction_root_id.as_deref() != correction_root_id {
        return Err(expired());
    }
    Ok(context)
}

fn record_replacement(
    conn: &Connection,
    id: &str,
    series: SeriesKey,
) -> Result<Replacement, StoreError> {
    let old: Option<(String, Option<String>, bool)> = conn
        .query_row(
            "SELECT indicator, body_zone, is_demo FROM records WHERE record_id = ?1
               AND pulsys_valid_history_record(indicator, value_json, unit, source)",
            [id],
            |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)),
        )
        .optional()?;
    let (indicator, body_zone, is_demo) = old.ok_or_else(|| {
        err(
            "not_found",
            "replaces",
            "The record to correct does not exist",
        )
    })?;
    if indicator != series.indicator.as_str() {
        return Err(invalid_series());
    }
    let root_id = correction_root(conn, id)?.ok_or_else(unresolved_root)?;
    if body_zone.as_deref() != series.body_zone.map(BodyZone::as_str) {
        return Err(invalid_series());
    }
    Ok(Replacement { root_id, is_demo })
}

fn invalid_series() -> StoreError {
    err(
        "invalid_value",
        "replaces",
        "A correction must stay in the same indicator and body zone",
    )
}

pub(super) fn unresolved_root() -> StoreError {
    err(
        "unresolved_root",
        "replaces",
        "The correction chain does not have a resolvable root",
    )
}

pub(super) fn expired() -> StoreError {
    err(
        "action_expired",
        "key",
        "The prepared action no longer applies to its destination",
    )
}
