use super::{
    ApiError, BodyZone, DemoTarget, PulseConfirmation, PulseOutboxState, PulseTarget, PulseWarning,
    RecordSource, Session,
};
use crate::durable;
use pulsys_api as facade;
use serde::{Deserialize, Serialize};

transport_enum!(Indicator from Indicator {
    HeartRate, BloodPressure, BodyTemperature, Glucose, Sleep, Mood, OxygenInBlood, SpaceRadiation, DistanceFromEarth, Nutrition, Symptom
});
transport_enum!(EventKind from EventKind { NeedHelp, Syncope, VisualFieldLoss, SuspectedClot, FeelingReport });
transport_enum!(SleepQuality from SleepQuality { Poor, Fair, Good });
transport_enum!(DemoScenario from Scenario { Routine, PersistentChange, AlarmEvent });
transport_enum!(Certainty from Certainty { Symptom, Suspicion });
transport_enum!(EventPriority from Priority { Urgent, Normal });
transport_enum!(EventState from EventState { LocalOnly, Pending, Failed, Unknown });

#[derive(Clone, Debug, PartialEq)]
pub struct RecordInput {
    pub key: String,
    pub value: RecordValue,
    pub measured_at_ms: Option<i64>,
    pub note: Option<String>,
    pub replaces: Option<String>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct EventInput {
    pub key: String,
    pub kind: EventKind,
    pub message: Option<String>,
    pub body_zone: Option<BodyZone>,
    pub occurred_at_ms: Option<i64>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct RecordQuery {
    pub indicator: Indicator,
    pub body_zone: Option<BodyZone>,
    pub from_ms: Option<i64>,
    pub to_ms: Option<i64>,
    pub limit: Option<i64>,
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

#[derive(Clone, Debug, PartialEq)]
pub struct EventPoint {
    pub event_id: String,
    pub kind: EventKind,
    pub certainty: Certainty,
    pub priority: EventPriority,
    pub message: Option<String>,
    pub body_zone: Option<BodyZone>,
    pub occurred_at_ms: i64,
    pub logged_at_ms: i64,
    pub is_demo: bool,
    pub state: EventState,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct BloodPressureMmHg {
    pub systolic_mm_hg: f64,
    pub diastolic_mm_hg: f64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SleepWindow {
    pub hours: f64,
    pub quality: Option<SleepQuality>,
    pub window_start_ms: i64,
    pub window_end_ms: i64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SymptomReading {
    pub body_zone: BodyZone,
    pub score: u8,
    pub description: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub enum RecordValue {
    HeartRate { bpm: f64 },
    BloodPressure(BloodPressureMmHg),
    BodyTemperature { celsius: f64 },
    Glucose { mg_dl: f64 },
    Sleep(SleepWindow),
    Mood { score: u8 },
    OxygenInBlood { percentage: f64 },
    SpaceRadiation { usv_h: f64 },
    DistanceFromEarth { km: f64 },
    Nutrition { kcal: f64 },
    Symptom(SymptomReading),
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub enum ActionContent {
    Record {
        value: RecordValue,
        note: Option<String>,
        replaces: Option<String>,
    },
    Event {
        kind: EventKind,
        message: Option<String>,
        body_zone: Option<BodyZone>,
    },
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PreparedAction {
    pub key: String,
    pub at_ms: i64,
    pub content: ActionContent,
    pub target: PulseTarget,
    pub correction_root_id: Option<String>,
    pub demo_to_replace: Option<DemoTarget>,
    pub warnings: Vec<PulseWarning>,
    pub confirmation: PulseConfirmation,
    pub review_fingerprint: Vec<u8>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct ManualReceipt {
    pub key: String,
    pub entity_id: String,
    pub root_id: Option<String>,
    pub source: Option<RecordSource>,
    pub content: ActionContent,
    pub at_ms: i64,
    pub logged_at_ms: i64,
    pub is_demo: bool,
    pub outbox_state: PulseOutboxState,
}

#[derive(Clone, Debug, PartialEq)]
pub enum ManualOutcome {
    NeedsConfirmation { prepared: PreparedAction },
    Saved { receipt: ManualReceipt },
}

#[derive(Clone, Debug, PartialEq)]
pub struct ExportReceipt {
    pub path: String,
    pub generated_at_ms: i64,
    pub bytes: i64,
    pub records: i64,
    pub events: i64,
    pub evaluations: i64,
    pub telemetry: i64,
}

pub fn prepare_record(session: &Session, input: RecordInput) -> Result<PreparedAction, ApiError> {
    session
        .worker
        .run(move |app| durable::convert(&facade::prepare_record(app, input.into())?))
}

pub fn prepare_event(session: &Session, input: EventInput) -> Result<PreparedAction, ApiError> {
    session
        .worker
        .run(move |app| durable::convert(&facade::events::prepare_event(app, input.into())?))
}

pub fn confirm_record(
    session: &Session,
    action: PreparedAction,
) -> Result<ManualOutcome, ApiError> {
    session.worker.run(move |app| {
        let prepared = durable::convert(&action)?;
        facade::confirm_record(app, prepared)?.try_into()
    })
}

pub fn raise(session: &Session, action: PreparedAction) -> Result<ManualOutcome, ApiError> {
    session.worker.run(move |app| {
        let prepared = durable::convert(&action)?;
        facade::events::raise(app, prepared)?.try_into()
    })
}

pub fn list_records(session: &Session, query: RecordQuery) -> Result<Vec<RecordPoint>, ApiError> {
    session.worker.run(move |app| {
        Ok(facade::list_records(app, query.into())?
            .into_iter()
            .map(Into::into)
            .collect())
    })
}

pub fn list_events(session: &Session, limit: Option<i64>) -> Result<Vec<EventPoint>, ApiError> {
    session.worker.run(move |app| {
        let limit = limit.map(|n| usize::try_from(n.clamp(1, 500)).unwrap_or(500));
        Ok(facade::events::list(app, limit)?
            .into_iter()
            .map(Into::into)
            .collect())
    })
}

pub fn load_scenario(session: &Session, scenario: DemoScenario) -> Result<(), ApiError> {
    session
        .worker
        .run(move |app| Ok(facade::demo::load_scenario(app, scenario.into())?))
}

pub fn clear_demo(session: &Session) -> Result<(), ApiError> {
    session.worker.run(|app| Ok(facade::demo::clear(app)?))
}

pub fn export_json(session: &Session, include_telemetry: bool) -> Result<ExportReceipt, ApiError> {
    session
        .worker
        .run(move |app| Ok(facade::reports::export_json(app, include_telemetry)?.into()))
}

pub fn encode_prepared_action(action: PreparedAction) -> Result<Vec<u8>, ApiError> {
    durable::encode_manual(action)
}

pub fn decode_prepared_action(bytes: Vec<u8>) -> Result<PreparedAction, ApiError> {
    durable::decode_manual(&bytes)
}

pub fn is_manual_action(bytes: Vec<u8>) -> Result<bool, ApiError> {
    durable::is_manual(&bytes)
}
