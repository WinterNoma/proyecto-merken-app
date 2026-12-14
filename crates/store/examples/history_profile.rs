#[path = "history_profile/fixture.rs"]
mod fixture;

use fixture::{APP_VERSION, FIXED_NOW_MS, Journal};
use pulsys_core::{
    catalog::{BodyZone, Indicator},
    time::Timestamp,
};
use pulsys_store::{
    Store,
    api::StatusResponse,
    pulse::PulsePoint,
    reading::{RecordPoint, RecordQuery, RecordValue},
    version_sqlite,
};
use std::{
    error::Error,
    fmt::Debug,
    fs, io,
    time::{Duration, Instant},
};

type ProfileResult<T> = Result<T, Box<dyn Error>>;

const HOUR_MS: i64 = 3_600_000;
const WINDOW_END_MS: i64 = FIXED_NOW_MS - HOUR_MS;
const WINDOW_START_MS: i64 = WINDOW_END_MS - 24 * HOUR_MS;
const WARMUP_RUNS: usize = 3;
const MEASURED_RUNS: usize = 51;

fn main() -> ProfileResult<()> {
    let build = if cfg!(debug_assertions) {
        "debug"
    } else {
        "release"
    };
    println!(
        "platform={}-{} sqlite={} build={build} warmups={WARMUP_RUNS} samples={MEASURED_RUNS} percentile=nearest_rank",
        std::env::consts::OS,
        std::env::consts::ARCH,
        version_sqlite()?,
    );
    println!("filtered_window_utc_ms=[{WINDOW_START_MS},{WINDOW_END_MS}] inclusive");
    for roots in [1_000, 30_000] {
        profile_journal(roots)?;
    }
    Ok(())
}

fn profile_journal(roots: u32) -> ProfileResult<()> {
    let sandbox = tempfile::tempdir()?;
    let path = sandbox.path().join("history.sqlite3");
    let journal = Journal::new(roots)?;
    let mut store = Store::open(&path)?;
    journal.seed(&mut store)?;
    store.close()?;
    println!(
        "\nroots={roots} stored_rows={} corrections={} seeded_db_bytes={}",
        journal.len(),
        journal.len() - usize::try_from(roots)?,
        fs::metadata(&path)?.len(),
    );

    let mut store = Store::open(&path)?;
    profile_record_history(&store, &journal)?;
    profile_pulse_history(&store, &journal)?;
    profile_overview_store(&mut store, &journal)?;
    store.close()?;
    sandbox.close()?;
    Ok(())
}

fn profile_record_history(store: &Store, journal: &Journal) -> ProfileResult<()> {
    let pressure = RecordQuery {
        indicator: Indicator::BloodPressure,
        body_zone: None,
        from_ms: None,
        to_ms: None,
        limit: None,
        include_superseded: false,
    };
    let full = RecordQuery {
        limit: Some(2_000),
        ..pressure.clone()
    };
    let versions = RecordQuery {
        include_superseded: true,
        ..full.clone()
    };
    let window = RecordQuery {
        from_ms: Some(WINDOW_START_MS),
        to_ms: Some(WINDOW_END_MS),
        ..versions.clone()
    };
    let symptoms = RecordQuery {
        indicator: Indicator::Symptom,
        body_zone: Some(BodyZone::Head),
        include_superseded: false,
        ..window.clone()
    };
    for (name, query) in [
        ("pressure_effective_default_100", pressure),
        ("pressure_effective_limit_2000", full),
        ("pressure_versions_limit_2000", versions),
        ("pressure_versions_24h_limit_2000", window),
        ("symptom_head_effective_24h_limit_2000", symptoms),
    ] {
        let expected = journal.history(&query);
        let superseded = expected.iter().filter(|point| !point.effective).count();
        measure(
            name,
            || Ok(store.record_history(query.clone())?),
            |actual| check_rows(actual, &expected),
            (expected.len(), superseded),
        )?;
    }
    Ok(())
}

fn profile_pulse_history(store: &Store, journal: &Journal) -> ProfileResult<()> {
    for (name, limit, from_ms, to_ms) in [
        ("pulse_effective_latest_1", 1, None, None),
        ("pulse_effective_limit_50", 50, None, None),
        ("pulse_effective_limit_2000", 2_000, None, None),
        (
            "pulse_effective_24h_limit_2000",
            2_000,
            Some(WINDOW_START_MS),
            Some(WINDOW_END_MS),
        ),
    ] {
        let expected = journal.history(&RecordQuery {
            indicator: Indicator::HeartRate,
            body_zone: None,
            from_ms,
            to_ms,
            limit: Some(limit),
            include_superseded: false,
        });
        let expected = expected
            .into_iter()
            .map(pulse_point)
            .collect::<ProfileResult<Vec<_>>>()?;
        measure(
            name,
            || {
                Ok(store.effective_pulse_history(
                    from_ms.map(Timestamp::from_millis),
                    to_ms.map(Timestamp::from_millis),
                    Some(limit),
                )?)
            },
            |actual| check_rows(actual, &expected),
            (expected.len(), 0),
        )?;
    }
    Ok(())
}

