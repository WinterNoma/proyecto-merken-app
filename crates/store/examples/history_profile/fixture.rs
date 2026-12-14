use super::ProfileResult;
use pulsys_core::{
    catalog::{BodyZone, Indicator},
    record::RecordSource,
    time::Timestamp,
};
use pulsys_store::{
    PullCheckpoint, PulledChange, Store,
    reading::{RecordPoint, RecordQuery, RecordValue},
};
use serde_json::json;
use std::{cmp::Reverse, io};

pub const APP_VERSION: &str = "history-profile";
pub const FIXED_NOW_MS: i64 = 1_800_000_000_000;

const OWNER_ID: &str = "00000000-0000-4000-8001-000000000001";
const PAGE_SIZE: usize = 500;
const MINUTE_MS: i64 = 60_000;
const READING_INTERVAL_MS: i64 = 15 * MINUTE_MS;

pub struct Journal {
    entries: Vec<Entry>,
}

struct Entry {
    sequence: i64,
    indicator: Indicator,
    zone: Option<BodyZone>,
    point: RecordPoint,
}

impl Journal {
    pub fn new(roots: u32) -> ProfileResult<Self> {
        let mut entries = Vec::new();
        for ordinal in 0..roots {
            let measured_at_ms =
                FIXED_NOW_MS - 3 * MINUTE_MS - i64::from(roots - 1 - ordinal) * READING_INTERVAL_MS;
            let sequence = i64::try_from(entries.len())? + 1;
            let root = Entry::root(ordinal, sequence, measured_at_ms);
            let correction = root
                .point
                .superseded_by
                .as_ref()
                .map(|id| root.corrected(ordinal, id));
            entries.push(root);
            entries.extend(correction);
        }
        Ok(Self { entries })
    }

    pub fn len(&self) -> usize {
        self.entries.len()
    }

    pub fn seed(&self, store: &mut Store) -> ProfileResult<()> {
        let now = Timestamp::from_millis(FIXED_NOW_MS);
        store.upsert_profile(
            &json!({
                "astronaut": {"astronaut_id": OWNER_ID, "display_name": "Fictional crew"},
                "medical_profile": {"profile_version": 1},
                "medical_conditions": [],
            }),
            false,
            now,
        )?;
        let mut cursor = None;
        let mut last_seq = 0;
        for page in self.entries.chunks(PAGE_SIZE) {
            let last = page
                .last()
                .ok_or_else(|| io::Error::other("Empty seed page"))?;
            let changes = page
                .iter()
                .map(Entry::change)
                .collect::<ProfileResult<Vec<_>>>()?;
            let next_cursor = format!("synthetic-{}", last.sequence);
            let applied = store.apply_journal_page(
                PullCheckpoint {
                    astronaut_id: OWNER_ID,
                    cursor: cursor.as_deref(),
                    last_seq,
                },
                &changes,
                &next_cursor,
                now,
            )?;
            if applied != page.len() {
                return Err(io::Error::other(format!(
                    "Applied {applied} of {} synthetic changes",
                    page.len()
                ))
                .into());
            }
            cursor = Some(next_cursor);
            last_seq = last.sequence;
        }
        Ok(())
    }

    pub fn history(&self, query: &RecordQuery) -> Vec<RecordPoint> {
        let mut matches = self
            .entries
            .iter()
            .filter(|entry| {
                let point = &entry.point;
                entry.indicator == query.indicator
                    && query.body_zone.is_none_or(|zone| entry.zone == Some(zone))
                    && query
                        .from_ms
                        .is_none_or(|start| point.measured_at_ms >= start)
                    && query.to_ms.is_none_or(|end| point.measured_at_ms <= end)
                    && (query.include_superseded || point.effective)
            })
            .collect::<Vec<_>>();
        matches.sort_unstable_by_key(|entry| Reverse((entry.point.measured_at_ms, entry.sequence)));
        matches
            .into_iter()
            .take(query.limit.unwrap_or(100))
            .map(|entry| entry.point.clone())
            .collect()
    }

