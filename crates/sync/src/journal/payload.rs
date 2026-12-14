use super::{EntityKey, JournalEntity, bad, timestamp, too_much, uuid};
use crate::SyncError;
use pulsys_core::{
    catalog::Indicator,
    measurement::Measurement,
    record::{EventDto, is_retired_headache},
};
use serde_json::Value;
use uuid::{Uuid, Variant};

pub(super) fn validate(payload: &Value, key: EntityKey, owner: Uuid) -> Result<(), SyncError> {
    validate_author(payload, key, owner)?;
    timestamp(field(payload, "received_at")?)?;
    match key.entity {
        JournalEntity::Record => validate_record(payload, key.id),
        JournalEntity::Event => validate_event(payload),
        JournalEntity::Evaluation => validate_evaluation(payload),
        JournalEntity::Suggestion => validate_suggestion(payload),
        JournalEntity::SuggestionReview => validate_review(payload, key.id),
        JournalEntity::Analysis => validate_analysis(payload),
    }
}

pub(super) fn field<'a>(payload: &'a Value, name: &str) -> Result<&'a str, SyncError> {
    let value = payload
        .get(name)
        .ok_or_else(|| bad("Missing journal text field"))?;
    nonblank_text(value)
}

fn validate_author(payload: &Value, key: EntityKey, owner: Uuid) -> Result<(), SyncError> {
    let author = payload
        .get("created_by")
        .ok_or_else(|| bad("Missing journal author"))?;
    let author_id = uuid(field(author, "id")?)?;
    let role = field(author, "type")?;
    let allowed = match key.entity {
        JournalEntity::Record => matches!(
            (role, field(payload, "source")?),
            ("astronaut", "form" | "text" | "voice")
                | ("ground_reviewer", "earth")
                | ("ground_service", "garmin")
        ),
        JournalEntity::Event | JournalEntity::Evaluation | JournalEntity::Suggestion => {
            role == "astronaut"
        }
        JournalEntity::SuggestionReview => role == "ground_reviewer",
        JournalEntity::Analysis => matches!(
            (role, field(payload, "author_type")?),
            ("ground_reviewer", "doctor") | ("ground_service", "model")
        ),
    };
    if !allowed || (role == "astronaut" && author_id != owner) {
        return Err(bad("Invalid journal author"));
    }
    if optional_text(payload, "app_version")?.is_some() && role != "astronaut" {
        return Err(bad("Only mobile journal entries have an app version"));
    }
    let version = if role == "astronaut" { 7 } else { 5 };
    if key.id.get_version_num() != version || key.id.get_variant() != Variant::RFC4122 {
        return Err(bad("Journal UUID version does not match its origin"));
    }
    Ok(())
}

fn validate_record(payload: &Value, id: Uuid) -> Result<(), SyncError> {
    let indicator = field(payload, "indicator")?;
    let unit = field(payload, "unit")?;
    let value = payload
        .get("value")
        .ok_or_else(|| bad("Missing journal measurement"))?;
    timestamp(field(payload, "measured_at")?)?;
    timestamp(field(payload, "logged_at")?)?;
    limited_optional(payload, "note", 2000)?;
    limited_optional(value, "description", 2000)?;
    validate_replaces(payload, id)?;
    validate_interpretation(payload)?;
    if let Some(external_id) = optional_text(payload, "external_id")?
        && (field(payload, "source")? != "garmin"
            || external_id
                .strip_prefix("garmin:")
                .is_none_or(|suffix| suffix.trim().is_empty()))
    {
        return Err(bad("Invalid journal external ID"));
    }
    validate_measurement(indicator, unit, value)
}

fn validate_measurement(indicator: &str, unit: &str, value: &Value) -> Result<(), SyncError> {
    if is_retired_headache(indicator, unit, value) {
        return Ok(());
    }
    let indicator = Indicator::parse(indicator).map_err(|_| bad("Invalid journal indicator"))?;
    if indicator == Indicator::Sleep {
        timestamp(field(value, "window_start")?)?;
        timestamp(field(value, "window_end")?)?;
    }
    Measurement::validate(indicator, value, Some(unit))
        .map_err(|_| bad("Invalid journal measurement"))?;
    Ok(())
}

fn validate_interpretation(payload: &Value) -> Result<(), SyncError> {
    let Some(interpretation) = payload
        .get("interpreted_by")
        .filter(|value| !value.is_null())
    else {
        return Ok(());
    };
    let (required, other) = match field(interpretation, "kind")? {
        "rules" => ("version", "model_version"),
        "granite" => ("model_version", "version"),
        _ => return Err(bad("Invalid journal interpretation")),
    };
    field(interpretation, required)?;
    if optional_text(interpretation, other)?.is_some() {
        return Err(bad("Contradictory journal interpretation metadata"));
    }
    Ok(())
}

fn validate_event(payload: &Value) -> Result<(), SyncError> {
    serde_json::from_value::<EventDto>(payload.clone())
        .map_err(|_| bad("Invalid journal event"))?;
    timestamp(field(payload, "occurred_at")?)?;
    timestamp(field(payload, "logged_at")?)?;
    limited_optional(payload, "message", 2000)
}

