use pulsys_core::observation::CrewSample;

use crate::SyncError;

use super::parse_snapshot;

const FIRST_ROSTER: &[u8] = include_bytes!("fixture/first.json");
const SECOND_ROSTER: &[u8] = include_bytes!("fixture/second.json");
const NOT_ASSESSED: &[u8] = br#"{"coreAction":"NOT_ASSESSED"}"#;
const REVIEW_MEDICAL: &[u8] = br#"{"coreAction":"REVIEW_MEDICAL"}"#;
const IMMEDIATE_PROTOCOL: &[u8] = br#"{"coreAction":"IMMEDIATE_PROTOCOL"}"#;

pub fn sample_snapshot(second: bool) -> Result<Vec<CrewSample>, SyncError> {
    if second {
        parse_snapshot(
            SECOND_ROSTER,
            &[(11, NOT_ASSESSED), (12, IMMEDIATE_PROTOCOL)],
        )
    } else {
        parse_snapshot(FIRST_ROSTER, &[(11, NOT_ASSESSED), (12, REVIEW_MEDICAL)])
    }
}
