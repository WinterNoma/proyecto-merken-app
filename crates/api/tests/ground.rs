use pulsys_api::{
    ApiError, App, HistoryQuery, Observation, PulseInput, PulsePoint, PulseReceipt, RecordSource,
    SaveOutcome, TelemetryMetric, Timestamp, close_store, confirm_pulse,
    crew::local_profile,
    demo::{Scenario, load_scenario},
    effective_pulse_history,
    ground::{
        CrewKey, GroundSnapshot, ImportTarget, TelemetryQuery, cached_snapshot, confirm_import,
        list_astronauts, list_telemetry, prepare_import, refresh_snapshot, verify_telemetry,
    },
    open_store, prepare_pulse,
    status::overview,
};
use std::{
    error::Error,
    path::Path,
    sync::{
        Arc,
        atomic::{AtomicI64, Ordering},
    },
};

const START_MS: i64 = 1_800_000_000_000;
const REFRESH_INTERVAL_MS: i64 = 10_000;
const AVERY_ID: i64 = 11;
const KAI_ID: i64 = 12;
type TestResult<T = ()> = Result<T, Box<dyn Error>>;

struct TestClock(Arc<AtomicI64>);

impl TestClock {
    fn new() -> Self {
        Self(Arc::new(AtomicI64::new(START_MS)))
    }

    fn set_elapsed_ms(&self, elapsed_ms: i64) {
        self.0.store(START_MS + elapsed_ms, Ordering::Relaxed);
    }

    fn open(&self, path: &Path) -> Result<App, ApiError> {
        let now = Arc::clone(&self.0);
        open_store(
            path,
            "0.1.0".into(),
            Box::new(move || Ok(Timestamp::from_millis(now.load(Ordering::Relaxed)))),
        )
    }
}

fn member(snapshot: &GroundSnapshot, member_id: i64) -> CrewKey {
    CrewKey {
        snapshot_id: snapshot.snapshot_id.clone(),
        member_id,
    }
}

fn pulse_query(snapshot: &GroundSnapshot, member_id: i64) -> TelemetryQuery {
    TelemetryQuery {
        member: member(snapshot, member_id),
        metric: Some(TelemetryMetric::HeartRate),
        from: None,
        to: None,
        limit: 20,
    }
}

fn assert_rejected<T>(result: Result<T, ApiError>, code: &str, field: &str) -> TestResult {
    let error = result
        .err()
        .ok_or("Expected API operation to be rejected")?;
    assert_eq!(error.code, code);
    assert_eq!(error.field.as_deref(), Some(field));
    Ok(())
}

fn journal(app: &App) -> Result<Vec<PulsePoint>, ApiError> {
    effective_pulse_history(app, HistoryQuery::default())
}

#[test]
fn refresh_respects_the_clock_and_preserves_selected_history_after_reopen() -> TestResult {
    let dir = tempfile::tempdir()?;
    let clock = TestClock::new();
    let mut app = clock.open(dir.path())?;
    assert!(cached_snapshot(&app)?.is_none());
    let initial = refresh_snapshot(&mut app, None)?;
    assert!(initial.stored > 0);

    clock.set_elapsed_ms(REFRESH_INTERVAL_MS - 1);
    let early = refresh_snapshot(&mut app, Some(initial.snapshot_id))?;
    assert_eq!(early.members, initial.members);
    assert_eq!(early.stored, 0);
    assert_eq!(early.skipped, initial.stored);
    close_store(app)?;

    let mut app = clock.open(dir.path())?;
    let mut competing = clock.open(dir.path())?;
    assert_eq!(cached_snapshot(&app)?, Some(early.clone()));
    clock.set_elapsed_ms(REFRESH_INTERVAL_MS);
    let current = refresh_snapshot(&mut app, Some(early.snapshot_id.clone()))?;
    assert!(current.stored > 0);
    assert_rejected(
        refresh_snapshot(&mut competing, Some(early.snapshot_id.clone())),
        "action_expired",
        "snapshot",
    )?;
    assert_rejected(
        list_telemetry(&app, pulse_query(&early, AVERY_ID)),
        "action_expired",
        "snapshot",
    )?;
    assert_eq!(cached_snapshot(&competing)?, Some(current.clone()));
    assert_selected_history(&app, &current)?;

    clock.set_elapsed_ms(REFRESH_INTERVAL_MS + 1);
    let immediate = refresh_snapshot(&mut app, Some(current.snapshot_id))?;
    assert_eq!(immediate.members, current.members);
    assert_eq!(immediate.stored, 0);
    assert_selected_history(&app, &immediate)?;
    assert!(journal(&app)?.is_empty());
    assert!(local_profile(&app)?.identity.is_none());
    assert_idle_sync(&mut app)?;
    Ok(())
}

