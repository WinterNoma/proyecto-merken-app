mod projection;

use crate::{
    ApiError, App, BodyZone, Direction, Escalation, NotEvaluatedReason, RecordValue, SourceKind,
    Status, Timestamp, crew::LocalProfile,
};
use pulsys_core::{catalog::Indicator, record::EventKind};
use pulsys_store::api::StatusResponse;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum EvaluationCause {
    Indicator { indicator: Indicator },
    Symptom { body_zone: BodyZone },
    Event { kind: EventKind },
}

#[derive(Clone, Debug, PartialEq)]
pub struct HealthEvaluation {
    pub cause: EvaluationCause,
    pub status: Status,
    pub reason: Option<NotEvaluatedReason>,
    pub direction: Option<Direction>,
    pub persistent: bool,
    pub escalation: Escalation,
    pub evaluated_at_ms: i64,
    pub latest_measured_at_ms: Option<i64>,
    pub event_occurred_at_ms: Option<i64>,
    pub rule_id: String,
    pub rule_version: String,
    pub source_kind: SourceKind,
    pub source_ref: Option<String>,
    pub core_version: String,
    pub summary: String,
    pub input_record_ids: Vec<String>,
    pub input_event_ids: Vec<String>,
    pub latest_value: Option<RecordValue>,
    pub history_count: usize,
    pub history_needed: usize,
    pub baseline: Option<f64>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct ContextReading {
    pub indicator: Indicator,
    pub latest_value: Option<RecordValue>,
    pub latest_measured_at_ms: Option<i64>,
    pub input_record_ids: Vec<String>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct HealthOverview {
    pub evaluated_at_ms: i64,
    pub met: Option<String>,
    pub status: Status,
    pub escalation: Escalation,
    pub worst: Vec<EvaluationCause>,
    pub pending: i64,
    pub failed: i64,
    pub last_push_at_ms: Option<i64>,
    pub last_pull_at_ms: Option<i64>,
    pub profile: LocalProfile,
    pub is_demo: bool,
    pub can_load_demo: bool,
    pub indicators: Vec<HealthEvaluation>,
    pub context: Vec<ContextReading>,
    pub symptoms: Vec<HealthEvaluation>,
    pub alerts: Vec<HealthEvaluation>,
}

pub fn overview(app: &mut App) -> Result<HealthOverview, ApiError> {
    evaluate(app).map(|(_, overview)| overview)
}

pub(super) fn evaluate(app: &mut App) -> Result<(StatusResponse, HealthOverview), ApiError> {
    let now = app.now()?;
    let status = app.store.status(now, &app.app_version)?;
    let overview = HealthOverview::from_status(&status)?;
    Ok((status, overview))
}

impl HealthOverview {
    fn from_status(status: &StatusResponse) -> Result<Self, ApiError> {
        let (indicators, context) = projection::indicators(status)?;
        let symptoms = projection::symptoms(status)?;
        let alerts = projection::alerts(status)?;
        let worst = projection::worst(status, indicators.iter().chain(&symptoms).chain(&alerts));
        Ok(Self {
            evaluated_at_ms: status.evaluated_at.millis(),
            met: status.met.clone(),
            status: status.overall.status,
            escalation: status.overall.escalation,
            worst,
            pending: status.sync.pending,
            failed: status.sync.failed,
            last_push_at_ms: status.sync.last_push_at.map(Timestamp::millis),
            last_pull_at_ms: status.sync.last_pull_at.map(Timestamp::millis),
            profile: LocalProfile::from_response(&status.profile),
            is_demo: status.is_demo,
            can_load_demo: status.can_load_demo,
            indicators,
            context,
            symptoms,
            alerts,
        })
    }
}
