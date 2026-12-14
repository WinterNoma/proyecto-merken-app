use pulsys_bridge::api::{
    ApiError, BodyZone, PulseConfirmation, PulseInput, PulseOutboxState, RecordSource, Session,
    close_store, decode_prepared_pulse, encode_prepared_pulse,
    journal::{
        ActionContent, BloodPressureMmHg, Certainty, DemoScenario, EventInput, EventKind,
        EventPriority, EventState, Indicator, ManualOutcome, ManualReceipt, PreparedAction,
        RecordInput, RecordQuery, RecordValue, SleepQuality, SleepWindow, SymptomReading,
        confirm_record, decode_prepared_action, encode_prepared_action, is_manual_action,
        list_events, list_records, load_scenario, prepare_event, prepare_record, raise,
    },
    open_store, prepare_pulse,
    status::EvaluationCause,
    zone_status,
};
use std::{
    error::Error,
    fs,
    path::Path,
    time::{SystemTime, UNIX_EPOCH},
};

type TestResult<T = ()> = Result<T, Box<dyn Error>>;

const KEY_RECORD: &str = "00000000-0000-4000-8000-000000000101";
const KEY_EVENT: &str = "00000000-0000-4000-8000-000000000102";
const MESSAGE: &str = "Simulación de ayuda";

#[test]
fn damaged_pulse_review_preserves_demo_and_legacy_files_still_decode() -> TestResult {
    let directory = tempfile::tempdir()?;
    let session = open(directory.path())?;
    load_scenario(&session, DemoScenario::Routine)?;
    let pulse = prepare_pulse(
        &session,
        PulseInput {
            key: KEY_RECORD.into(),
            bpm: 72.0,
            measured_at_ms: None,
            note: None,
            replaces: None,
        },
    )?;
    assert_eq!(pulse.confirmation, PulseConfirmation::Required);
    let mut legacy = serde_json::json!({"version":"1", "action":pulse});
    assert_eq!(decode_prepared_pulse(serde_json::to_vec(&legacy)?)?, pulse);
    let bytes = encode_prepared_pulse(pulse)?;
    let mut damaged: serde_json::Value = serde_json::from_slice(&bytes)?;
    let field = damaged
        .get_mut("action")
        .and_then(|a| a.get_mut("confirmation"))
        .ok_or("Missing confirmation")?;
    *field = serde_json::to_value(PulseConfirmation::Approved)?;
    let bpm = legacy
        .get_mut("action")
        .and_then(|a| a.get_mut("bpm"))
        .ok_or("Missing bpm")?;
    *bpm = serde_json::Value::from(0);
    for file in [damaged, legacy] {
        assert_error(
            decode_prepared_pulse(serde_json::to_vec(&file)?),
            "invalid_value",
            "action",
        )?;
    }
    assert!(zone_status(&session)?.is_demo);
    close_store(&session)?;
    Ok(())
}

#[test]
fn journal_values_round_trip_through_pending_bytes_receipt_and_history() -> TestResult {
    let directory = tempfile::tempdir()?;
    let session = open(directory.path())?;
    let measured_at_ms = recent_utc_ms()?;
    for (index, (indicator, body_zone, value)) in
        record_cases(measured_at_ms).into_iter().enumerate()
    {
        let key = format!("00000000-0000-4000-8000-0000000002{index:02}");
        let note = Some("Lectura ficticia".into());
        let input = RecordInput {
            key: key.clone(),
            value: value.clone(),
            measured_at_ms: Some(measured_at_ms),
            note: note.clone(),
            replaces: None,
        };
        let mut prepared = prepare_record(&session, input)?;
        if prepared.confirmation == PulseConfirmation::Required {
            prepared.confirmation = PulseConfirmation::Approved;
        }
        let restored = decode_prepared_action(encode_prepared_action(prepared)?)?;
        let receipt = saved(confirm_record(&session, restored)?)?;
        assert_eq!(receipt.key, key);
        assert_eq!(receipt.at_ms, measured_at_ms);
        assert!(receipt.logged_at_ms > measured_at_ms);
        assert_eq!(
            receipt.content,
            ActionContent::Record {
                value: value.clone(),
                note: note.clone(),
                replaces: None,
            }
        );

        let points = list_records(&session, query_at(indicator, body_zone, measured_at_ms))?;
        assert_eq!(points.len(), 1, "Expected one {indicator:?} record");
        let point = points.first().ok_or("Expected a stored record")?;
        assert_eq!(point.record_id, receipt.entity_id);
        assert_eq!(point.value, value);
        assert_eq!(point.note, note);
        assert_eq!(point.source, RecordSource::Form);
        assert_eq!(point.measured_at_ms, measured_at_ms);
        assert_eq!(point.logged_at_ms, receipt.logged_at_ms);
    }
    close_store(&session)?;
    Ok(())
}

