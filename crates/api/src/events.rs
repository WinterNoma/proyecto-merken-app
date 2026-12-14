use crate::{
    ActionContent, ApiError, App, BodyZone, Certainty, EventKind, ManualOutcome, PreparedAction,
    Priority,
};
use pulsys_store::{api::EventItem, pulse::checked_timestamp};

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct EventInput {
    pub key: String,
    pub kind: EventKind,
    pub message: Option<String>,
    pub body_zone: Option<BodyZone>,
    pub occurred_at_ms: Option<i64>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EventState {
    LocalOnly,
    Pending,
    Failed,
    Unknown,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct EventPoint {
    pub event_id: String,
    pub kind: EventKind,
    pub certainty: Certainty,
    pub priority: Priority,
    pub message: Option<String>,
    pub body_zone: Option<BodyZone>,
    pub occurred_at_ms: i64,
    pub logged_at_ms: i64,
    pub is_demo: bool,
    pub state: EventState,
}

pub fn prepare_event(app: &App, input: EventInput) -> Result<PreparedAction, ApiError> {
    app.prepare(
        input.key,
        input.occurred_at_ms,
        ActionContent::Event {
            kind: input.kind,
            message: input.message,
            body_zone: input.body_zone,
        },
    )
}

pub fn raise(app: &mut App, action: PreparedAction) -> Result<ManualOutcome, ApiError> {
    if !matches!(action.content, ActionContent::Event { .. }) {
        return Err(ApiError::new(
            "invalid_value",
            Some("action"),
            "Only a prepared event can be raised",
        ));
    }
    app.confirm(action)
}

pub fn list(app: &App, limit: Option<usize>) -> Result<Vec<EventPoint>, ApiError> {
    app.store
        .list_events(limit.unwrap_or(100).clamp(1, 500))?
        .into_iter()
        .map(EventPoint::try_from)
        .collect()
}

impl TryFrom<EventItem> for EventPoint {
    type Error = ApiError;

    fn try_from(item: EventItem) -> Result<Self, Self::Error> {
        let occurred_at_ms = item.occurred_at.millis();
        let logged_at_ms = item.logged_at.millis();
        checked_timestamp(occurred_at_ms, "occurred_at_ms")?;
        checked_timestamp(logged_at_ms, "logged_at_ms")?;
        // A missing outbox row is not an acknowledgement from the ground station.
        let state = match (item.is_demo, item.sync.as_str()) {
            (true, _) => EventState::LocalOnly,
            (_, "pending") => EventState::Pending,
            (_, "failed") => EventState::Failed,
            _ => EventState::Unknown,
        };
        Ok(Self {
            event_id: item.event_id,
            kind: item.kind,
            certainty: item.certainty,
            priority: item.priority,
            message: item.message,
            body_zone: item.body_zone,
            occurred_at_ms,
            logged_at_ms,
            is_demo: item.is_demo,
            state,
        })
    }
}
