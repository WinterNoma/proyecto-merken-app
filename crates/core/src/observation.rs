use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CrewSample {
    pub id: i64,
    pub name: String,
    pub linked: bool,
    pub assessment: Option<ContextAction>,
    pub readings: Vec<Observation>,
    pub excluded: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum ContextAction {
    NotAssessed,
    ReviewMedical,
    ImmediateProtocol,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields, rename_all = "snake_case")]
pub enum Observation {
    HeartRate { bpm: f64 },
    OxygenInBlood { percentage: f64 },
    BloodPressure { systolic: f64, diastolic: f64 },
    Glucose { mg_dl: f64 },
    BodyTemperature { celsius: f64 },
    Sleep { hours: f64 },
    Mood { label: String },
    Hrv { ms: f64 },
    BodyBattery { value: f64 },
    DistanceFromEarth { km: f64 },
}

impl Observation {
    pub fn telemetry(&self) -> (&'static str, &'static str, Value) {
        match self {
            Self::HeartRate { bpm } => ("heart_rate", "bpm", json!({"bpm": bpm})),
            Self::OxygenInBlood { percentage } => {
                ("oxygen_in_blood", "%", json!({"percentage": percentage}))
            }
            Self::BloodPressure {
                systolic,
                diastolic,
            } => (
                "blood_pressure",
                "mmHg",
                json!({"systolic": systolic, "diastolic": diastolic}),
            ),
            Self::Glucose { mg_dl } => ("glucose", "mg/dL", json!({"mg_dl": mg_dl})),
            Self::BodyTemperature { celsius } => {
                ("body_temperature", "°C", json!({"celsius": celsius}))
            }
            Self::Sleep { hours } => ("sleep", "h", json!({"hours": hours})),
            Self::Mood { label } => ("mood", "", json!({"label": label})),
            Self::Hrv { ms } => ("hrv", "ms", json!({"ms": ms})),
            Self::BodyBattery { value } => ("body_battery", "", json!({"value": value})),
            Self::DistanceFromEarth { km } => ("distance_from_earth", "km", json!({"km": km})),
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TelemetryMetric {
    HeartRate,
    OxygenInBlood,
    BloodPressure,
    Glucose,
    BodyTemperature,
    Sleep,
    Mood,
    Hrv,
    BodyBattery,
    DistanceFromEarth,
}

impl TelemetryMetric {
    pub const fn key(self) -> &'static str {
        match self {
            Self::HeartRate => "heart_rate",
            Self::OxygenInBlood => "oxygen_in_blood",
            Self::BloodPressure => "blood_pressure",
            Self::Glucose => "glucose",
            Self::BodyTemperature => "body_temperature",
            Self::Sleep => "sleep",
            Self::Mood => "mood",
            Self::Hrv => "hrv",
            Self::BodyBattery => "body_battery",
            Self::DistanceFromEarth => "distance_from_earth",
        }
    }
}

impl Observation {
    pub fn from_telemetry(indicator: &str, unit: &str, value: &Value) -> Option<Self> {
        let reading: Self = serde_json::from_value(json!({(indicator):value})).ok()?;
        let (expected_indicator, expected_unit, _) = reading.telemetry();
        (expected_indicator == indicator && expected_unit == unit).then_some(reading)
    }
}
