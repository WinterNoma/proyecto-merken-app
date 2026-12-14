mod confirmation;
mod persistence;

use super::*;
use pulsys_core::time::Timestamp;
use std::error::Error;

const NOW_MS: i64 = 1_800_000_000_000;
const VERSION: &str = "0.1.0";
type TestResult = Result<(), Box<dyn Error>>;

fn now() -> Timestamp {
    Timestamp::from_millis(NOW_MS)
}

fn key(number: u32) -> String {
    format!("00000000-0000-4000-8000-{number:012x}")
}

fn temperature(number: u32) -> ManualDraft {
    ManualDraft {
        key: key(number),
        at_ms: NOW_MS,
        content: ActionContent::Record {
            value: RecordValue::BodyTemperature { celsius: 36.7 },
            note: Some("Synthetic note".into()),
            replaces: None,
        },
    }
}

fn event(number: u32, kind: EventKind) -> ManualDraft {
    ManualDraft {
        key: key(number),
        at_ms: NOW_MS,
        content: ActionContent::Event {
            kind,
            message: Some("Synthetic message".into()),
            body_zone: Some(BodyZone::LeftFoot),
        },
    }
}

fn saved(outcome: ManualOutcome) -> Result<ManualReceipt, Box<dyn Error>> {
    match outcome {
        ManualOutcome::Saved(receipt) => Ok(receipt),
        ManualOutcome::NeedsConfirmation(_) => Err("Expected a saved action".into()),
    }
}

fn pending(outcome: ManualOutcome) -> Result<PreparedAction, Box<dyn Error>> {
    match outcome {
        ManualOutcome::NeedsConfirmation(action) => Ok(action),
        ManualOutcome::Saved(_) => Err("Expected a pending action".into()),
    }
}

fn rejected<T>(result: Result<T, StoreError>) -> Result<StoreError, Box<dyn Error>> {
    result.err().ok_or_else(|| "Expected a store error".into())
}

fn counts(store: &Store) -> rusqlite::Result<(i64, i64, i64, i64)> {
    store.conn.query_row(
        "SELECT (SELECT count(*) FROM records), (SELECT count(*) FROM events),
                (SELECT count(*) FROM outbox), (SELECT count(*) FROM pulse_operations)",
        [],
        |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?)),
    )
}
