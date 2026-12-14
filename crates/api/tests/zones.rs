use pulsys_api::{
    BodyZone, Direction, Escalation, PulseEvaluation, RecordValue, SourceKind, Status,
    SymptomEvaluation, Timestamp, ZoneSnapshot, ZoneState, close_store, open_store,
    status::EvaluationCause, zone_status,
};
use pulsys_core::{RULES_VERSION, catalog::Indicator, rules::MINUTE};
use pulsys_store::{
    Store,
    api::{LogRecordInput, LogResult},
};
use serde_json::{Value, json};
use std::{
    error::Error,
    sync::{
        Arc,
        atomic::{AtomicUsize, Ordering},
    },
};

const NOW_MS: i64 = 1_800_000_000_000;
const APP_VERSION: &str = "0.1.0";

fn log_fixture(
    store: &mut Store,
    indicator: Indicator,
    value: Value,
    offset_ms: i64,
) -> Result<String, Box<dyn Error>> {
    let result = store.log_record(
        LogRecordInput {
            indicator,
            value,
            measured_at: Some(Timestamp::from_millis(NOW_MS + offset_ms)),
            source: None,
            note: None,
            confirm_warnings: false,
        },
        Timestamp::from_millis(NOW_MS),
        APP_VERSION,
    )?;
    match result {
        LogResult::Saved { record, .. } => Ok(record.record_id),
        LogResult::NeedsConfirmation { .. } => Err("Fixture must not need confirmation".into()),
    }
}

fn expected_zones(symptom_ids: Vec<String>) -> Vec<ZoneState> {
    let left_arm = ZoneState {
        zone_id: BodyZone::LeftArm,
        status: Status::Change,
        symptoms: vec![SymptomEvaluation {
            status: Status::Change,
            reason: None,
            evaluated_at_ms: NOW_MS,
            rule_id: "symptom.attention_high".into(),
            rule_version: RULES_VERSION.into(),
            source_kind: SourceKind::DemoHeuristic,
            source_ref: None,
            input_record_ids: symptom_ids,
            input_event_ids: Vec::new(),
        }],
    };
    BodyZone::ALL
        .into_iter()
        .map(|zone_id| {
            if zone_id == left_arm.zone_id {
                left_arm.clone()
            } else {
                ZoneState {
                    zone_id,
                    status: Status::NotEvaluated,
                    symptoms: Vec::new(),
                }
            }
        })
        .collect()
}

fn expected_pulse(pulse_ids: Vec<String>) -> PulseEvaluation {
    PulseEvaluation {
        status: Status::Change,
        reason: None,
        direction: Some(Direction::Up),
        persistent: false,
        escalation: Escalation::SelfCare,
        evaluated_at_ms: NOW_MS,
        latest_measured_at_ms: Some(NOW_MS),
        rule_id: "heart_rate.attention_high".into(),
        rule_version: RULES_VERSION.into(),
        source_kind: SourceKind::Published,
        source_ref: Some("AHA: resting tachycardia > 100 bpm".into()),
        input_record_ids: pulse_ids,
        history_count: 3,
        history_needed: 3,
        baseline_bpm: Some(74.0),
    }
}

#[test]
fn zones_project_symptom_evidence_and_independent_pulse_evaluation() -> Result<(), Box<dyn Error>> {
    let dir = tempfile::tempdir()?;
    let mut store = Store::open(&dir.path().join("pulsys.sqlite3"))?;
    let older = log_fixture(
        &mut store,
        Indicator::Symptom,
        json!({"body_zone": "left_arm", "score": 3}),
        -2 * MINUTE,
    )?;
    let latest = log_fixture(
        &mut store,
        Indicator::Symptom,
        json!({"body_zone": "left_arm", "score": 5}),
        -MINUTE,
    )?;
    let mut pulse_ids = Vec::new();
    for minutes in [-3, -2, -1] {
        pulse_ids.push(log_fixture(
            &mut store,
            Indicator::HeartRate,
            json!({"bpm": 74}),
            minutes * MINUTE,
        )?);
    }
    pulse_ids.push(log_fixture(
        &mut store,
        Indicator::HeartRate,
        json!({"bpm": 110}),
        0,
    )?);
    pulse_ids.reverse();
    store.close()?;

    let clock_reads = Arc::new(AtomicUsize::new(0));
    let calls = Arc::clone(&clock_reads);
    let mut app = open_store(
        dir.path(),
        APP_VERSION.into(),
        Box::new(move || {
            calls.fetch_add(1, Ordering::Relaxed);
            Ok(Timestamp::from_millis(NOW_MS))
        }),
    )?;
    let actual = zone_status(&mut app)?;
    assert_eq!(clock_reads.load(Ordering::Relaxed), 1);
    assert_eq!(actual.evaluated_at_ms, NOW_MS);
    assert!(!actual.is_demo);
    assert!(!actual.is_store_empty);
    assert_eq!(
        actual.zones,
        expected_zones(vec![latest.clone(), older.clone()])
    );
    assert_eq!(actual.pulse, expected_pulse(pulse_ids.clone()));
    assert_overview_evidence(&actual, &pulse_ids, &[latest, older])?;
    close_store(app)?;
    Ok(())
}