fn record_cases(at_ms: i64) -> [(Indicator, Option<BodyZone>, RecordValue); 11] {
    use Indicator as I;
    use RecordValue as V;

    [
        (I::HeartRate, None, V::HeartRate { bpm: 73.25 }),
        (
            I::BloodPressure,
            None,
            V::BloodPressure(BloodPressureMmHg {
                systolic_mm_hg: 117.5,
                diastolic_mm_hg: 76.25,
            }),
        ),
        (
            I::BodyTemperature,
            None,
            V::BodyTemperature {
                celsius: f64::from_bits(36.5_f64.to_bits() + 1),
            },
        ),
        (I::Glucose, None, V::Glucose { mg_dl: 94.25 }),
        (
            I::Sleep,
            None,
            V::Sleep(SleepWindow {
                hours: 7.25,
                quality: Some(SleepQuality::Fair),
                window_start_ms: at_ms - 28_800_000,
                window_end_ms: at_ms,
            }),
        ),
        (I::Mood, None, V::Mood { score: 7 }),
        (
            I::OxygenInBlood,
            None,
            V::OxygenInBlood { percentage: 98.25 },
        ),
        (I::SpaceRadiation, None, V::SpaceRadiation { usv_h: 12.25 }),
        (
            I::DistanceFromEarth,
            None,
            V::DistanceFromEarth { km: 424.75 },
        ),
        (I::Nutrition, None, V::Nutrition { kcal: 612.5 }),
        (
            I::Symptom,
            Some(BodyZone::LeftHand),
            V::Symptom(SymptomReading {
                body_zone: BodyZone::LeftHand,
                score: 3,
                description: Some("Molestia ficticia".into()),
            }),
        ),
    ]
}

#[test]
fn pending_format_routes_v2_separately_from_legacy_pulse_and_future_versions() -> TestResult {
    let directory = tempfile::tempdir()?;
    let session = open(directory.path())?;
    let legacy = encode_prepared_pulse(prepare_pulse(
        &session,
        PulseInput {
            key: KEY_RECORD.into(),
            bpm: 73.25,
            measured_at_ms: None,
            note: None,
            replaces: None,
        },
    )?)?;
    assert!(!is_manual_action(legacy.clone())?);
    assert_error(decode_prepared_action(legacy), "invalid_value", "action")?;

    let prepared = prepare_help(&session, recent_utc_ms()?)?;
    let bytes = encode_prepared_action(prepared.clone())?;
    let envelope: serde_json::Value = serde_json::from_slice(&bytes)?;
    assert_eq!(
        envelope.get("version").and_then(|value| value.as_str()),
        Some("2")
    );
    assert!(is_manual_action(bytes.clone())?);
    assert_eq!(decode_prepared_action(bytes)?, prepared);

    let future = br#"{"version":"3","action":{}}"#.to_vec();
    assert_error(
        is_manual_action(future.clone()),
        "unsupported_action_version",
        "action.version",
    )?;
    assert_error(
        decode_prepared_action(future),
        "unsupported_action_version",
        "action.version",
    )?;
    let damaged_v2 = br#"{"version":"2","action":{}}"#.to_vec();
    assert!(is_manual_action(damaged_v2.clone())?);
    assert_error(
        decode_prepared_action(damaged_v2),
        "invalid_value",
        "action",
    )?;
    close_store(&session)?;
    Ok(())
}

