use super::*;
use pulsys_core::observation::CrewSample;

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn sample(bpm: f64) -> Vec<CrewSample> {
    vec![CrewSample {
        id: 11,
        name: "Demo Avery".into(),
        linked: false,
        assessment: None,
        readings: vec![Observation::HeartRate { bpm }],
        excluded: 0,
    }]
}

fn time(offset: i64) -> Timestamp {
    Timestamp::from_millis(1_800_000_000_000 + offset)
}

fn key(snapshot: &GroundSnapshot) -> CrewKey {
    CrewKey {
        snapshot_id: snapshot.snapshot_id.clone(),
        member_id: 11,
    }
}

#[test]
fn failed_snapshot_write_rolls_back_the_reading_and_head_together() -> TestResult {
    let mut store = Store::open_in_memory()?;
    let first = store.replace_fixture(None, sample(70.), time(0), "demo")?;
    let before = store.verify_fixture(&key(&first))?;
    store.conn.execute_batch(
        "CREATE TEMP TRIGGER fail_snapshot BEFORE UPDATE ON sync_state
         WHEN NEW.key = 'ground.fixture.v1' BEGIN SELECT RAISE(ABORT, 'test'); END;",
    )?;
    let update = store.replace_fixture(Some(&first.snapshot_id), sample(72.), time(10_000), "demo");
    assert_eq!(
        update.err().ok_or("write unexpectedly succeeded")?.code,
        "storage_error"
    );
    assert_eq!(store.cached_snapshot()?.as_ref(), Some(&first));
    assert_eq!(store.verify_fixture(&key(&first))?, before);
    Ok(())
}

#[test]
fn malformed_cache_can_be_refreshed_without_erasing_telemetry_or_importing_it() -> TestResult {
    let mut store = Store::open_in_memory()?;
    let first = store.replace_fixture(None, sample(71.), time(0), "demo")?;
    let mut prior = None;
    for value in ["broken".into(), "X".repeat(256 * 1024 + 1)] {
        store.conn.execute(
            "UPDATE sync_state SET value=?1 WHERE key=?2",
            rusqlite::params![value, SNAPSHOT],
        )?;
        assert!(store.cached_snapshot().is_err());
        assert!(store.verify_fixture(&key(&first)).is_err());
        assert!(store.next_fixture_frame(time(10_000))?);
        let current = store.replace_fixture(prior.as_deref(), sample(72.), time(10_000), "demo")?;
        let check = store.verify_fixture(&key(&current))?;
        assert!(check.ok);
        assert_eq!(check.checked, 2);
        prior = Some(current.snapshot_id);
        assert!(store.get_profile()?.profile.is_none());
    }
    Ok(())
}

#[test]
fn broken_chain_between_preview_and_confirmation_cannot_replace_the_active_demo() -> TestResult {
    let mut store = Store::open_in_memory()?;
    store.load_scenario(crate::Scenario::Routine, time(0), "demo")?;
    let before = store.get_profile()?.profile;
    let snapshot = store.replace_fixture(None, sample(73.), time(0), "demo")?;
    let input = || ImportInput::Feed(key(&snapshot));
    let proposal = store.preview_simulation(input(), time(0))?;
    assert_eq!(proposal.accepted, 1);
    store
        .conn
        .execute_batch("DROP TRIGGER telemetry_readings_no_update")?;
    store.conn.execute(
        "UPDATE telemetry_readings SET value_json='{\"bpm\":155.0}' WHERE astronaut_key='fixture:ground:11'",[]
    )?;
    let result = store.confirm_simulation(input(), proposal.approval, time(10_000));
    assert_eq!(
        result.err().ok_or("unverified feed imported")?.code,
        "integrity_error"
    );
    assert_eq!(store.get_profile()?.profile, before);
    assert!(store.pending_outbox(10)?.is_empty());
    Ok(())
}

#[test]
fn receipt_damage_requires_new_consent_and_allows_a_new_import() -> TestResult {
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("simulation.sqlite3");
    let mut store = Store::open(&path)?;
    let snapshot = store.replace_fixture(None, sample(73.), time(0), "demo")?;
    let input = || ImportInput::Feed(key(&snapshot));
    let first = store.preview_simulation(input(), time(0))?;
    store.confirm_simulation(input(), first.approval.clone(), time(0))?;
    let prior = store.get_profile()?.profile;
    store.conn.execute(
        "UPDATE sync_state SET value='broken' WHERE key='ground.import.v1'",
        [],
    )?;
    store.close()?;
    let mut reopened = Store::open(&path)?;
    assert!(reopened.last_simulation_import(None).is_err());
    assert!(
        reopened
            .confirm_simulation(input(), first.approval, time(1000))
            .is_err()
    );
    assert_eq!(reopened.get_profile()?.profile, prior);
    let next = reopened.preview_simulation(input(), time(2000))?;
    assert!(next.replaces_demo);
    let receipt = reopened.confirm_simulation(input(), next.approval.clone(), time(3000))?;
    assert_eq!(
        reopened.last_simulation_import(Some(&next.approval.token))?,
        Some(receipt)
    );
    reopened.clear_demo()?;
    assert_eq!(reopened.last_simulation_import(None)?, None);
    Ok(())
}

#[test]
fn a_missing_series_and_its_head_cannot_pass_verification() -> TestResult {
    let mut store = Store::open_in_memory()?;
    store.load_scenario(crate::Scenario::Routine, time(0), "demo")?;
    let mut members = sample(72.);
    members
        .first_mut()
        .ok_or("missing fixture")?
        .readings
        .push(Observation::Glucose { mg_dl: 95. });
    let snapshot = store.replace_fixture(None, members.clone(), time(0), "demo")?;
    let before = store.get_profile()?.profile;
    store.conn.execute_batch(
        "DROP TRIGGER telemetry_readings_no_delete;
         DROP TRIGGER telemetry_heads_no_delete;
         DELETE FROM telemetry_readings WHERE indicator='heart_rate';
         DELETE FROM telemetry_heads WHERE indicator='heart_rate';",
    )?;
    assert!(!store.verify_fixture(&key(&snapshot))?.ok);
    assert!(
        store
            .preview_simulation(ImportInput::Feed(key(&snapshot)), time(0))
            .is_err()
    );
    assert!(
        store
            .replace_fixture(Some(&snapshot.snapshot_id), members, time(15_000), "demo")
            .is_err()
    );
    assert_eq!(store.get_profile()?.profile, before);
    Ok(())
}
