use crate::{
    api::{
        ApiError,
        journal::{
            ActionContent, BloodPressureMmHg, EventInput, EventPoint, ExportReceipt, ManualOutcome,
            ManualReceipt, RecordInput, RecordPoint, RecordQuery, RecordValue, SleepWindow,
            SymptomReading,
        },
    },
    durable,
};
use pulsys_api as facade;

impl From<RecordInput> for facade::RecordInput {
    fn from(data: RecordInput) -> Self {
        Self {
            key: data.key,
            value: data.value.into(),
            measured_at_ms: data.measured_at_ms,
            note: data.note,
            replaces: data.replaces,
        }
    }
}

impl From<EventInput> for facade::events::EventInput {
    fn from(data: EventInput) -> Self {
        Self {
            key: data.key,
            kind: data.kind.into(),
            message: data.message,
            body_zone: data.body_zone.map(Into::into),
            occurred_at_ms: data.occurred_at_ms,
        }
    }
}

impl From<facade::events::EventPoint> for EventPoint {
    fn from(data: facade::events::EventPoint) -> Self {
        Self {
            event_id: data.event_id,
            kind: data.kind.into(),
            certainty: data.certainty.into(),
            priority: data.priority.into(),
            message: data.message,
            body_zone: data.body_zone.map(Into::into),
            occurred_at_ms: data.occurred_at_ms,
            logged_at_ms: data.logged_at_ms,
            is_demo: data.is_demo,
            state: data.state.into(),
        }
    }
}

impl From<RecordQuery> for facade::RecordQuery {
    fn from(data: RecordQuery) -> Self {
        Self {
            indicator: data.indicator.into(),
            body_zone: data.body_zone.map(Into::into),
            from_ms: data.from_ms,
            to_ms: data.to_ms,
            limit: data
                .limit
                .map(|n| usize::try_from(n.max(0)).unwrap_or(usize::MAX)),
            include_superseded: data.include_superseded,
        }
    }
}

impl From<facade::RecordPoint> for RecordPoint {
    fn from(data: facade::RecordPoint) -> Self {
        Self {
            record_id: data.record_id,
            root_id: data.root_id,
            replaces: data.replaces,
            value: data.value.into(),
            note: data.note,
            source: data.source.into(),
            measured_at_ms: data.measured_at_ms,
            logged_at_ms: data.logged_at_ms,
            is_demo: data.is_demo,
            effective: data.effective,
            superseded_by: data.superseded_by,
            future_timestamp: data.future_timestamp,
        }
    }
}

impl From<facade::ManualReceipt> for ManualReceipt {
    fn from(data: facade::ManualReceipt) -> Self {
        Self {
            key: data.key,
            entity_id: data.entity_id,
            root_id: data.root_id,
            source: data.source.map(Into::into),
            content: data.content.into(),
            at_ms: data.at_ms,
            logged_at_ms: data.logged_at_ms,
            is_demo: data.is_demo,
            outbox_state: data.outbox_state.into(),
        }
    }
}

impl From<facade::reports::ExportReceipt> for ExportReceipt {
    fn from(data: facade::reports::ExportReceipt) -> Self {
        Self {
            path: data.path,
            generated_at_ms: data.generated_at_ms,
            bytes: data.bytes,
            records: data.records,
            events: data.events,
            evaluations: data.evaluations,
            telemetry: data.telemetry,
        }
    }
}

impl From<facade::ActionContent> for ActionContent {
    fn from(data: facade::ActionContent) -> Self {
        match data {
            facade::ActionContent::Record {
                value,
                note,
                replaces,
            } => Self::Record {
                value: value.into(),
                note,
                replaces,
            },
            facade::ActionContent::Event {
                kind,
                message,
                body_zone,
            } => Self::Event {
                kind: kind.into(),
                message,
                body_zone: body_zone.map(Into::into),
            },
        }
    }
}

impl TryFrom<facade::ManualOutcome> for ManualOutcome {
    type Error = ApiError;

    fn try_from(outcome: facade::ManualOutcome) -> Result<Self, Self::Error> {
        Ok(match outcome {
            facade::ManualOutcome::NeedsConfirmation(action) => Self::NeedsConfirmation {
                prepared: durable::convert(&action)?,
            },
            facade::ManualOutcome::Saved(receipt) => Self::Saved {
                receipt: receipt.into(),
            },
        })
    }
}

impl From<RecordValue> for facade::RecordValue {
    fn from(value: RecordValue) -> Self {
        type Reading = RecordValue;
        match value {
            Reading::HeartRate { bpm } => Self::HeartRate { bpm },
            Reading::BodyTemperature { celsius } => Self::BodyTemperature { celsius },
            Reading::Glucose { mg_dl } => Self::Glucose { mg_dl },
            Reading::Mood { score } => Self::Mood { score },
            Reading::OxygenInBlood { percentage } => Self::OxygenInBlood { percentage },
            Reading::SpaceRadiation { usv_h } => Self::SpaceRadiation { usv_h },
            Reading::DistanceFromEarth { km } => Self::DistanceFromEarth { km },
            Reading::Nutrition { kcal } => Self::Nutrition { kcal },
            Reading::BloodPressure(BloodPressureMmHg {
                systolic_mm_hg,
                diastolic_mm_hg,
            }) => Self::BloodPressure {
                systolic_mm_hg,
                diastolic_mm_hg,
            },
            Reading::Sleep(SleepWindow {
                hours,
                quality,
                window_start_ms,
                window_end_ms,
            }) => Self::Sleep {
                hours,
                quality: quality.map(Into::into),
                window_start_ms,
                window_end_ms,
            },
            Reading::Symptom(SymptomReading {
                body_zone,
                score,
                description,
            }) => Self::Symptom {
                body_zone: body_zone.into(),
                score,
                description,
            },
        }
    }
}

impl From<facade::RecordValue> for RecordValue {
    fn from(value: facade::RecordValue) -> Self {
        type Reading = facade::RecordValue;
        match value {
            Reading::HeartRate { bpm } => Self::HeartRate { bpm },
            Reading::BodyTemperature { celsius } => Self::BodyTemperature { celsius },
            Reading::Glucose { mg_dl } => Self::Glucose { mg_dl },
            Reading::Mood { score } => Self::Mood { score },
            Reading::OxygenInBlood { percentage } => Self::OxygenInBlood { percentage },
            Reading::SpaceRadiation { usv_h } => Self::SpaceRadiation { usv_h },
            Reading::DistanceFromEarth { km } => Self::DistanceFromEarth { km },
            Reading::Nutrition { kcal } => Self::Nutrition { kcal },
            Reading::BloodPressure {
                systolic_mm_hg,
                diastolic_mm_hg,
            } => Self::BloodPressure(BloodPressureMmHg {
                systolic_mm_hg,
                diastolic_mm_hg,
            }),
            Reading::Sleep {
                hours,
                quality,
                window_start_ms,
                window_end_ms,
            } => Self::Sleep(SleepWindow {
                hours,
                quality: quality.map(Into::into),
                window_start_ms,
                window_end_ms,
            }),
            Reading::Symptom {
                body_zone,
                score,
                description,
            } => Self::Symptom(SymptomReading {
                body_zone: body_zone.into(),
                score,
                description,
            }),
        }
    }
}