fn pulse_point(point: RecordPoint) -> ProfileResult<PulsePoint> {
    let RecordValue::HeartRate { bpm } = point.value else {
        return Err(io::Error::other("Expected a synthetic pulse reading").into());
    };
    Ok(PulsePoint {
        record_id: point.record_id,
        root_id: point.root_id,
        replaces: point.replaces,
        bpm,
        unit: Indicator::HeartRate.unit().into(),
        source: point.source,
        note: point.note,
        measured_at_ms: point.measured_at_ms,
        logged_at_ms: point.logged_at_ms,
        is_demo: point.is_demo,
    })
}

fn profile_overview_store(store: &mut Store, journal: &Journal) -> ProfileResult<()> {
    let now = Timestamp::from_millis(FIXED_NOW_MS);
    let expected = journal.latest_by_series()?;
    let initial = store.status(now, APP_VERSION)?;
    check_overview(&initial, &expected)?;
    println!(
        "overview_store output includes {} indicator and {} symptom evaluations",
        initial.indicators.len(),
        initial.symptoms.len()
    );
    measure(
        "overview_store_status",
        || Ok(store.status(now, APP_VERSION)?),
        |actual| check_overview(actual, &expected),
        (initial.indicators.len() + initial.symptoms.len(), 0),
    )
}

fn check_overview(
    status: &StatusResponse,
    expected: &[(Indicator, Option<BodyZone>, RecordPoint)],
) -> ProfileResult<()> {
    if status.is_store_empty || status.is_demo || !status.alerts.is_empty() {
        return Err(io::Error::other("Overview differs from the synthetic journal").into());
    }
    for (indicator, zone, latest) in expected {
        let evaluation = status
            .indicators
            .iter()
            .chain(&status.symptoms)
            .find(|item| item.indicator == indicator.as_str() && item.body_zone == *zone)
            .ok_or_else(|| {
                io::Error::other(format!("Missing {indicator:?}/{zone:?} evaluation"))
            })?;
        if evaluation.input_record_ids.first() != Some(&latest.record_id)
            || evaluation.latest_measured_at != Some(Timestamp::from_millis(latest.measured_at_ms))
            || evaluation.latest_value != Some(latest.value.measurement()?.to_value())
        {
            return Err(io::Error::other(format!(
                "Stale overview evidence for {indicator:?}/{zone:?}"
            ))
            .into());
        }
    }
    Ok(())
}

fn measure<T>(
    name: &str,
    mut query: impl FnMut() -> ProfileResult<T>,
    verify: impl Fn(&T) -> ProfileResult<()>,
    (returned, superseded): (usize, usize),
) -> ProfileResult<()> {
    let mut durations = Vec::with_capacity(MEASURED_RUNS);
    for run in 0..WARMUP_RUNS + MEASURED_RUNS {
        let start = Instant::now();
        let result = query()?;
        let elapsed = start.elapsed();
        verify(&result).map_err(|error| io::Error::other(format!("{name}: {error}")))?;
        if run >= WARMUP_RUNS {
            durations.push(elapsed);
        }
    }
    durations.sort_unstable();
    let p50_ms = percentile_ms(&durations, 50)?;
    let p95_ms = percentile_ms(&durations, 95)?;
    println!(
        "{name:<39} returned={returned:>4} superseded={superseded:>3} p50_ms={p50_ms:>8.3} p95_ms={p95_ms:>8.3}"
    );
    Ok(())
}

fn percentile_ms(sorted: &[Duration], percentage: usize) -> ProfileResult<f64> {
    let rank = (sorted.len() * percentage).div_ceil(100);
    let duration = sorted
        .get(rank.saturating_sub(1))
        .ok_or_else(|| io::Error::other("Missing percentile sample"))?;
    Ok(duration.as_secs_f64() * 1_000.0)
}

fn check_rows<T: Debug + PartialEq>(actual: &[T], expected: &[T]) -> ProfileResult<()> {
    if actual.len() != expected.len() {
        return Err(io::Error::other(format!(
            "Expected {} rows, got {}",
            expected.len(),
            actual.len()
        ))
        .into());
    }
    if let Some((index, (actual, expected))) = actual
        .iter()
        .zip(expected)
        .enumerate()
        .find(|(_, (actual, expected))| actual != expected)
    {
        return Err(io::Error::other(format!(
            "Unexpected row {index}, expected {expected:?}, got {actual:?}"
        ))
        .into());
    }
    Ok(())
}
