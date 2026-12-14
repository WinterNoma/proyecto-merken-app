use super::ActionContent;
use crate::{
    StoreError,
    pulse::{PulseWarning, checked_timestamp, record_warnings},
    records::{MAX_TEXT, err},
};
use pulsys_core::{
    catalog::BodyZone, effective::SeriesKey, measurement::Measurement, record::EventKind,
    time::Timestamp, validate_text,
};

pub(super) struct ValidatedAction<'a> {
    pub(super) at: Timestamp,
    pub(super) content: ValidatedContent<'a>,
}

pub(super) enum ValidatedContent<'a> {
    Record {
        measurement: Measurement,
        note: Option<&'a str>,
        replaces: Option<&'a str>,
    },
    Event {
        kind: EventKind,
        message: Option<&'a str>,
        body_zone: Option<BodyZone>,
    },
}

impl<'a> ValidatedAction<'a> {
    pub(super) fn new(content: &'a ActionContent, at_ms: i64) -> Result<Self, StoreError> {
        let (field, content) = match content {
            ActionContent::Record {
                value,
                note,
                replaces,
            } => (
                "measured_at_ms",
                ValidatedContent::Record {
                    measurement: value.measurement()?,
                    note: checked_text("note", note.as_deref())?,
                    replaces: replaces.as_deref(),
                },
            ),
            ActionContent::Event {
                kind,
                message,
                body_zone,
            } => (
                "occurred_at_ms",
                ValidatedContent::Event {
                    kind: allowed_event(*kind)?,
                    message: checked_text("message", message.as_deref())?,
                    body_zone: *body_zone,
                },
            ),
        };
        Ok(Self {
            at: checked_timestamp(at_ms, field)?,
            content,
        })
    }

    pub(super) fn correction(&self) -> Option<(&'a str, SeriesKey)> {
        let ValidatedContent::Record {
            measurement,
            replaces: Some(replaces),
            ..
        } = &self.content
        else {
            return None;
        };
        let series = SeriesKey {
            indicator: measurement.indicator(),
            body_zone: measurement.body_zone(),
        };
        Some((replaces, series))
    }

    pub(super) fn warnings(&self, now: Timestamp) -> Vec<PulseWarning> {
        match &self.content {
            ValidatedContent::Record { measurement, .. } => {
                record_warnings(measurement, self.at, now)
            }
            ValidatedContent::Event { .. } => Vec::new(),
        }
    }
}

fn checked_text<'a>(field: &str, text: Option<&'a str>) -> Result<Option<&'a str>, StoreError> {
    if let Some(text) = text {
        validate_text(field, text, MAX_TEXT)?;
    }
    Ok(text)
}

fn allowed_event(kind: EventKind) -> Result<EventKind, StoreError> {
    match kind {
        EventKind::NeedHelp | EventKind::FeelingReport => Ok(kind),
        _ => Err(err(
            "invalid_value",
            "kind",
            "Event kind is not allowed from the app",
        )),
    }
}