fn validate_evaluation(payload: &Value) -> Result<(), SyncError> {
    const REASONS: &[&str] = &["no_data", "too_few_data", "stale"];
    let status = enum_field(
        payload,
        "status",
        &["not_evaluated", "stable", "change", "alarm"],
    )?;
    match optional_text(payload, "reason")? {
        Some(reason) if status == "not_evaluated" && REASONS.contains(&reason) => {}
        None => {}
        _ => return Err(bad("Evaluation reason contradicts its status")),
    }
    if optional_text(payload, "direction")?.is_some_and(|value| !["up", "down"].contains(&value))
        || payload.get("persistent").and_then(Value::as_bool).is_none()
    {
        return Err(bad("Invalid journal evaluation"));
    }
    enum_field(
        payload,
        "escalation",
        &["continue", "self_care", "flag_for_ground", "urgent"],
    )?;
    enum_field(
        payload,
        "source_kind",
        &["published", "approved_protocol", "demo_heuristic"],
    )?;
    for name in ["indicator", "rule_id", "rule_version", "core_version"] {
        field(payload, name)?;
    }
    optional_text(payload, "source_ref")?;
    uuid_list(payload, "input_record_ids")?;
    uuid_list(payload, "input_event_ids")?;
    timestamp(field(payload, "evaluated_at")?)?;
    Ok(())
}

fn validate_suggestion(payload: &Value) -> Result<(), SyncError> {
    limited_optional(payload, "trigger_text", 2000)?;
    check_size(field(payload, "text")?, 4000)?;
    uuid_list(payload, "record_ids")?;
    uuid_list(payload, "event_ids")?;
    optional_uuid(payload, "evaluation_id")?;
    for card in list(payload, "cards")? {
        field(card, "card_id")?;
        field(card, "version")?;
    }
    let model = payload
        .get("model")
        .ok_or_else(|| bad("Missing journal model"))?;
    enum_field(model, "name", &["space-health-v5"])?;
    field(model, "version")?;
    let hash = field(model, "lora_sha256")?;
    if hash.len() != 64 || !hash.bytes().all(|byte| byte.is_ascii_hexdigit()) {
        return Err(bad("Invalid journal model hash"));
    }
    timestamp(field(payload, "generated_at")?)?;
    Ok(())
}

fn validate_review(payload: &Value, id: Uuid) -> Result<(), SyncError> {
    uuid(field(payload, "suggestion_id")?)?;
    let status = enum_field(payload, "status", &["approved", "corrected", "rejected"])?;
    let corrected_text = optional_text(payload, "corrected_text")?;
    if status == "corrected" && corrected_text.is_none() {
        return Err(bad("Corrected journal review is missing its text"));
    }
    limited_optional(payload, "note", 2000)?;
    validate_replaces(payload, id)?;
    timestamp(field(payload, "reviewed_at")?)?;
    Ok(())
}

fn validate_analysis(payload: &Value) -> Result<(), SyncError> {
    enum_field(payload, "attention_level", &["routine", "soon", "urgent"])?;
    optional_text(payload, "model_version")?;
    check_size(field(payload, "summary")?, 4000)?;
    limited_optional(payload, "message", 2000)?;
    let about = payload
        .get("about")
        .ok_or_else(|| bad("Missing analysis references"))?;
    for name in [
        "record_ids",
        "event_ids",
        "evaluation_ids",
        "suggestion_ids",
    ] {
        uuid_list(about, name)?;
    }
    let recommendations = list(payload, "recommendations")?;
    if recommendations.len() > 10 {
        return Err(too_much("Too many analysis recommendations"));
    }
    for recommendation in recommendations {
        check_size(nonblank_text(recommendation)?, 500)?;
    }
    timestamp(field(payload, "created_at")?)?;
    Ok(())
}

fn validate_replaces(payload: &Value, own_id: Uuid) -> Result<(), SyncError> {
    if optional_uuid(payload, "replaces")? == Some(own_id) {
        return Err(bad("Journal entity cannot replace itself"));
    }
    Ok(())
}

fn optional_uuid(payload: &Value, name: &str) -> Result<Option<Uuid>, SyncError> {
    optional_text(payload, name)?.map(uuid).transpose()
}

fn uuid_list(payload: &Value, name: &str) -> Result<(), SyncError> {
    for id in list(payload, name)? {
        uuid(nonblank_text(id)?)?;
    }
    Ok(())
}

fn list<'a>(payload: &'a Value, name: &str) -> Result<&'a [Value], SyncError> {
    payload
        .get(name)
        .and_then(Value::as_array)
        .map(Vec::as_slice)
        .ok_or_else(|| bad("Missing or invalid journal list"))
}

fn enum_field<'a>(payload: &'a Value, name: &str, valid: &[&str]) -> Result<&'a str, SyncError> {
    let value = field(payload, name)?;
    if !valid.contains(&value) {
        return Err(bad("Invalid journal field value"));
    }
    Ok(value)
}

fn nonblank_text(value: &Value) -> Result<&str, SyncError> {
    value
        .as_str()
        .filter(|text| !text.trim().is_empty())
        .ok_or_else(|| bad("Invalid journal text"))
}

fn optional_text<'a>(payload: &'a Value, name: &str) -> Result<Option<&'a str>, SyncError> {
    match payload.get(name) {
        None | Some(Value::Null) => Ok(None),
        Some(value) => nonblank_text(value).map(Some),
    }
}

fn limited_optional(payload: &Value, name: &str, limit: usize) -> Result<(), SyncError> {
    if let Some(text) = optional_text(payload, name)? {
        check_size(text, limit)?;
    }
    Ok(())
}

fn check_size(text: &str, limit: usize) -> Result<(), SyncError> {
    if pulsys_core::validate_text("journal", text, limit).is_err() {
        return Err(too_much("Journal text is too long"));
    }
    Ok(())
}
