use crate::{
    ActionContent, ApiError, App, ManualOutcome, PreparedAction, RecordPoint, RecordQuery,
    RecordValue,
};

#[derive(Clone, Debug, PartialEq)]
pub struct RecordInput {
    pub key: String,
    pub value: RecordValue,
    pub measured_at_ms: Option<i64>,
    pub note: Option<String>,
    pub replaces: Option<String>,
}

pub fn prepare_record(app: &App, input: RecordInput) -> Result<PreparedAction, ApiError> {
    app.prepare(
        input.key,
        input.measured_at_ms,
        ActionContent::Record {
            value: input.value,
            note: input.note,
            replaces: input.replaces,
        },
    )
}

pub fn confirm_record(app: &mut App, action: PreparedAction) -> Result<ManualOutcome, ApiError> {
    if !matches!(action.content, ActionContent::Record { .. }) {
        return Err(ApiError::new(
            "invalid_value",
            Some("action"),
            "Only a prepared reading can be confirmed as a record",
        ));
    }
    app.confirm(action)
}

pub fn list_records(app: &App, query: RecordQuery) -> Result<Vec<RecordPoint>, ApiError> {
    Ok(app.store.record_history(query)?)
}