fn assert_selected_history(app: &App, snapshot: &GroundSnapshot) -> TestResult {
    let query = pulse_query(snapshot, AVERY_ID);
    let first_at = Timestamp::from_millis(START_MS);
    let next_at = Timestamp::from_millis(START_MS + REFRESH_INTERVAL_MS);
    let history = |query| -> TestResult<Vec<_>> {
        Ok(list_telemetry(app, query)?
            .into_iter()
            .map(|point| (point.observed_at, point.reading))
            .collect())
    };
    assert_eq!(
        history(query.clone())?,
        [
            (next_at, Observation::HeartRate { bpm: 76.0 }),
            (first_at, Observation::HeartRate { bpm: 72.0 })
        ],
    );
    assert_eq!(
        history(TelemetryQuery {
            from: Some(first_at),
            to: Some(first_at),
            ..query.clone()
        })?,
        [(first_at, Observation::HeartRate { bpm: 72.0 })],
    );
    assert_eq!(
        history(TelemetryQuery { limit: 1, ..query })?,
        [(next_at, Observation::HeartRate { bpm: 76.0 })],
    );
    assert_eq!(
        history(pulse_query(snapshot, KAI_ID))?,
        [
            (next_at, Observation::HeartRate { bpm: 84.0 }),
            (first_at, Observation::HeartRate { bpm: 89.0 })
        ],
    );
    let verification = verify_telemetry(app, member(snapshot, AVERY_ID))?;
    assert!(verification.ok);
    assert!(verification.checked >= 2);
    Ok(())
}

#[test]
fn explicit_import_changes_journal_identity_and_replays_the_receipt_after_reopen() -> TestResult {
    let dir = tempfile::tempdir()?;
    let clock = TestClock::new();
    let mut app = clock.open(dir.path())?;
    let snapshot = refresh_snapshot(&mut app, None)?;
    let feed_rows = confirm_feed_import(&mut app, &snapshot)?;

    let nova = list_astronauts()?
        .into_iter()
        .find(|row| row.display_name == "Demo Nova")
        .ok_or("Demo Nova missing")?;
    let archive = ImportTarget::Archive(nova.astronaut_id.clone());
    let preview = prepare_import(&app, archive.clone())?;
    assert_eq!(preview.name, nova.display_name);
    assert!(preview.replaces_demo);
    assert!(preview.from < preview.to && preview.to < snapshot.received_at);
    assert_eq!(journal(&app)?, feed_rows);

    clock.set_elapsed_ms(60_000);
    let receipt = confirm_import(&mut app, archive.clone(), preview.approval.clone())?;
    assert_eq!(receipt.name, nova.display_name);
    assert_eq!(
        (receipt.imported, receipt.excluded),
        (preview.accepted, preview.excluded)
    );
    let archive_rows = assert_imported_journal(
        &app,
        &nova.astronaut_id,
        &nova.display_name,
        RecordSource::SimulationArchive,
        &[74.0, 82.0, 77.0],
    )?;
    assert_eq!(
        archive_rows.first().map(|point| point.measured_at_ms),
        Some(preview.to.millis())
    );
    close_store(app)?;

    clock.set_elapsed_ms(120_000);
    let mut reopened = clock.open(dir.path())?;
    assert_eq!(
        confirm_import(&mut reopened, archive.clone(), preview.approval)?,
        receipt
    );
    assert_eq!(journal(&reopened)?, archive_rows);
    let next = prepare_import(&reopened, archive.clone())?;
    confirm_import(&mut reopened, archive, next.approval)?;
    for row in journal(&reopened)? {
        assert!(
            archive_rows
                .iter()
                .all(|prior| prior.record_id != row.record_id)
        );
    }
    assert_eq!(cached_snapshot(&reopened)?, Some(snapshot));
    assert_idle_sync(&mut reopened)?;
    Ok(())
}

