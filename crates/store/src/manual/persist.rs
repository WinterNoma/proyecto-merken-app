use super::{
    PreparedAction,
    validation::{ValidatedAction, ValidatedContent},
};
use crate::{
    StoreError, clear_demo_in,
    pulse::receipt::{form_record, record_root},
    records::insert_local_record,
};
use pulsys_core::{
    catalog::BodyZone,
    record::{Certainty, EventDto, Priority},
    time::Timestamp,
};
use rusqlite::{Transaction, params};

pub(super) fn write_action(
    tx: &Transaction<'_>,
    validated: ValidatedAction<'_>,
    entity_id: &str,
    action: &PreparedAction,
    now: Timestamp,
    app_version: &str,
) -> Result<Option<String>, StoreError> {
    match validated.content {
        ValidatedContent::Record {
            measurement,
            note,
            replaces,
        } => {
            let dto = form_record(
                &measurement,
                validated.at,
                now,
                entity_id.to_owned(),
                app_version,
                note.map(str::to_owned),
                replaces.map(str::to_owned),
            );
            let root_id = record_root(&dto, action.correction_root_id.as_deref())?;
            insert_local_record(
                tx,
                &dto,
                measurement.body_zone(),
                root_id,
                action.target.is_demo(),
            )?;
            Ok(Some(root_id.to_owned()))
        }
        ValidatedContent::Event {
            kind,
            message,
            body_zone,
        } => {
            let dto = EventDto {
                event_id: entity_id.to_owned(),
                kind,
                certainty: Certainty::Symptom,
                message: message.map(str::to_owned),
                body_zone,
                priority: kind.default_priority(),
                occurred_at: validated.at,
                logged_at: now,
                schema_version: 1,
                app_version: Some(app_version.to_owned()),
            };
            insert_event(tx, &dto)?;
            Ok(None)
        }
    }
}

fn insert_event(tx: &Transaction<'_>, dto: &EventDto) -> Result<(), StoreError> {
    clear_demo_in(tx)?;
    let priority = match dto.priority {
        Priority::Urgent => "urgent",
        Priority::Normal => "normal",
    };
    tx.execute(
        "INSERT INTO events(event_id, kind, certainty, message, body_zone, priority, occurred_at,
                            logged_at, is_demo)
         VALUES (?1, ?2, 'symptom', ?3, ?4, ?5, ?6, ?7, 0)",
        params![
            dto.event_id,
            dto.kind.as_str(),
            dto.message,
            dto.body_zone.map(BodyZone::as_str),
            priority,
            dto.occurred_at.millis(),
            dto.logged_at.millis(),
        ],
    )?;
    tx.execute(
        "INSERT INTO outbox(entity, entity_id, payload_json, state, created_at)
         VALUES ('event', ?1, ?2, 'pending', ?3)",
        params![
            dto.event_id,
            serde_json::to_string(dto)?,
            dto.logged_at.millis()
        ],
    )?;
    Ok(())
}
