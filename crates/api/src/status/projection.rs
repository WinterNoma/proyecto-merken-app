use super::{ContextReading, EvaluationCause, HealthEvaluation};
use crate::{ApiError, RecordValue, Timestamp};
use pulsys_core::{catalog::Indicator, evaluate::Evaluation, measurement::Measurement};
use pulsys_store::{StoreError, api::StatusResponse};
use std::collections::{HashMap, HashSet};

pub(super) fn indicators(
    status: &StatusResponse,
) -> Result<(Vec<HealthEvaluation>, Vec<ContextReading>), ApiError> {
    let evaluations: HashMap<_, _> = status
        .indicators
        .iter()
        .map(|evaluation| (evaluation.indicator.as_str(), evaluation))
        .collect();
    let mut indicators = Vec::new();
    let mut context = Vec::new();
    for indicator in Indicator::ALL {
        if indicator == Indicator::Symptom {
            continue;
        }
        let evaluation = evaluations.get(indicator.as_str()).copied();
        if indicator.is_evaluated() {
            let evaluation = evaluation.ok_or_else(|| {
                ApiError::new("invalid_schema", Some("indicator"), "Evaluation is missing")
            })?;
            let cause = EvaluationCause::Indicator { indicator };
            indicators.push(HealthEvaluation::new(
                cause,
                evaluation,
                latest_value(indicator, evaluation)?,
                None,
            ));
        } else {
            context.push(context_reading(indicator, evaluation)?);
        }
    }
    Ok((indicators, context))
}

pub(super) fn symptoms(status: &StatusResponse) -> Result<Vec<HealthEvaluation>, ApiError> {
    status
        .symptoms
        .iter()
        .map(|evaluation| {
            let body_zone = evaluation.body_zone.ok_or_else(|| {
                ApiError::new(
                    "invalid_schema",
                    Some("body_zone"),
                    "Symptom zone is missing",
                )
            })?;
            let cause = EvaluationCause::Symptom { body_zone };
            Ok(HealthEvaluation::new(
                cause,
                evaluation,
                latest_value(Indicator::Symptom, evaluation)?,
                None,
            ))
        })
        .collect()
}

pub(super) fn alerts(status: &StatusResponse) -> Result<Vec<HealthEvaluation>, ApiError> {
    let events: HashMap<_, _> = status
        .evaluated_events
        .iter()
        .map(|event| (event.event_id.as_str(), event))
        .collect();
    status
        .alerts
        .iter()
        .map(|evaluation| {
            let event = evaluation
                .input_event_ids
                .first()
                .and_then(|id| events.get(id.as_str()))
                .filter(|event| event.kind.as_str() == evaluation.indicator)
                .ok_or_else(|| {
                    ApiError::new(
                        "invalid_schema",
                        Some("event_id"),
                        "Alert evidence is missing",
                    )
                })?;
            let cause = EvaluationCause::Event { kind: event.kind };
            Ok(HealthEvaluation::new(
                cause,
                evaluation,
                None,
                Some(event.occurred_at.millis()),
            ))
        })
        .collect()
}

pub(super) fn worst<'a>(
    status: &StatusResponse,
    evaluations: impl Iterator<Item = &'a HealthEvaluation> + Clone,
) -> Vec<EvaluationCause> {
    let mut seen = HashSet::new();
    status
        .overall
        .worst
        .iter()
        .flat_map(|key| {
            evaluations.clone().filter(move |evaluation| {
                evaluation.status == status.overall.status && evaluation.cause.key() == key
            })
        })
        .map(|evaluation| evaluation.cause)
        .filter(|cause| seen.insert(*cause))
        .collect()
}

fn context_reading(
    indicator: Indicator,
    evaluation: Option<&Evaluation>,
) -> Result<ContextReading, ApiError> {
    let latest_value = evaluation
        .map(|evaluation| latest_value(indicator, evaluation))
        .transpose()?
        .flatten();
    Ok(ContextReading {
        indicator,
        latest_value,
        latest_measured_at_ms: evaluation
            .and_then(|evaluation| evaluation.latest_measured_at)
            .map(Timestamp::millis),
        input_record_ids: evaluation
            .map(|evaluation| evaluation.input_record_ids.clone())
            .unwrap_or_default(),
    })
}

fn latest_value(
    indicator: Indicator,
    evaluation: &Evaluation,
) -> Result<Option<RecordValue>, ApiError> {
    evaluation
        .latest_value
        .as_ref()
        .map(|value| {
            let measurement =
                Measurement::validate(indicator, value, None).map_err(StoreError::from)?;
            RecordValue::try_from(&measurement).map_err(ApiError::from)
        })
        .transpose()
}

impl EvaluationCause {
    fn key(self) -> &'static str {
        match self {
            Self::Indicator { indicator } => indicator.as_str(),
            Self::Symptom { .. } => Indicator::Symptom.as_str(),
            Self::Event { kind } => kind.as_str(),
        }
    }
}

impl HealthEvaluation {
    fn new(
        cause: EvaluationCause,
        evaluation: &Evaluation,
        latest_value: Option<RecordValue>,
        event_occurred_at_ms: Option<i64>,
    ) -> Self {
        // The core returns the systolic baseline even when diastolic pressure drove the change.
        let baseline = match cause {
            EvaluationCause::Indicator {
                indicator: Indicator::BloodPressure,
            } => None,
            _ => evaluation.baseline,
        };
        Self {
            cause,
            status: evaluation.status,
            reason: evaluation.reason,
            direction: evaluation.direction,
            persistent: evaluation.persistent,
            escalation: evaluation.escalation,
            evaluated_at_ms: evaluation.evaluated_at.millis(),
            latest_measured_at_ms: evaluation.latest_measured_at.map(Timestamp::millis),
            event_occurred_at_ms,
            rule_id: evaluation.rule_id.clone(),
            rule_version: evaluation.rule_version.clone(),
            source_kind: evaluation.source_kind,
            source_ref: evaluation.source_ref.clone(),
            core_version: evaluation.core_version.clone(),
            summary: evaluation.summary.clone(),
            input_record_ids: evaluation.input_record_ids.clone(),
            input_event_ids: evaluation.input_event_ids.clone(),
            latest_value,
            history_count: evaluation.history_count,
            history_needed: evaluation.history_needed,
            baseline,
        }
    }
}