fn confirm_feed_import(app: &mut App, snapshot: &GroundSnapshot) -> TestResult<Vec<PulsePoint>> {
    let feed = ImportTarget::Feed(member(snapshot, AVERY_ID));
    let preview = prepare_import(app, feed.clone())?;
    assert_eq!(preview.name, "Demo Avery");
    assert!(!preview.replaces_demo);
    assert!(preview.accepted > 0 && preview.excluded > 0);
    assert_eq!(
        (preview.from, preview.to),
        (snapshot.received_at, snapshot.received_at)
    );
    assert!(local_profile(app)?.identity.is_none());
    assert!(journal(app)?.is_empty());
    assert_idle_sync(app)?;

    let receipt = confirm_import(app, feed, preview.approval)?;
    assert_eq!(
        (receipt.name, receipt.imported, receipt.excluded),
        (preview.name, preview.accepted, preview.excluded)
    );
    assert_idle_sync(app)?;
    assert_imported_journal(
        app,
        "fixture:ground:11",
        "Demo Avery",
        RecordSource::SimulatedFeed,
        &[72.0],
    )
}

fn assert_imported_journal(
    app: &App,
    astronaut_id: &str,
    display_name: &str,
    source: RecordSource,
    bpm: &[f64],
) -> TestResult<Vec<PulsePoint>> {
    let profile = local_profile(app)?;
    assert!(profile.is_demo);
    let identity = profile.identity.ok_or("Imported identity missing")?;
    assert_eq!(identity.astronaut_id.as_deref(), Some(astronaut_id));
    assert_eq!(
        identity.display_name,
        Some(format!("SIMULATION {display_name}"))
    );
    let points = journal(app)?;
    assert_eq!(
        points.iter().map(|point| point.bpm).collect::<Vec<_>>(),
        bpm
    );
    assert!(
        points
            .iter()
            .all(|point| point.is_demo && point.source == source)
    );
    Ok(points)
}

fn assert_idle_sync(app: &mut App) -> TestResult {
    let health = overview(app)?;
    assert_eq!((health.pending, health.failed), (0, 0));
    assert_eq!(
        (health.last_push_at_ms, health.last_pull_at_ms),
        (None, None)
    );
    Ok(())
}

#[test]
fn approval_expires_when_the_selected_member_or_snapshot_changes() -> TestResult {
    let dir = tempfile::tempdir()?;
    let clock = TestClock::new();
    let mut app = clock.open(dir.path())?;
    let snapshot = refresh_snapshot(&mut app, None)?;
    let avery = ImportTarget::Feed(member(&snapshot, AVERY_ID));
    let kai = ImportTarget::Feed(member(&snapshot, KAI_ID));
    let approval = prepare_import(&app, avery.clone())?.approval;
    assert_rejected(
        confirm_import(&mut app, kai, approval.clone()),
        "action_expired",
        "snapshot",
    )?;

    clock.set_elapsed_ms(REFRESH_INTERVAL_MS + 1);
    let refreshed = refresh_snapshot(&mut app, Some(snapshot.snapshot_id))?;
    assert_rejected(
        confirm_import(&mut app, avery, approval.clone()),
        "action_expired",
        "snapshot",
    )?;
    let avery = ImportTarget::Feed(member(&refreshed, AVERY_ID));
    assert_rejected(
        confirm_import(&mut app, avery, approval),
        "action_expired",
        "snapshot",
    )?;

    let mut archive = list_astronauts()?.into_iter();
    let first = archive.next().ok_or("First archive member missing")?;
    let second = archive.next().ok_or("Second archive member missing")?;
    let approval = prepare_import(&app, ImportTarget::Archive(first.astronaut_id))?.approval;
    assert_rejected(
        confirm_import(
            &mut app,
            ImportTarget::Archive(second.astronaut_id),
            approval,
        ),
        "action_expired",
        "snapshot",
    )?;
    assert!(journal(&app)?.is_empty());
    assert!(local_profile(&app)?.identity.is_none());
    Ok(())
}

