use pulsys_core::observation::{ContextAction, CrewSample, Observation};
use serde::Deserialize;

use crate::SyncError;

use super::bad;

const MAX_NAME_CHARS: usize = 100;
const MAX_MOOD_CHARS: usize = 64;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub(super) struct GroundRow {
    pub(super) id: i64,
    astronaut_name: String,
    #[serde(default)]
    pub(super) garmin_linked: bool,
    heart_rate: Option<f64>,
    oxygen_in_blood: Option<f64>,
    blood_pressure: Option<String>,
    blood_sugar: Option<f64>,
    body_temperature: Option<f64>,
    sleep_hours: Option<f64>,
    mood: Option<String>,
    hrv: Option<f64>,
    body_battery: Option<f64>,
    distance_from_earth: Option<f64>,
    space_radiation: Option<f64>,
    nutrition: Option<f64>,
}

impl GroundRow {
    pub(super) fn into_sample(
        self,
        assessment: Option<ContextAction>,
    ) -> Result<CrewSample, SyncError> {
        if !valid_label(&self.astronaut_name, MAX_NAME_CHARS) {
            return Err(bad("Invalid astronaut name"));
        }

        let readings = self.readings()?;
        // The historical dose is cumulative and the intake window is unknown.
        let excluded =
            u32::from(self.space_radiation.is_some()) + u32::from(self.nutrition.is_some());
        Ok(CrewSample {
            id: self.id,
            name: self.astronaut_name,
            linked: self.garmin_linked,
            assessment,
            readings,
            excluded,
        })
    }

    fn readings(&self) -> Result<Vec<Observation>, SyncError> {
        let mood = self.mood.as_deref().map(parse_mood).transpose()?;
        let pressure = self
            .blood_pressure
            .as_deref()
            .map(parse_pressure)
            .transpose()?;
        Ok([
            self.heart_rate.map(|bpm| Observation::HeartRate { bpm }),
            self.oxygen_in_blood
                .map(|percentage| Observation::OxygenInBlood { percentage }),
            pressure,
            self.blood_sugar.map(|mg_dl| Observation::Glucose { mg_dl }),
            self.body_temperature
                .map(|celsius| Observation::BodyTemperature { celsius }),
            self.sleep_hours.map(|hours| Observation::Sleep { hours }),
            mood,
            self.hrv.map(|ms| Observation::Hrv { ms }),
            self.body_battery
                .map(|value| Observation::BodyBattery { value }),
            self.distance_from_earth
                .map(|km| Observation::DistanceFromEarth { km }),
        ]
        .into_iter()
        .flatten()
        .collect())
    }
}

fn valid_label(value: &str, max_chars: usize) -> bool {
    !value.trim().is_empty()
        && value.chars().count() <= max_chars
        && !value.chars().any(char::is_control)
}

fn parse_mood(value: &str) -> Result<Observation, SyncError> {
    if !valid_label(value, MAX_MOOD_CHARS) {
        return Err(bad("Invalid mood label"));
    }
    Ok(Observation::Mood {
        label: value.trim().to_owned(),
    })
}

fn parse_pressure(value: &str) -> Result<Observation, SyncError> {
    let (systolic, diastolic) = value.split_once('/').ok_or_else(invalid_pressure)?;
    Ok(Observation::BloodPressure {
        systolic: pressure_component(systolic)?,
        diastolic: pressure_component(diastolic)?,
    })
}

fn pressure_component(value: &str) -> Result<f64, SyncError> {
    if value.chars().any(char::is_control) {
        return Err(invalid_pressure());
    }
    let number = value
        .trim()
        .parse::<f64>()
        .map_err(|_| invalid_pressure())?;
    if !number.is_finite() {
        return Err(invalid_pressure());
    }
    Ok(number)
}

fn invalid_pressure() -> SyncError {
    bad("Blood pressure must contain two finite millimetres of mercury values separated by a slash")
}
