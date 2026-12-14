use super::{ApiError, Session};
use pulsys_api::{self as facade, ground};
use serde::{Deserialize, Serialize};

transport_enum!(ContextAction from ContextAction { NotAssessed, ReviewMedical, ImmediateProtocol });
transport_enum!(TelemetryMetric from TelemetryMetric { HeartRate, OxygenInBlood, BloodPressure, Glucose, BodyTemperature, Sleep, Mood, Hrv, BodyBattery, DistanceFromEarth });

#[derive(Clone, Debug)]
pub struct GroundSnapshot {
    pub snapshot_id: String,
    pub received_at_ms: i64,
    pub members: Vec<CrewMember>,
    pub stored: u32,
    pub skipped: u32,
}

#[derive(Clone, Debug)]
pub struct CrewMember {
    pub member_id: i64,
    pub name: String,
    pub linked: bool,
    pub assessment: Option<ContextAction>,
    pub readings: Vec<TelemetryReading>,
    pub excluded: u32,
}

#[derive(Clone, Debug)]
pub struct ArchiveMember {
    pub astronaut_id: String,
    pub name: String,
}

#[derive(Clone, Debug)]
pub struct CrewKey {
    pub snapshot_id: String,
    pub member_id: i64,
}

#[derive(Clone, Debug)]
pub struct TelemetryPoint {
    pub reading_id: i64,
    pub reading: TelemetryReading,
    pub observed_at_ms: i64,
    pub batch_id: String,
    pub previous_hash: String,
    pub row_hash: String,
}

#[derive(Clone, Debug)]
pub struct TelemetryQuery {
    pub member: CrewKey,
    pub metric: Option<TelemetryMetric>,
    pub from_ms: Option<i64>,
    pub to_ms: Option<i64>,
    pub limit: u32,
}

#[derive(Clone, Debug)]
pub struct TelemetryCheck {
    pub ok: bool,
    pub checked: u32,
    pub series_checked: u32,
    pub through_reading_id: Option<i64>,
    pub first_bad_reading_id: Option<i64>,
    pub problem: Option<String>,
}

#[derive(Clone, Debug)]
pub struct ImportPreview {
    pub token: String,
    pub anchor_ms: i64,
    pub name: String,
    pub accepted: u32,
    pub excluded: u32,
    pub replaces_demo: bool,
    pub from_ms: i64,
    pub to_ms: i64,
}

transport_enum!(CrewOrigin from CrewOrigin { SimulatedFeed, SimulationArchive });

#[derive(Clone, Debug)]
pub struct ImportReceipt {
    pub origin: CrewOrigin,
    pub name: String,
    pub imported: u32,
    pub excluded: u32,
}

#[derive(Clone, Debug)]
pub enum TelemetryReading {
    Scalar {
        metric: TelemetryMetric,
        value: f64,
        unit: String,
    },
    Pressure {
        systolic_mm_hg: f64,
        diastolic_mm_hg: f64,
    },
    Mood {
        label: String,
    },
}

#[derive(Clone, Debug)]
pub enum ImportTarget {
    Feed { member: CrewKey },
    Archive { astronaut_id: String },
}

pub fn cached_snapshot(session: &Session) -> Result<Option<GroundSnapshot>, ApiError> {
    session
        .worker
        .run(|app| Ok(ground::cached_snapshot(app)?.map(Into::into)))
}

pub fn refresh_snapshot(
    session: &Session,
    previous_snapshot_id: Option<String>,
) -> Result<GroundSnapshot, ApiError> {
    session
        .worker
        .run(move |app| Ok(ground::refresh_snapshot(app, previous_snapshot_id)?.into()))
}

pub fn list_astronauts(session: &Session) -> Result<Vec<ArchiveMember>, ApiError> {
    session.worker.run(|_| {
        Ok(ground::list_astronauts()?
            .into_iter()
            .map(|row| ArchiveMember {
                astronaut_id: row.astronaut_id,
                name: row.display_name,
            })
            .collect())
    })
}

pub fn list_telemetry(
    session: &Session,
    query: TelemetryQuery,
) -> Result<Vec<TelemetryPoint>, ApiError> {
    session.worker.run(move |app| {
        let query = ground::TelemetryQuery {
            member: query.member.into(),
            metric: query.metric.map(Into::into),
            from: query.from_ms.map(facade::Timestamp::from_millis),
            to: query.to_ms.map(facade::Timestamp::from_millis),
            limit: query.limit,
        };
        Ok(ground::list_telemetry(app, query)?
            .into_iter()
            .map(Into::into)
            .collect())
    })
}

