use crate::{ApiError, App, Timestamp};
use pulsys_store::api::ProfileResponse;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CrewIdentity {
    pub astronaut_id: Option<String>,
    pub display_name: Option<String>,
    pub mission_id: Option<String>,
    pub mission_name: Option<String>,
    pub mission_epoch_ms: Option<i64>,
    pub profile_version: Option<i64>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LocalProfile {
    pub identity: Option<CrewIdentity>,
    pub is_demo: bool,
    pub core_version: String,
    pub rules_version: String,
}

pub fn local_profile(app: &App) -> Result<LocalProfile, ApiError> {
    Ok(LocalProfile::from_response(&app.store.get_profile()?))
}

impl LocalProfile {
    pub(super) fn from_response(response: &ProfileResponse) -> Self {
        let identity = response.profile.as_ref().map(|profile| {
            let text = |path| {
                profile
                    .pointer(path)
                    .and_then(|value| value.as_str())
                    .filter(|value| !value.trim().is_empty())
            };
            CrewIdentity {
                astronaut_id: text("/astronaut/astronaut_id").map(str::to_owned),
                display_name: text("/astronaut/display_name").map(str::to_owned),
                mission_id: text("/astronaut/mission/mission_id").map(str::to_owned),
                mission_name: text("/astronaut/mission/name").map(str::to_owned),
                mission_epoch_ms: text("/astronaut/mission/epoch_utc")
                    .and_then(|epoch| Timestamp::parse_rfc3339(epoch).ok())
                    .map(Timestamp::millis),
                profile_version: profile
                    .pointer("/medical_profile/profile_version")
                    .and_then(|value| value.as_i64()),
            }
        });
        Self {
            identity,
            is_demo: response.is_demo,
            core_version: response.core_version.into(),
            rules_version: response.rules_version.into(),
        }
    }
}
