use crate::{
    Store, StoreError,
    history::{HistoryFilter, HistoryMeasurement, HistoryVersion},
    pulse::PulsePoint,
};
use pulsys_core::{catalog::Indicator, measurement::Measurement, time::Timestamp};
use rusqlite::Row;

impl Store {
    pub fn effective_pulse_history(
        &self,
        from: Option<Timestamp>,
        to: Option<Timestamp>,
        limit: Option<usize>,
    ) -> Result<Vec<PulsePoint>, StoreError> {
        self.history_points(
            HistoryFilter {
                indicator: Indicator::HeartRate,
                body_zone: None,
                from,
                to,
                limit,
                include_superseded: false,
            },
            pulse_point,
        )
    }
}

fn pulse_point(row: &Row<'_>, version: HistoryVersion) -> Result<PulsePoint, StoreError> {
    let reading = HistoryMeasurement::read(Indicator::HeartRate, row)?;
    let Measurement::HeartRate { bpm } = reading.value else {
        return Err(StoreError::storage());
    };
    Ok(PulsePoint {
        root_id: version.root_id,
        record_id: version.record_id,
        replaces: version.replaces,
        bpm: bpm.value(),
        unit: reading.unit,
        source: reading.source,
        measured_at_ms: reading.measured_at_ms,
        logged_at_ms: reading.logged_at_ms,
        is_demo: reading.is_demo,
        note: row.get("note")?,
    })
}
