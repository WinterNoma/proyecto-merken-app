use crate::{StoreError, pulse::checked_timestamp, records::err};
use pulsys_core::{
    catalog::{BodyZone, Indicator, SleepQuality},
    measurement::Measurement,
    record::RecordSource,
};
use serde::{Deserialize, Serialize};
use serde_json::json;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub enum RecordValue {
    HeartRate {
        bpm: f64,
    },
    BloodPressure {
        systolic_mm_hg: f64,
        diastolic_mm_hg: f64,
    },
    BodyTemperature {
        celsius: f64,
    },
    Glucose {
        mg_dl: f64,
    },
    Sleep {
        hours: f64,
        quality: Option<SleepQuality>,
        window_start_ms: i64,
        window_end_ms: i64,
    },
    Mood {
        score: u8,
    },
    OxygenInBlood {
        percentage: f64,
    },
    SpaceRadiation {
        usv_h: f64,
    },
    DistanceFromEarth {
        km: f64,
    },
    Nutrition {
        kcal: f64,
    },
    Symptom {
        body_zone: BodyZone,
        score: u8,
        description: Option<String>,
    },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RecordQuery {
    pub indicator: Indicator,
    pub body_zone: Option<BodyZone>,
    pub from_ms: Option<i64>,
    pub to_ms: Option<i64>,
    pub limit: Option<usize>,
    pub include_superseded: bool,
}

#[derive(Clone, Debug, PartialEq)]
pub struct RecordPoint {
    pub record_id: String,
    pub root_id: String,
    pub replaces: Option<String>,
    pub value: RecordValue,
    pub note: Option<String>,
    pub source: RecordSource,
    pub measured_at_ms: i64,
    pub logged_at_ms: i64,
    pub is_demo: bool,
    pub effective: bool,
    pub superseded_by: Option<String>,
    pub future_timestamp: bool,
}

impl RecordValue {
    pub fn measurement(&self) -> Result<Measurement, StoreError> {
        let (indicator, data) = match self {
            Self::HeartRate { bpm } => (Indicator::HeartRate, json!({"bpm": bpm})),
            Self::BodyTemperature { celsius } => {
                (Indicator::BodyTemperature, json!({"celsius": celsius}))
            }
            Self::Glucose { mg_dl } => (Indicator::Glucose, json!({"mg_dl": mg_dl})),
            Self::Mood { score } => (Indicator::Mood, json!({"score": score})),
            Self::OxygenInBlood { percentage } => {
                (Indicator::OxygenInBlood, json!({"percentage": percentage}))
            }
            Self::SpaceRadiation { usv_h } => (Indicator::SpaceRadiation, json!({"usv_h": usv_h})),
            Self::DistanceFromEarth { km } => (Indicator::DistanceFromEarth, json!({"km": km})),
            Self::Nutrition { kcal } => (Indicator::Nutrition, json!({"kcal": kcal})),
            Self::BloodPressure {
                systolic_mm_hg,
                diastolic_mm_hg,
            } => (
                Indicator::BloodPressure,
                json!({"systolic": systolic_mm_hg, "diastolic": diastolic_mm_hg}),
            ),
            Self::Sleep {
                hours,
                quality,
                window_start_ms,
                window_end_ms,
            } => (
                Indicator::Sleep,
                json!({
                    "hours": hours,
                    "quality": quality,
                    "window_start": checked_timestamp(*window_start_ms, "window_start")?,
                    "window_end": checked_timestamp(*window_end_ms, "window_end")?,
                }),
            ),
            Self::Symptom {
                body_zone,
                score,
                description,
            } => (
                Indicator::Symptom,
                json!({"body_zone": body_zone, "score": score, "description": description}),
            ),
        };
        Ok(Measurement::validate(indicator, &data, None)?)
    }
}

impl TryFrom<&Measurement> for RecordValue {
    type Error = StoreError;

    fn try_from(measurement: &Measurement) -> Result<Self, Self::Error> {
        Ok(match measurement {
            Measurement::HeartRate { bpm } => Self::HeartRate { bpm: bpm.value() },
            Measurement::BodyTemperature { celsius } => Self::BodyTemperature {
                celsius: celsius.value(),
            },
            Measurement::Glucose { mg_dl } => Self::Glucose {
                mg_dl: mg_dl.value(),
            },
            Measurement::Mood { score } => Self::Mood {
                score: score.value(),
            },
            Measurement::OxygenInBlood { percentage } => Self::OxygenInBlood {
                percentage: percentage.value(),
            },
            Measurement::SpaceRadiation { usv_h } => Self::SpaceRadiation {
                usv_h: usv_h.value(),
            },
            Measurement::DistanceFromEarth { km } => Self::DistanceFromEarth { km: km.value() },
            Measurement::Nutrition { kcal } => Self::Nutrition { kcal: kcal.value() },
            Measurement::BloodPressure {
                systolic,
                diastolic,
            } => Self::BloodPressure {
                systolic_mm_hg: systolic.value(),
                diastolic_mm_hg: diastolic.value(),
            },
            Measurement::Sleep {
                hours,
                quality,
                window,
            } => {
                let (start, end) = window
                    .ok_or_else(|| err("invalid_schema", "window_start", "Missing sleep window"))?;
                Self::Sleep {
                    hours: hours.value(),
                    quality: *quality,
                    window_start_ms: start.millis(),
                    window_end_ms: end.millis(),
                }
            }
            Measurement::Symptom {
                body_zone,
                score,
                description,
            } => Self::Symptom {
                body_zone: *body_zone,
                score: score.value(),
                description: description.clone(),
            },
        })
    }
}
