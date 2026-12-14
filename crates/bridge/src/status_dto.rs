use crate::api::status::{
    ContextReading, CrewIdentity, EvaluationCause, HealthEvaluation, HealthOverview, LocalProfile,
};
use pulsys_api as facade;

impl From<facade::crew::CrewIdentity> for CrewIdentity {
    fn from(data: facade::crew::CrewIdentity) -> Self {
        Self {
            astronaut_id: data.astronaut_id,
            display_name: data.display_name,
            mission_id: data.mission_id,
            mission_name: data.mission_name,
            mission_epoch_ms: data.mission_epoch_ms,
            profile_version: data.profile_version,
        }
    }
}

impl From<facade::crew::LocalProfile> for LocalProfile {
    fn from(data: facade::crew::LocalProfile) -> Self {
        Self {
            identity: data.identity.map(Into::into),
            is_demo: data.is_demo,
            core_version: data.core_version,
            rules_version: data.rules_version,
        }
    }
}

impl From<facade::status::EvaluationCause> for EvaluationCause {
    fn from(value: facade::status::EvaluationCause) -> Self {
        use facade::status::EvaluationCause as Cause;
        match value {
            Cause::Indicator { indicator } => Self::Indicator {
                indicator: indicator.into(),
            },
            Cause::Symptom { body_zone } => Self::Symptom {
                body_zone: body_zone.into(),
            },
            Cause::Event { kind } => Self::Event { kind: kind.into() },
        }
    }
}

impl From<facade::status::ContextReading> for ContextReading {
    fn from(data: facade::status::ContextReading) -> Self {
        Self {
            indicator: data.indicator.into(),
            latest_value: data.latest_value.map(Into::into),
            latest_measured_at_ms: data.latest_measured_at_ms,
            input_record_ids: data.input_record_ids,
        }
    }
}

impl From<facade::status::HealthEvaluation> for HealthEvaluation {
    fn from(data: facade::status::HealthEvaluation) -> Self {
        Self {
            cause: data.cause.into(),
            status: data.status.into(),
            reason: data.reason.map(Into::into),
            direction: data.direction.map(Into::into),
            persistent: data.persistent,
            escalation: data.escalation.into(),
            evaluated_at_ms: data.evaluated_at_ms,
            latest_measured_at_ms: data.latest_measured_at_ms,
            event_occurred_at_ms: data.event_occurred_at_ms,
            rule_id: data.rule_id,
            rule_version: data.rule_version,
            source_kind: data.source_kind.into(),
            source_ref: data.source_ref,
            core_version: data.core_version,
            summary: data.summary,
            input_record_ids: data.input_record_ids,
            input_event_ids: data.input_event_ids,
            latest_value: data.latest_value.map(Into::into),
            history_count: data.history_count,
            history_needed: data.history_needed,
            baseline: data.baseline,
        }
    }
}

impl From<facade::status::HealthOverview> for HealthOverview {
    fn from(data: facade::status::HealthOverview) -> Self {
        Self {
            evaluated_at_ms: data.evaluated_at_ms,
            met: data.met,
            status: data.status.into(),
            escalation: data.escalation.into(),
            worst: data.worst.into_iter().map(Into::into).collect(),
            pending: data.pending,
            failed: data.failed,
            last_push_at_ms: data.last_push_at_ms,
            last_pull_at_ms: data.last_pull_at_ms,
            profile: data.profile.into(),
            is_demo: data.is_demo,
            can_load_demo: data.can_load_demo,
            indicators: data.indicators.into_iter().map(Into::into).collect(),
            context: data.context.into_iter().map(Into::into).collect(),
            symptoms: data.symptoms.into_iter().map(Into::into).collect(),
            alerts: data.alerts.into_iter().map(Into::into).collect(),
        }
    }
}