pub fn verify_telemetry(session: &Session, member: CrewKey) -> Result<TelemetryCheck, ApiError> {
    session.worker.run(move |app| {
        let check = ground::verify_telemetry(app, member.into())?;
        Ok(TelemetryCheck {
            ok: check.ok,
            checked: check.checked,
            series_checked: check.series_checked,
            through_reading_id: check.checked_through_reading_id,
            first_bad_reading_id: check.first_bad_reading_id,
            problem: check.problem,
        })
    })
}

pub fn prepare_import(session: &Session, target: ImportTarget) -> Result<ImportPreview, ApiError> {
    session.worker.run(move |app| {
        let preview = ground::prepare_import(app, target.into())?;
        Ok(ImportPreview {
            token: preview.approval.token,
            anchor_ms: preview.approval.anchor.millis(),
            name: preview.name,
            accepted: preview.accepted,
            excluded: preview.excluded,
            replaces_demo: preview.replaces_demo,
            from_ms: preview.from.millis(),
            to_ms: preview.to.millis(),
        })
    })
}

pub fn confirm_import(
    session: &Session,
    target: ImportTarget,
    anchor_ms: i64,
    token: String,
) -> Result<ImportReceipt, ApiError> {
    session.worker.run(move |app| {
        let approval = ground::ImportApproval {
            anchor: facade::Timestamp::from_millis(anchor_ms),
            token,
        };
        Ok(ground::confirm_import(app, target.into(), approval)?.into())
    })
}

pub fn last_import(
    session: &Session,
    token: Option<String>,
) -> Result<Option<ImportReceipt>, ApiError> {
    session
        .worker
        .run(move |app| Ok(ground::last_import(app, token)?.map(Into::into)))
}

impl From<ground::ImportReceipt> for ImportReceipt {
    fn from(receipt: ground::ImportReceipt) -> Self {
        Self {
            origin: receipt.origin.into(),
            name: receipt.name,
            imported: receipt.imported,
            excluded: receipt.excluded,
        }
    }
}

impl From<CrewKey> for ground::CrewKey {
    fn from(key: CrewKey) -> Self {
        Self {
            snapshot_id: key.snapshot_id,
            member_id: key.member_id,
        }
    }
}

impl From<ImportTarget> for ground::ImportTarget {
    fn from(target: ImportTarget) -> Self {
        match target {
            ImportTarget::Feed { member } => Self::Feed(member.into()),
            ImportTarget::Archive { astronaut_id } => Self::Archive(astronaut_id),
        }
    }
}

impl From<ground::GroundSnapshot> for GroundSnapshot {
    fn from(snapshot: ground::GroundSnapshot) -> Self {
        Self {
            snapshot_id: snapshot.snapshot_id,
            received_at_ms: snapshot.received_at.millis(),
            members: snapshot.members.into_iter().map(Into::into).collect(),
            stored: snapshot.stored,
            skipped: snapshot.skipped,
        }
    }
}

impl From<facade::CrewSample> for CrewMember {
    fn from(row: facade::CrewSample) -> Self {
        Self {
            member_id: row.id,
            name: row.name,
            linked: row.linked,
            assessment: row.assessment.map(Into::into),
            readings: row.readings.into_iter().map(Into::into).collect(),
            excluded: row.excluded,
        }
    }
}

impl From<ground::TelemetryPoint> for TelemetryPoint {
    fn from(row: ground::TelemetryPoint) -> Self {
        Self {
            reading_id: row.reading_id,
            reading: row.reading.into(),
            observed_at_ms: row.observed_at.millis(),
            batch_id: row.batch_id,
            previous_hash: row.previous_hash,
            row_hash: row.row_hash,
        }
    }
}

impl From<facade::Observation> for TelemetryReading {
    fn from(observation: facade::Observation) -> Self {
        use TelemetryMetric as M;
        use facade::Observation as O;
        let (_, unit, _) = observation.telemetry();
        let scalar = |metric, value| Self::Scalar {
            metric,
            value,
            unit: unit.into(),
        };
        match observation {
            O::HeartRate { bpm } => scalar(M::HeartRate, bpm),
            O::OxygenInBlood { percentage } => scalar(M::OxygenInBlood, percentage),
            O::Glucose { mg_dl } => scalar(M::Glucose, mg_dl),
            O::BodyTemperature { celsius } => scalar(M::BodyTemperature, celsius),
            O::Sleep { hours } => scalar(M::Sleep, hours),
            O::Hrv { ms } => scalar(M::Hrv, ms),
            O::BodyBattery { value } => scalar(M::BodyBattery, value),
            O::DistanceFromEarth { km } => scalar(M::DistanceFromEarth, km),
            O::BloodPressure {
                systolic,
                diastolic,
            } => Self::Pressure {
                systolic_mm_hg: systolic,
                diastolic_mm_hg: diastolic,
            },
            O::Mood { label } => Self::Mood { label },
        }
    }
}
