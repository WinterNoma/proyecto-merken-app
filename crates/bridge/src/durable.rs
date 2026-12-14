use crate::api::{ApiError, PreparedPulse, journal::PreparedAction};
use serde::{Deserialize, Serialize, de::DeserializeOwned};
use sha2::{Digest, Sha256};

#[derive(Deserialize)]
struct DurableVersion {
    version: String,
}

#[derive(Serialize, Deserialize)]
#[serde(tag = "version", deny_unknown_fields)]
enum DurablePreparedPulse {
    #[serde(rename = "1")]
    Legacy { action: PreparedPulse },
    #[serde(rename = "pulse.2")]
    Checked {
        action: PreparedPulse,
        checksum: [u8; 32],
    },
}

#[derive(Serialize, Deserialize)]
#[serde(tag = "version", deny_unknown_fields)]
enum DurableManual {
    #[serde(rename = "2")]
    V2 {
        action: PreparedAction,
        checksum: [u8; 32],
    },
}

pub(crate) fn encode_manual(action: PreparedAction) -> Result<Vec<u8>, ApiError> {
    let checksum = manual_checksum(&action)?;
    serde_json::to_vec(&DurableManual::V2 { action, checksum }).map_err(|_| invalid_action())
}

pub(crate) fn decode_manual(bytes: &[u8]) -> Result<PreparedAction, ApiError> {
    if !is_manual(bytes)? {
        return Err(invalid_action());
    }
    let DurableManual::V2 { action, checksum } =
        serde_json::from_slice(bytes).map_err(|_| invalid_action())?;
    if manual_checksum(&action)? != checksum {
        return Err(invalid_action());
    }
    Ok(action)
}

fn manual_checksum(action: &PreparedAction) -> Result<[u8; 32], ApiError> {
    check_dart_timestamp(action.at_ms)?;
    if let crate::api::journal::ActionContent::Record {
        value: crate::api::journal::RecordValue::Sleep(window),
        ..
    } = &action.content
    {
        check_dart_timestamp(window.window_start_ms)?;
        check_dart_timestamp(window.window_end_ms)?;
    }
    let data = serde_json::to_vec(&("pulsys.manual.2", action)).map_err(|_| invalid_action())?;
    Ok(Sha256::digest(data).into())
}

fn check_dart_timestamp(ms: i64) -> Result<(), ApiError> {
    const MAX_DART_MS: i64 = 8_640_000_000_000_000;
    if (-MAX_DART_MS..=MAX_DART_MS).contains(&ms) {
        Ok(())
    } else {
        Err(invalid_action())
    }
}

pub(crate) fn is_manual(bytes: &[u8]) -> Result<bool, ApiError> {
    let header: DurableVersion = serde_json::from_slice(bytes).map_err(|_| invalid_action())?;
    match header.version.as_str() {
        "1" | "pulse.2" => Ok(false),
        "2" => Ok(true),
        _ => Err(unsupported_version()),
    }
}

fn unsupported_version() -> ApiError {
    ApiError {
        code: "unsupported_action_version".into(),
        field: Some("action.version".into()),
        message: "The pending action requires a different application version".into(),
    }
}

pub(crate) fn encode(action: PreparedPulse) -> Result<Vec<u8>, ApiError> {
    let checksum = pulse_checksum(&action)?;
    serde_json::to_vec(&DurablePreparedPulse::Checked { action, checksum })
        .map_err(|_| invalid_action())
}

fn pulse_checksum(action: &PreparedPulse) -> Result<[u8; 32], ApiError> {
    check_dart_timestamp(action.measured_at_ms)?;
    if !action.bpm.is_finite() || action.bpm <= 0.0 {
        return Err(invalid_action());
    }
    let data = serde_json::to_vec(&("pulsys.pulse.2", action)).map_err(|_| invalid_action())?;
    Ok(Sha256::digest(data).into())
}

pub(crate) fn decode(bytes: &[u8]) -> Result<PreparedPulse, ApiError> {
    let header: DurableVersion = serde_json::from_slice(bytes).map_err(|_| invalid_action())?;
    if !matches!(header.version.as_str(), "1" | "pulse.2") {
        return Err(unsupported_version());
    }
    match serde_json::from_slice(bytes).map_err(|_| invalid_action())? {
        DurablePreparedPulse::Legacy { action } => {
            pulse_checksum(&action)?;
            Ok(action)
        }
        DurablePreparedPulse::Checked { action, checksum } => {
            if pulse_checksum(&action)? != checksum {
                return Err(invalid_action());
            }
            Ok(action)
        }
    }
}

impl TryFrom<pulsys_api::PreparedPulse> for PreparedPulse {
    type Error = ApiError;

    fn try_from(action: pulsys_api::PreparedPulse) -> Result<Self, Self::Error> {
        convert(&action)
    }
}

impl TryFrom<PreparedPulse> for pulsys_api::PreparedPulse {
    type Error = ApiError;

    fn try_from(action: PreparedPulse) -> Result<Self, Self::Error> {
        convert(&action)
    }
}

pub(crate) fn convert<T: Serialize, U: DeserializeOwned>(action: &T) -> Result<U, ApiError> {
    let bytes = serde_json::to_vec(action).map_err(|_| invalid_action())?;
    serde_json::from_slice(&bytes).map_err(|_| invalid_action())
}

fn invalid_action() -> ApiError {
    ApiError {
        code: "invalid_value".into(),
        field: Some("action".into()),
        message: "The prepared action has an invalid format".into(),
    }
}