    pub fn latest_by_series(
        &self,
    ) -> ProfileResult<Vec<(Indicator, Option<BodyZone>, RecordPoint)>> {
        [
            (Indicator::HeartRate, None),
            (Indicator::BloodPressure, None),
            (Indicator::Symptom, Some(BodyZone::Head)),
            (Indicator::Symptom, Some(BodyZone::Neck)),
        ]
        .into_iter()
        .map(|(indicator, zone)| {
            let latest = self
                .history(&RecordQuery {
                    indicator,
                    body_zone: zone,
                    from_ms: None,
                    to_ms: None,
                    limit: Some(1),
                    include_superseded: false,
                })
                .into_iter()
                .next()
                .ok_or_else(|| {
                    io::Error::other(format!("Missing fixture data for {indicator:?}/{zone:?}"))
                })?;
            Ok((indicator, zone, latest))
        })
        .collect()
    }
}

impl Entry {
    fn root(ordinal: u32, sequence: i64, measured_at_ms: i64) -> Self {
        let (indicator, zone, value) = synthetic_value(ordinal, 0);
        let record_id = record_id(sequence);
        let superseded_by = (ordinal.is_multiple_of(11)).then(|| self::record_id(sequence + 1));
        Self {
            sequence,
            indicator,
            zone,
            point: RecordPoint {
                root_id: record_id.clone(),
                record_id,
                replaces: None,
                value,
                note: ordinal
                    .is_multiple_of(17)
                    .then(|| "Fictional crew journal entry".into()),
                source: RecordSource::Form,
                measured_at_ms,
                logged_at_ms: measured_at_ms + 10_000,
                is_demo: false,
                effective: superseded_by.is_none(),
                superseded_by,
                future_timestamp: false,
            },
        }
    }

    fn corrected(&self, ordinal: u32, id: &str) -> Self {
        let (_, _, value) = synthetic_value(ordinal, 1);
        let shift_ms = if ordinal.is_multiple_of(3) {
            MINUTE_MS
        } else {
            0
        };
        Self {
            sequence: self.sequence + 1,
            indicator: self.indicator,
            zone: self.zone,
            point: RecordPoint {
                root_id: self.point.root_id.clone(),
                record_id: id.into(),
                replaces: Some(self.point.record_id.clone()),
                value,
                note: Some("Fictional correction".into()),
                source: RecordSource::Earth,
                measured_at_ms: self.point.measured_at_ms + shift_ms,
                logged_at_ms: self.point.measured_at_ms + 2 * MINUTE_MS,
                is_demo: false,
                effective: true,
                superseded_by: None,
                future_timestamp: false,
            },
        }
    }

    fn change(&self) -> ProfileResult<PulledChange> {
        let point = &self.point;
        let measurement = point.value.measurement()?;
        Ok(PulledChange {
            seq: self.sequence,
            entity: "record".into(),
            id: point.record_id.clone(),
            payload: json!({
                "astronaut_id": OWNER_ID,
                "record_id": point.record_id,
                "indicator": measurement.indicator(),
                "value": measurement.to_value(),
                "unit": measurement.unit(),
                "measured_at": Timestamp::from_millis(point.measured_at_ms),
                "logged_at": Timestamp::from_millis(point.logged_at_ms),
                "received_at": Timestamp::from_millis(point.logged_at_ms + 100),
                "source": point.source,
                "replaces": point.replaces,
                "note": point.note,
                "seq": self.sequence,
                "schema_version": 1,
                "app_version": APP_VERSION,
            }),
        })
    }
}

fn synthetic_value(ordinal: u32, revision: u8) -> (Indicator, Option<BodyZone>, RecordValue) {
    let variation = f64::from(ordinal % 5);
    let adjustment = f64::from(revision);
    match ordinal % 8 {
        0 | 2 | 4 | 6 => (
            Indicator::HeartRate,
            None,
            RecordValue::HeartRate {
                bpm: 68.0 + variation + adjustment,
            },
        ),
        1 | 5 => (
            Indicator::BloodPressure,
            None,
            RecordValue::BloodPressure {
                systolic_mm_hg: 112.0 + variation + adjustment,
                diastolic_mm_hg: 72.0 + variation,
            },
        ),
        slot => {
            let zone = if slot == 3 {
                BodyZone::Head
            } else {
                BodyZone::Neck
            };
            (
                Indicator::Symptom,
                Some(zone),
                RecordValue::Symptom {
                    body_zone: zone,
                    score: 1 + revision,
                    description: None,
                },
            )
        }
    }
}

fn record_id(sequence: i64) -> String {
    format!("00000000-0000-4000-8000-{sequence:012x}")
}