fn assert_overview_evidence(
    actual: &ZoneSnapshot,
    pulse_ids: &[String],
    symptom_ids: &[String],
) -> Result<(), Box<dyn Error>> {
    assert_eq!(actual.overview.evaluated_at_ms, actual.evaluated_at_ms);
    let pulse = actual
        .overview
        .indicators
        .iter()
        .find(|item| {
            item.cause
                == EvaluationCause::Indicator {
                    indicator: Indicator::HeartRate,
                }
        })
        .ok_or("Pulse overview missing")?;
    assert_eq!(pulse.input_record_ids, pulse_ids);
    assert_eq!(
        pulse.latest_value,
        Some(RecordValue::HeartRate { bpm: 110.0 })
    );
    assert_eq!(pulse.baseline, actual.pulse.baseline_bpm);
    let symptom = actual
        .overview
        .symptoms
        .first()
        .ok_or("Symptom overview missing")?;
    assert_eq!(
        symptom.cause,
        EvaluationCause::Symptom {
            body_zone: BodyZone::LeftArm
        }
    );
    assert_eq!(symptom.input_record_ids, symptom_ids);
    assert_eq!(symptom.status, Status::Change);
    Ok(())
}

#[test]
fn overview_preserves_typed_values_with_their_own_evidence_at_equal_times()
-> Result<(), Box<dyn Error>> {
    let dir = tempfile::tempdir()?;
    let mut store = Store::open(&dir.path().join("pulsys.sqlite3"))?;
    let previous = log_fixture(
        &mut store,
        Indicator::BodyTemperature,
        json!({"celsius": 36.8}),
        0,
    )?;
    let current = log_fixture(
        &mut store,
        Indicator::BodyTemperature,
        json!({"celsius": 36.9}),
        0,
    )?;
    let radiation = log_fixture(
        &mut store,
        Indicator::SpaceRadiation,
        json!({"usv_h": 15.5}),
        0,
    )?;
    store.close()?;

    let mut app = open_store(
        dir.path(),
        APP_VERSION.into(),
        Box::new(|| Ok(Timestamp::from_millis(NOW_MS))),
    )?;
    let overview = pulsys_api::status::overview(&mut app)?;
    let temperature = overview
        .indicators
        .iter()
        .find(|item| {
            item.cause
                == EvaluationCause::Indicator {
                    indicator: Indicator::BodyTemperature,
                }
        })
        .ok_or("Temperature overview missing")?;
    assert_eq!(
        temperature.latest_value,
        Some(RecordValue::BodyTemperature { celsius: 36.9 })
    );
    assert_eq!(temperature.input_record_ids, [current, previous]);
    let context = overview
        .context
        .iter()
        .find(|item| item.indicator == Indicator::SpaceRadiation)
        .ok_or("Radiation context missing")?;
    assert_eq!(
        context.latest_value,
        Some(RecordValue::SpaceRadiation { usv_h: 15.5 })
    );
    assert_eq!(context.input_record_ids, [radiation]);
    assert_eq!(
        temperature.latest_measured_at_ms,
        context.latest_measured_at_ms
    );
    close_store(app)?;
    Ok(())
}

#[test]
fn diastolic_change_does_not_expose_a_systolic_reference() -> Result<(), Box<dyn Error>> {
    let dir = tempfile::tempdir()?;
    let mut store = Store::open(&dir.path().join("pulsys.sqlite3"))?;
    let mut evidence = Vec::new();
    for (minutes, diastolic) in [(-3, 70), (-2, 70), (-1, 70), (0, 82)] {
        evidence.push(log_fixture(
            &mut store,
            Indicator::BloodPressure,
            json!({"systolic": 120, "diastolic": diastolic}),
            minutes * MINUTE,
        )?);
    }
    evidence.reverse();
    store.close()?;

    let mut app = open_store(
        dir.path(),
        APP_VERSION.into(),
        Box::new(|| Ok(Timestamp::from_millis(NOW_MS))),
    )?;
    let overview = zone_status(&mut app)?.overview;
    let pressure = overview
        .indicators
        .iter()
        .find(|item| {
            item.cause
                == EvaluationCause::Indicator {
                    indicator: Indicator::BloodPressure,
                }
        })
        .ok_or("Blood pressure overview missing")?;
    assert_eq!(pressure.rule_id, "blood_pressure.personal_change");
    assert_eq!(pressure.status, Status::Change);
    assert_eq!(pressure.direction, Some(Direction::Up));
    assert_eq!(pressure.input_record_ids, evidence);
    assert_eq!(
        pressure.latest_value,
        Some(RecordValue::BloodPressure {
            systolic_mm_hg: 120.0,
            diastolic_mm_hg: 82.0,
        })
    );
    assert_eq!(pressure.baseline, None);
    close_store(app)?;
    Ok(())
}

#[test]
fn store_emptiness_includes_symptoms_and_non_pulse_records() -> Result<(), Box<dyn Error>> {
    for (indicator, value) in [
        (Indicator::Symptom, json!({"body_zone": "head", "score": 3})),
        (Indicator::BodyTemperature, json!({"celsius": 36.8})),
    ] {
        let dir = tempfile::tempdir()?;
        let mut app = open_store(
            dir.path(),
            APP_VERSION.into(),
            Box::new(|| Ok(Timestamp::from_millis(NOW_MS))),
        )?;
        assert!(zone_status(&mut app)?.is_store_empty);
        close_store(app)?;
        let mut store = Store::open(&dir.path().join("pulsys.sqlite3"))?;
        log_fixture(&mut store, indicator, value, 0)?;
        store.close()?;
        app = open_store(
            dir.path(),
            APP_VERSION.into(),
            Box::new(|| Ok(Timestamp::from_millis(NOW_MS))),
        )?;
        assert!(!zone_status(&mut app)?.is_store_empty);
        assert!(
            pulsys_api::effective_pulse_history(&app, pulsys_api::HistoryQuery::default())?
                .is_empty()
        );
        close_store(app)?;
    }
    Ok(())
}
