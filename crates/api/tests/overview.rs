use pulsys_api::{
    App, Escalation, EventKind, SourceKind, Status, Timestamp, close_store,
    crew::local_profile,
    demo::{Scenario, clear, load_scenario},
    open_store,
    status::{EvaluationCause, HealthOverview, overview},
    zone_status,
};
use pulsys_core::{RULES_VERSION, VERSION, rules::EVENT_ALARM_ID};
use pulsys_store::{Store, api::RaiseEventInput};
use std::{error::Error, path::Path};

const NOW_MS: i64 = 1_800_000_000_000;
const APP_VERSION: &str = "0.1.0";

fn open_fixture(path: &Path) -> Result<App, Box<dyn Error>> {
    Ok(open_store(
        path,
        APP_VERSION.into(),
        Box::new(|| Ok(Timestamp::from_millis(NOW_MS))),
    )?)
}

#[test]
fn demo_scenarios_replace_the_snapshot_and_leave_no_outbox() -> Result<(), Box<dyn Error>> {
    let dir = tempfile::tempdir()?;
    let mut app = open_fixture(dir.path())?;
    let empty = overview(&mut app)?;
    assert!(!empty.is_demo);
    assert!(empty.can_load_demo);
    assert!(empty.profile.identity.is_none());
    assert_eq!(empty.status, Status::NotEvaluated);
    assert_eq!(empty.indicators.len(), 7);
    assert_eq!(empty.context.len(), 3);
    assert!(empty.context.iter().all(|item| item.latest_value.is_none()));

    for (scenario, status, escalation, alert_count) in [
        (Scenario::AlarmEvent, Status::Alarm, Escalation::Urgent, 1),
        (
            Scenario::PersistentChange,
            Status::Change,
            Escalation::FlagForGround,
            0,
        ),
        (
            Scenario::Routine,
            Status::NotEvaluated,
            Escalation::Continue,
            0,
        ),
    ] {
        load_scenario(&mut app, scenario)?;
        let snapshot = zone_status(&mut app)?;
        let current = snapshot.overview;
        assert!(snapshot.is_demo);
        assert!(current.is_demo && current.can_load_demo);
        assert_eq!((current.status, current.escalation), (status, escalation));
        assert_eq!(current.alerts.len(), alert_count);
        assert_eq!(current.indicators.len(), 7);
        assert_eq!(current.context.len(), 3);
        assert_eq!((current.pending, current.failed), (0, 0));
        assert_eq!(current.met.as_deref(), Some("T+12d 00:00:00"));
        assert_demo_profile(&current)?;
        assert_eq!(current.profile, local_profile(&app)?);
    }

    clear(&mut app)?;
    assert_eq!(overview(&mut app)?, empty);
    close_store(app)?;
    Ok(())
}

fn assert_demo_profile(overview: &HealthOverview) -> Result<(), Box<dyn Error>> {
    assert!(overview.profile.is_demo);
    assert_eq!(overview.profile.core_version, VERSION);
    assert_eq!(overview.profile.rules_version, RULES_VERSION);
    let identity = overview
        .profile
        .identity
        .as_ref()
        .ok_or("DEMO profile missing")?;
    assert_eq!(identity.astronaut_id.as_deref(), Some("demo-astronaut"));
    assert_eq!(identity.display_name.as_deref(), Some("DEMO Astronaut"));
    assert_eq!(identity.mission_name.as_deref(), Some("DEMO Mission"));
    assert_eq!(identity.profile_version, Some(1));
    Ok(())
}

#[test]
fn real_events_keep_their_own_alert_evidence_and_block_demo() -> Result<(), Box<dyn Error>> {
    let dir = tempfile::tempdir()?;
    let mut store = Store::open(&dir.path().join("pulsys.sqlite3"))?;
    let new = record_urgent(&mut store, NOW_MS - 1_000)?;
    let past = record_urgent(&mut store, NOW_MS - 2_000)?;
    let outbox = store.pending_outbox(10)?;
    let failed = outbox.first().ok_or("Event outbox entry missing")?;
    store.mark_failed(failed.outbox_id, "offline fixture", false)?;
    store.close()?;

    let mut app = open_fixture(dir.path())?;
    let current = overview(&mut app)?;
    assert!(!current.can_load_demo);
    assert!(!current.is_demo);
    assert_eq!((current.pending, current.failed), (3, 1));
    assert_eq!(
        (current.status, current.escalation),
        (Status::Alarm, Escalation::Urgent)
    );
    let cause = EvaluationCause::Event {
        kind: EventKind::NeedHelp,
    };
    assert_eq!(current.worst, [cause]);
    assert_alerts(&current, [(past, NOW_MS - 2_000), (new, NOW_MS - 1_000)]);

    let blocked = load_scenario(&mut app, Scenario::Routine)
        .err()
        .ok_or("Real data must block DEMO")?;
    assert_eq!(blocked.code, "real_data_present");
    assert_eq!(blocked.field.as_deref(), Some("scenario"));
    clear(&mut app)?;
    assert_eq!(overview(&mut app)?, current);
    close_store(app)?;
    Ok(())
}

fn record_urgent(store: &mut Store, occurred_at_ms: i64) -> Result<String, Box<dyn Error>> {
    let result = store.raise_event(
        RaiseEventInput {
            kind: EventKind::NeedHelp,
            message: None,
            body_zone: None,
            occurred_at: Some(Timestamp::from_millis(occurred_at_ms)),
        },
        Timestamp::from_millis(NOW_MS),
        APP_VERSION,
    )?;
    Ok(result.event.event_id)
}

fn assert_alerts(overview: &HealthOverview, expected: [(String, i64); 2]) {
    assert_eq!(overview.alerts.len(), expected.len());
    for (alert, (id, time)) in overview.alerts.iter().zip(expected) {
        assert_eq!(
            alert.cause,
            EvaluationCause::Event {
                kind: EventKind::NeedHelp
            }
        );
        assert_eq!(alert.status, Status::Alarm);
        assert_eq!(alert.source_kind, SourceKind::ApprovedProtocol);
        assert!(alert.source_ref.is_some());
        assert!(!alert.summary.is_empty());
        assert_eq!(alert.rule_id, EVENT_ALARM_ID);
        assert_eq!(alert.rule_version, RULES_VERSION);
        assert_eq!(alert.reason, None);
        assert_eq!(alert.evaluated_at_ms, NOW_MS);
        assert_eq!(alert.event_occurred_at_ms, Some(time));
        assert_eq!(alert.input_event_ids, [id]);
        assert!(alert.input_record_ids.is_empty());
        assert!(alert.latest_value.is_none());
    }
}