#[test]
fn approval_cannot_overwrite_a_replaced_or_corrected_demo() -> TestResult {
    let dir = tempfile::tempdir()?;
    let clock = TestClock::new();
    let mut app = clock.open(dir.path())?;
    let snapshot = refresh_snapshot(&mut app, None)?;
    let target = ImportTarget::Feed(member(&snapshot, AVERY_ID));
    let approval = prepare_import(&app, target.clone())?.approval;

    load_scenario(&mut app, Scenario::Routine)?;
    let profile = local_profile(&app)?;
    let loaded = journal(&app)?;
    assert_rejected(
        confirm_import(&mut app, target.clone(), approval),
        "action_expired",
        "snapshot",
    )?;
    assert_eq!(journal(&app)?, loaded);
    assert_eq!(local_profile(&app)?, profile);

    let preview = prepare_import(&app, target.clone())?;
    assert!(preview.replaces_demo);
    let original = loaded
        .first()
        .ok_or("Expected a pulse in the routine demo")?;
    let correction = record_pulse(&mut app, 75.0, Some(original.record_id.clone()))?;
    assert_eq!(
        correction.replaces.as_deref(),
        Some(original.record_id.as_str())
    );
    let corrected = journal(&app)?;
    assert_ne!(corrected, loaded);
    assert_rejected(
        confirm_import(&mut app, target, preview.approval),
        "action_expired",
        "snapshot",
    )?;
    assert_eq!(journal(&app)?, corrected);
    assert_eq!(local_profile(&app)?, profile);
    assert_idle_sync(&mut app)?;
    Ok(())
}

fn record_pulse(app: &mut App, bpm: f64, replaces: Option<String>) -> TestResult<PulseReceipt> {
    let prepared = prepare_pulse(
        app,
        PulseInput {
            key: "00000000-0000-4000-8000-000000000001".into(),
            bpm,
            measured_at_ms: None,
            note: None,
            replaces,
        },
    )?;
    match confirm_pulse(app, prepared)? {
        SaveOutcome::Saved(receipt) => Ok(receipt),
        SaveOutcome::NeedsConfirmation(_) => Err("Expected a saved pulse".into()),
    }
}

#[test]
fn journal_data_from_another_session_blocks_import_but_keeps_ground_history() -> TestResult {
    let dir = tempfile::tempdir()?;
    let clock = TestClock::new();
    let mut app = clock.open(dir.path())?;
    let snapshot = refresh_snapshot(&mut app, None)?;
    let target = ImportTarget::Feed(member(&snapshot, AVERY_ID));
    let approval = prepare_import(&app, target.clone())?.approval;

    let mut competing = clock.open(dir.path())?;
    let saved = record_pulse(&mut competing, 78.0, None)?;
    let before = overview(&mut competing)?;
    assert!(before.pending > 0);
    assert!(!before.is_demo && !before.can_load_demo);
    assert_rejected(
        confirm_import(&mut app, target.clone(), approval),
        "real_data_present",
        "astronaut_id",
    )?;
    assert_rejected(
        prepare_import(&app, target),
        "real_data_present",
        "astronaut_id",
    )?;
    assert_eq!(overview(&mut app)?, before);
    let rows = journal(&app)?;
    let [row] = rows.as_slice() else {
        return Err("Expected exactly one local pulse".into());
    };
    assert_eq!(row.record_id, saved.record_id);
    assert_eq!(row.source, RecordSource::Form);
    assert!(!row.is_demo);
    assert_eq!(
        list_telemetry(&app, pulse_query(&snapshot, AVERY_ID))?.len(),
        1
    );
    Ok(())
}
