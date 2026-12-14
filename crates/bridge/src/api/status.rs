use super::{
    BodyZone, EscalationLevel, EvaluationStatus, NotEvaluatedReason, SourceKind, TrendDirection,
    journal::{EventKind, Indicator, RecordValue},
};

#[derive(Clone, Debug, PartialEq)]
pub struct CrewIdentity {
    pub astronaut_id: Option<String>,
    pub display_name: Option<String>,
    pub mission_id: Option<String>,
    pub mission_name: Option<String>,
    pub mission_epoch_ms: Option<i64>,
    pub profile_version: Option<i64>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct LocalProfile {
    pub identity: Option<CrewIdentity>,
    pub is_demo: bool,
    pub core_version: String,
    pub rules_version: String,
}

#[derive(Clone, Debug, PartialEq)]
pub enum EvaluationCause {
    Indicator { indicator: Indicator },
    Symptom { body_zone: BodyZone },
    Event { kind: EventKind },
}

#[derive(Clone, Debug, PartialEq)]
pub struct HealthEvaluation {
    pub cause: EvaluationCause,
    pub status: EvaluationStatus,
    pub reason: Option<NotEvaluatedReason>,
    pub direction: Option<TrendDirection>,
    pub persistent: bool,
    pub escalation: EscalationLevel,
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
    pub status: EvaluationStatus,
    pub escalation: EscalationLevel,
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