#[test]
fn a_damaged_review_cannot_authorize_help_or_replace_demo() -> TestResult {
    let directory = tempfile::tempdir()?;
    let session = open(directory.path())?;
    load_scenario(&session, DemoScenario::Routine)?;
    let action = prepare_help(&session, recent_utc_ms()?)?;
    assert_eq!(action.confirmation, PulseConfirmation::Required);
    let bytes = encode_prepared_action(action)?;
    for (field, replacement) in [
        (
            "confirmation",
            serde_json::to_value(PulseConfirmation::Approved)?,
        ),
        ("at_ms", serde_json::Value::from(i64::MAX)),
    ] {
        let mut envelope: serde_json::Value = serde_json::from_slice(&bytes)?;
        let value = envelope
            .get_mut("action")
            .and_then(|data| data.get_mut(field))
            .ok_or("Missing review field")?;
        *value = replacement;
        let damaged = decode_prepared_action(serde_json::to_vec(&envelope)?);
        assert_error(damaged, "invalid_value", "action")?;
    }
    assert!(zone_status(&session)?.is_demo);
    assert!(list_events(&session, None)?.is_empty());
    close_store(&session)?;
    Ok(())
}

#[test]
fn record_and_event_actions_are_rejected_by_the_other_command() -> TestResult {
    let directory = tempfile::tempdir()?;
    let session = open(directory.path())?;
    let at_ms = recent_utc_ms()?;
    let reading = prepare_record(
        &session,
        RecordInput {
            key: KEY_RECORD.into(),
            value: RecordValue::Mood { score: 7 },
            measured_at_ms: Some(at_ms),
            note: None,
            replaces: None,
        },
    )?;
    let event = prepare_help(&session, at_ms)?;
    assert_error(raise(&session, reading), "invalid_value", "action")?;
    assert_error(confirm_record(&session, event), "invalid_value", "action")?;
    assert!(list_events(&session, None)?.is_empty());
    assert!(list_records(&session, query_at(Indicator::Mood, None, at_ms))?.is_empty());
    close_store(&session)?;
    Ok(())
}

#[test]
fn demo_help_renews_approval_and_replays_a_local_receipt_after_reopen() -> TestResult {
    let directory = tempfile::tempdir()?;
    let path = directory.path();
    let pending = path.join("journal-pending");
    let session = open(path)?;
    load_scenario(&session, DemoScenario::AlarmEvent)?;
    let occurred_at_ms = recent_utc_ms()?;
    let mut original = prepare_help(&session, occurred_at_ms)?;
    assert_eq!(original.at_ms, occurred_at_ms);
    assert_eq!(original.confirmation, PulseConfirmation::Required);
    assert!(original.demo_to_replace.is_some());
    original.confirmation = PulseConfirmation::Approved;
    fs::write(&pending, encode_prepared_action(original.clone())?)?;
    close_store(&session)?;

    let session = open(path)?;
    load_scenario(&session, DemoScenario::AlarmEvent)?;
    let restored = decode_prepared_action(fs::read(&pending)?)?;
    assert_eq!(restored, original);
    let reviewed = refresh_demo_approval(&session, restored)?;
    fs::write(&pending, encode_prepared_action(reviewed.clone())?)?;
    close_store(&session)?;

    let session = open(path)?;
    let restored = decode_prepared_action(fs::read(&pending)?)?;
    assert_eq!(restored, reviewed);
    assert_rejected_mutation(&session, &restored)?;
    let receipt = saved(raise(&session, restored.clone())?)?;
    assert_eq!(receipt.key, restored.key);
    assert_eq!(receipt.content, restored.content);
    assert_eq!(receipt.at_ms, restored.at_ms);
    assert!(receipt.logged_at_ms > occurred_at_ms);
    assert_eq!(receipt.root_id, None);
    assert!(!receipt.is_demo);
    assert_eq!(receipt.outbox_state, PulseOutboxState::Pending);
    close_store(&session)?;

    let session = open(path)?;
    let retry = decode_prepared_action(fs::read(&pending)?)?;
    assert_eq!(saved(raise(&session, retry)?)?, receipt);
    assert_local_help_state(&session, &receipt)?;
    close_store(&session)?;
    Ok(())
}

fn refresh_demo_approval(
    session: &Session,
    original: PreparedAction,
) -> TestResult<PreparedAction> {
    let old_demo = original.demo_to_replace.clone();
    let old_fingerprint = original.review_fingerprint.clone();
    let ManualOutcome::NeedsConfirmation { mut prepared } = raise(session, original)? else {
        return Err("Expected the new DEMO generation to require confirmation".into());
    };
    assert!(prepared.demo_to_replace.is_some());
    assert_ne!(prepared.demo_to_replace, old_demo);
    assert_ne!(prepared.review_fingerprint, old_fingerprint);
    assert_eq!(prepared.confirmation, PulseConfirmation::Required);
    assert_eq!(
        raise(session, prepared.clone())?,
        ManualOutcome::NeedsConfirmation {
            prepared: prepared.clone()
        }
    );
    prepared.confirmation = PulseConfirmation::Approved;
    Ok(prepared)
}

