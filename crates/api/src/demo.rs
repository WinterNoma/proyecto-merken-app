use crate::{ApiError, App};
pub use pulsys_store::Scenario;

pub fn has_demo_receipt(app: &App, key: &str) -> Result<bool, ApiError> {
    Ok(app.store.has_demo_receipt(key)?)
}

pub fn load_scenario(app: &mut App, scenario: Scenario) -> Result<(), ApiError> {
    let now = app.now()?;
    app.store
        .load_scenario(scenario, now, &app.app_version)
        .map_err(ApiError::from)
}

pub fn clear(app: &mut App) -> Result<(), ApiError> {
    app.store.clear_demo().map_err(ApiError::from)
}
