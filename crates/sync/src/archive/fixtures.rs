use pulsys_core::catalog::Indicator;
use pulsys_core::time::Timestamp;
use serde_json::{Value, json};

use crate::SyncError;

const SECOND_PAGE: u64 = 3;
const MILLISECONDS_PER_MINUTE: i64 = 60_000;

static ASTRONAUTS: [ArchivedAstronaut; 2] = [
    ArchivedAstronaut {
        id: "fa12e41a-1cd5-4424-9079-1f3a01ae72b6",
        display_name: "Demo Atlas",
        record_namespace: 1,
        heart_rate_bpm: [64, 71, 67],
        temperature_celsius: 36.4,
        sleep_hours: 7.5,
        sleep_quality: "good",
    },
    ArchivedAstronaut {
        id: "7c23ae0a-4bed-4b9b-9e35-cf15737e03d2",
        display_name: "Demo Nova",
        record_namespace: 2,
        heart_rate_bpm: [77, 82, 74],
        temperature_celsius: 36.8,
        sleep_hours: 6.25,
        sleep_quality: "fair",
    },
];

pub(super) struct ArchivedAstronaut {
    id: &'static str,
    display_name: &'static str,
    record_namespace: u16,
    heart_rate_bpm: [u16; 3],
    temperature_celsius: f64,
    sleep_hours: f64,
    sleep_quality: &'static str,
}

pub(super) fn astronaut(id: &str) -> Option<&'static ArchivedAstronaut> {
    ASTRONAUTS.iter().find(|astronaut| astronaut.id == id)
}

pub(super) fn astronauts_response() -> Result<Vec<u8>, SyncError> {
    let astronauts: Vec<_> = ASTRONAUTS
        .iter()
        .map(|astronaut| json!({"astronaut_id": astronaut.id, "display_name": astronaut.display_name}))
        .collect();
    encode_response(json!({"simulation": true, "astronauts": astronauts}))
}

impl ArchivedAstronaut {
    pub(super) fn records_response(
        &self,
        cursor: u64,
        anchor: Timestamp,
    ) -> Result<Vec<u8>, SyncError> {
        let [earliest_bpm, previous_bpm, latest_bpm] = self.heart_rate_bpm;
        let (records, next_cursor) = match cursor {
            0 => (
                vec![
                    self.sleep_record(anchor)?,
                    self.pulse_record(2, earliest_bpm, time_before(anchor, 155)?),
                    self.pulse_record(3, previous_bpm, time_before(anchor, 90)?),
                ],
                Some(SECOND_PAGE),
            ),
            SECOND_PAGE => (
                vec![
                    self.record(
                        4,
                        time_before(anchor, 50)?,
                        Indicator::BodyTemperature,
                        json!({"celsius": self.temperature_celsius}),
                    ),
                    self.pulse_record(5, latest_bpm, time_before(anchor, 20)?),
                ],
                None,
            ),
            _ => return Err(super::bad_response("Missing archived simulation page")),
        };
        encode_response(
            json!({"records": records, "has_more": next_cursor.is_some(), "next_cursor": next_cursor}),
        )
    }

    fn sleep_record(&self, anchor: Timestamp) -> Result<Value, SyncError> {
        let window_start = time_before(anchor, 660)?;
        let window_end = time_before(anchor, 180)?;
        Ok(self.record(
            1,
            window_end,
            Indicator::Sleep,
            json!({
                "hours": self.sleep_hours, "quality": self.sleep_quality,
                "window_start": window_start, "window_end": window_end
            }),
        ))
    }

    fn pulse_record(&self, ordinal: u16, bpm: u16, measured_at: Timestamp) -> Value {
        self.record(
            ordinal,
            measured_at,
            Indicator::HeartRate,
            json!({"bpm": bpm}),
        )
    }

    fn record(
        &self,
        ordinal: u16,
        measured_at: Timestamp,
        indicator: Indicator,
        value: Value,
    ) -> Value {
        let [a, b, c, d, e, f, g, h] = measured_at.millis().to_be_bytes();
        let [crew_hi, crew_lo] = self.record_namespace.to_be_bytes();
        let [row_hi, row_lo] = ordinal.to_be_bytes();
        // UUIDv8 preserves the simulated clock, crew and sample identity across retries.
        let id = uuid::Uuid::from_bytes([
            a, b, c, d, e, f, 0x80, 1, 0x80, 1, g, h, crew_hi, crew_lo, row_hi, row_lo,
        ]);
        json!({
            "astronaut_id": self.id,
            "record_id": id.to_string(),
            "indicator": indicator,
            "value": value,
            "unit": indicator.unit(),
            "measured_at": measured_at,
            "logged_at": measured_at,
            "source": "garmin",
            "schema_version": 1,
            "note": "Fictional health data for the Pulsys demo."
        })
    }
}

fn time_before(anchor: Timestamp, minutes: i64) -> Result<Timestamp, SyncError> {
    let at = anchor.saturating_add_ms(-minutes * MILLISECONDS_PER_MINUTE);
    if Timestamp::parse_rfc3339(&at.to_rfc3339()) == Ok(at) {
        Ok(at)
    } else {
        Err(SyncError::new(
            "invalid_value",
            "The simulation anchor is out of range",
        ))
    }
}

fn encode_response(body: Value) -> Result<Vec<u8>, SyncError> {
    serde_json::to_vec(&body)
        .map_err(|_| super::bad_response("Cannot encode archived simulation JSON"))
}