fn assert_rejected_mutation(session: &Session, restored: &PreparedAction) -> TestResult {
    let mut changed = restored.clone();
    let ActionContent::Event { message, .. } = &mut changed.content else {
        return Err("Expected a prepared event".into());
    };
    *message = Some("Mensaje alterado".into());
    let changed = decode_prepared_action(encode_prepared_action(changed)?)?;
    assert_error(raise(session, changed), "action_expired", "key")?;
    let before = list_events(session, None)?;
    assert!(!before.is_empty());
    assert!(
        before
            .iter()
            .all(|event| event.is_demo && event.state == EventState::LocalOnly)
    );
    Ok(())
}

fn assert_local_help_state(session: &Session, receipt: &ManualReceipt) -> TestResult {
    let timeline = list_events(session, None)?;
    assert_eq!(timeline.len(), 1);
    let event = timeline
        .first()
        .ok_or("Expected help in the event timeline")?;
    assert_eq!(event.event_id, receipt.entity_id);
    assert_eq!(event.kind, EventKind::NeedHelp);
    assert_eq!(event.message.as_deref(), Some(MESSAGE));
    assert_eq!(event.body_zone, Some(BodyZone::RightHand));
    assert_eq!(event.occurred_at_ms, receipt.at_ms);
    assert_eq!(event.logged_at_ms, receipt.logged_at_ms);
    assert_eq!(event.priority, EventPriority::Urgent);
    assert_eq!(event.certainty, Certainty::Symptom);
    assert_eq!(event.state, EventState::Pending);
    assert!(!event.is_demo);

    let overview = zone_status(session)?
        .overview
        .ok_or("Expected a health overview")?;
    assert!(!overview.is_demo);
    assert!(overview.pending >= 1);
    assert_eq!(overview.failed, 0);
    assert_eq!(overview.last_push_at_ms, None);
    assert!(overview.alerts.iter().any(|alert| {
        alert.cause
            == (EvaluationCause::Event {
                kind: EventKind::NeedHelp,
            })
            && alert.input_event_ids.first() == Some(&receipt.entity_id)
    }));
    Ok(())
}

fn prepare_help(session: &Session, occurred_at_ms: i64) -> Result<PreparedAction, ApiError> {
    prepare_event(
        session,
        EventInput {
            key: KEY_EVENT.into(),
            kind: EventKind::NeedHelp,
            message: Some(MESSAGE.into()),
            body_zone: Some(BodyZone::RightHand),
            occurred_at_ms: Some(occurred_at_ms),
        },
    )
}

fn query_at(indicator: Indicator, body_zone: Option<BodyZone>, at_ms: i64) -> RecordQuery {
    RecordQuery {
        indicator,
        body_zone,
        from_ms: Some(at_ms),
        to_ms: Some(at_ms),
        limit: None,
        include_superseded: false,
    }
}

fn assert_error<T>(result: Result<T, ApiError>, code: &str, field: &str) -> TestResult {
    let error = result.err().ok_or("Expected a typed bridge error")?;
    assert_eq!(error.code, code);
    assert_eq!(error.field.as_deref(), Some(field));
    Ok(())
}

fn saved(outcome: ManualOutcome) -> TestResult<ManualReceipt> {
    match outcome {
        ManualOutcome::Saved { receipt } => Ok(receipt),
        ManualOutcome::NeedsConfirmation { prepared } => {
            Err(format!("Expected a saved journal action, got {prepared:?}").into())
        }
    }
}

fn recent_utc_ms() -> TestResult<i64> {
    let unix_seconds = i64::try_from(SystemTime::now().duration_since(UNIX_EPOCH)?.as_secs())?;
    Ok((unix_seconds - 60) * 1_000 + 123)
}

fn open(path: &Path) -> TestResult<Session> {
    Ok(open_store(
        path.to_str().ok_or("Expected a UTF-8 path")?.into(),
        "test".into(),
    )?)
}
