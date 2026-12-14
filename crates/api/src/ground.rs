use crate::{ApiError, App, Timestamp, checked_timestamp};
use pulsys_store::ground::ImportInput;
use pulsys_sync::{SyncError, archive, ground::sample_snapshot};

pub use pulsys_store::{
    VerifyTelemetryResult,
    ground::{
        CrewKey, GroundSnapshot, ImportApproval, ImportPreview, ImportReceipt, TelemetryPoint,
        TelemetryQuery,
    },
};
pub use pulsys_sync::simulation::SimAstronaut;

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ImportTarget {
    Feed(CrewKey),
    Archive(String),
}

fn response_error(error: SyncError) -> ApiError {
    ApiError::new(&error.code, None, &error.message)
}

pub fn cached_snapshot(app: &App) -> Result<Option<GroundSnapshot>, ApiError> {
    Ok(app.store.cached_snapshot()?)
}

pub fn refresh_snapshot(
    app: &mut App,
    previous_snapshot_id: Option<String>,
) -> Result<GroundSnapshot, ApiError> {
    let now = app.now()?;
    let next = app.store.next_fixture_frame(now)?;
    let members = sample_snapshot(next).map_err(response_error)?;
    Ok(app.store.replace_fixture(
        previous_snapshot_id.as_deref(),
        members,
        now,
        &app.app_version,
    )?)
}

pub fn list_astronauts() -> Result<Vec<SimAstronaut>, ApiError> {
    archive::sample_astronauts().map_err(response_error)
}

pub fn last_import(app: &App, token: Option<String>) -> Result<Option<ImportReceipt>, ApiError> {
    Ok(app.store.last_simulation_import(token.as_deref())?)
}

pub fn list_telemetry(app: &App, query: TelemetryQuery) -> Result<Vec<TelemetryPoint>, ApiError> {
    for timestamp in [query.from, query.to].into_iter().flatten() {
        checked_timestamp(timestamp.millis(), "observed_at")?;
    }
    Ok(app.store.list_fixture_telemetry(query)?)
}

pub fn verify_telemetry(app: &App, member: CrewKey) -> Result<VerifyTelemetryResult, ApiError> {
    Ok(app.store.verify_fixture(&member)?)
}

fn input(target: ImportTarget, anchor: Timestamp) -> Result<ImportInput, ApiError> {
    match target {
        ImportTarget::Feed(key) => Ok(ImportInput::Feed(key)),
        ImportTarget::Archive(astronaut_id) => {
            let member = list_astronauts()?
                .into_iter()
                .find(|m| m.astronaut_id == astronaut_id)
                .ok_or_else(|| {
                    ApiError::new(
                        "not_found",
                        Some("astronaut_id"),
                        "Unknown simulation profile",
                    )
                })?;
            let records = archive::sample_records(&astronaut_id, anchor).map_err(response_error)?;
            Ok(ImportInput::Archive {
                astronaut_id,
                display_name: member.display_name,
                records,
            })
        }
    }
}

pub fn prepare_import(app: &App, target: ImportTarget) -> Result<ImportPreview, ApiError> {
    let now = app.now()?;
    Ok(app.store.preview_simulation(input(target, now)?, now)?)
}

pub fn confirm_import(
    app: &mut App,
    target: ImportTarget,
    approval: ImportApproval,
) -> Result<ImportReceipt, ApiError> {
    let now = app.now()?;
    let anchor = checked_timestamp(approval.anchor.millis(), "anchor")?;
    let source = input(target, anchor)?;
    Ok(app.store.confirm_simulation(source, approval, now)?)
}
