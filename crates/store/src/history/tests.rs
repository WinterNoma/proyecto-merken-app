use super::*;

type TestResult = Result<(), Box<dyn std::error::Error>>;

fn query(indicator: Indicator) -> RecordQuery {
    RecordQuery {
        indicator,
        body_zone: None,
        from_ms: None,
        to_ms: None,
        limit: None,
        include_superseded: false,
    }
}

fn ids(points: &[RecordPoint]) -> Vec<&str> {
    points
        .iter()
        .map(|point| point.record_id.as_str())
        .collect()
}

#[test]
fn resolves_corrections_on_both_sides_of_an_inclusive_interval() -> TestResult {
    let store = Store::open_in_memory()?;
    store.conn.execute_batch(
        r#"INSERT INTO records(record_id, indicator, value_json, unit, measured_at, logged_at,
                               source, replaces, root_id, note, is_demo)
           VALUES
             ('root-later', 'mood', '{"score":5}', 'score_0_10', -100, 0, 'earth',
              NULL, 'root-later', NULL, 0),
             ('winner-later', 'mood', '{"score":8}', 'score_0_10', 100, 0, 'form',
              'root-later', 'stale-root', NULL, 0),
             ('root-earlier', 'mood', '{"score":3}', 'score_0_10', -100, 0, 'earth',
              NULL, 'root-earlier', NULL, 0),
             ('winner-earlier', 'mood', '{"score":6}', 'score_0_10', -200, 0, 'form',
              'root-earlier', 'stale-root', NULL, 0),
             ('independent', 'mood', '{"score":4}', 'score_0_10', -100, 1, 'text',
              NULL, 'independent', 'Fictional note', 0);"#,
    )?;

    let range = RecordQuery {
        from_ms: Some(-100),
        to_ms: Some(-100),
        ..query(Indicator::Mood)
    };
    let effective = store.record_history(range.clone())?;
    assert_eq!(ids(&effective), ["independent"]);
    let point = effective.first().ok_or("Expected independent reading")?;
    assert_eq!(point.value, RecordValue::Mood { score: 4 });
    assert_eq!(point.note.as_deref(), Some("Fictional note"));
    assert_eq!(point.source, RecordSource::Text);
    assert_eq!(point.measured_at_ms, -100);
    assert_eq!(point.logged_at_ms, 1);
    assert!(point.effective);

    let versions = store.record_history(RecordQuery {
        include_superseded: true,
        ..range
    })?;
    assert_eq!(
        ids(&versions),
        ["independent", "root-earlier", "root-later"]
    );
    assert_eq!(
        versions
            .iter()
            .map(|point| (point.effective, point.superseded_by.as_deref()))
            .collect::<Vec<_>>(),
        [
            (true, None),
            (false, Some("winner-earlier")),
            (false, Some("winner-later")),
        ]
    );
    Ok(())
}

#[test]
fn future_versions_are_identified_and_do_not_supersede_a_reading() -> TestResult {
    let store = Store::open_in_memory()?;
    store.conn.execute(
        r#"INSERT INTO records(record_id, indicator, value_json, unit, measured_at, logged_at,
                               received_at, source, replaces, root_id, is_demo)
           VALUES
             ('boundary', 'mood', '{"score":3}', 'score_0_10', ?1 + 1, 0, 1, 'earth',
              NULL, 'boundary', 0),
             ('future', 'mood', '{"score":5}', 'score_0_10', ?1 + 2, 1, NULL, 'form',
              'boundary', 'stale-root', 0)"#,
        [rules::FUTURE],
    )?;

    let effective = store.record_history(query(Indicator::Mood))?;
    assert_eq!(ids(&effective), ["boundary"]);
    assert!(
        !effective
            .first()
            .ok_or("Expected boundary")?
            .future_timestamp
    );
    let versions = store.record_history(RecordQuery {
        include_superseded: true,
        ..query(Indicator::Mood)
    })?;
    assert_eq!(ids(&versions), ["future", "boundary"]);
    let future = versions.first().ok_or("Expected a future point")?;
    assert_eq!(future.root_id, "boundary");
    assert_eq!(future.replaces.as_deref(), Some("boundary"));
    assert!(future.future_timestamp);
    assert!(!future.effective);
    assert_eq!(future.superseded_by, None);
    Ok(())
}

#[test]
fn symptom_filters_validate_the_catalog_and_keep_scopes_separate() -> TestResult {
    let store = Store::open_in_memory()?;
    store.conn.execute_batch(
        r#"INSERT INTO records(record_id, indicator, body_zone, value_json, unit, measured_at,
                               logged_at, source, replaces, root_id, is_demo)
           VALUES
             ('head', 'symptom', 'head', '{"body_zone":"head","score":2}',
              'score_0_10', 100, 100, 'form', NULL, 'head', 0),
             ('neck', 'symptom', 'neck', '{"body_zone":"neck","score":4}',
              'score_0_10', 200, 200, 'form', 'head', 'head', 0),
             ('wrong-zone', 'symptom', 'head', '{"body_zone":"neck","score":6}',
              'score_0_10', 300, 300, 'form', 'head', 'head', 0),
             ('demo', 'symptom', 'head', '{"body_zone":"head","score":3}',
              'score_0_10', 400, 400, 'form', 'head', 'head', 1),
             ('alien', 'mood', NULL, '{"score":5}', 'score_0_10', 500, 500,
              'form', 'head', 'head', 0);"#,
    )?;

    let head = store.record_history(RecordQuery {
        body_zone: Some(BodyZone::Head),
        ..query(Indicator::Symptom)
    })?;
    assert_eq!(ids(&head), ["demo", "head"]);
    let demo = head.first().ok_or("Expected DEMO point")?;
    assert!(demo.is_demo);
    assert_eq!(demo.root_id, "demo");
    assert_eq!(
        demo.value,
        RecordValue::Symptom {
            body_zone: BodyZone::Head,
            score: 3,
            description: None,
        }
    );
    let versions = store.record_history(RecordQuery {
        include_superseded: true,
        ..query(Indicator::Symptom)
    })?;
    assert_eq!(ids(&versions), ["demo", "neck", "head"]);
    assert_eq!(
        versions.get(1).ok_or("Expected neck point")?.root_id,
        "neck"
    );
    Ok(())
}

#[test]
fn reopen_resolves_an_ancestor_arriving_out_of_order() -> TestResult {
    let directory = tempfile::tempdir()?;
    let path = directory.path().join("history.sqlite3");
    {
        let store = Store::open(&path)?;
        store.conn.execute_batch(
            r#"INSERT INTO records(record_id, indicator, value_json, unit, measured_at, logged_at,
                                   source, replaces, root_id, seq, is_demo)
               VALUES
                 ('C', 'mood', '{"score":5}', 'score_0_10', 300, 300, 'earth', 'B', 'B', 3, 0),
                 ('A', 'mood', '{"score":1}', 'score_0_10', 100, 100, 'earth', NULL, 'A', 1, 0);"#,
        )?;
        let initial = store.record_history(query(Indicator::Mood))?;
        assert_eq!(ids(&initial), ["C", "A"]);
        assert_eq!(
            initial
                .first()
                .ok_or("Expected pending correction")?
                .root_id,
            "C"
        );
        store.conn.execute_batch(
            r#"INSERT INTO records(record_id, indicator, value_json, unit, measured_at, logged_at,
                                   source, replaces, root_id, seq, is_demo)
               VALUES ('B', 'mood', '{"score":3}', 'score_0_10', 200, 200, 'earth', 'A', 'A', 2, 0);"#,
        )?;
        store.close()?;
    }
    let store = Store::open(&path)?;
    let recovered = store.record_history(query(Indicator::Mood))?;
    assert_eq!(ids(&recovered), ["C"]);
    assert_eq!(
        recovered
            .first()
            .ok_or("Expected recovered correction")?
            .root_id,
        "A"
    );
    Ok(())
}

#[test]
fn query_rejects_unsupported_bounds_and_an_inapplicable_zone() -> TestResult {
    let store = Store::open_in_memory()?;
    for (input, field) in [
        (
            RecordQuery {
                from_ms: Some(i64::MIN),
                ..query(Indicator::Mood)
            },
            "from_ms",
        ),
        (
            RecordQuery {
                to_ms: Some(i64::MAX),
                ..query(Indicator::Mood)
            },
            "to_ms",
        ),
        (
            RecordQuery {
                from_ms: Some(2),
                to_ms: Some(1),
                ..query(Indicator::Mood)
            },
            "to_ms",
        ),
        (
            RecordQuery {
                body_zone: Some(BodyZone::Head),
                ..query(Indicator::Mood)
            },
            "body_zone",
        ),
    ] {
        let error = store
            .record_history(input)
            .err()
            .ok_or("Expected a validation error")?;
        assert_eq!(error.code, "invalid_value");
        assert_eq!(error.field.as_deref(), Some(field));
    }
    Ok(())
}

#[test]
fn history_limit_applies_after_selecting_effective_readings() -> TestResult {
    let store = Store::open_in_memory()?;
    store.conn.execute_batch(
        r#"WITH RECURSIVE numbers(n) AS (
               VALUES (1) UNION ALL SELECT n + 1 FROM numbers WHERE n < 2003
           )
           INSERT INTO records(record_id, indicator, value_json, unit, measured_at, logged_at,
                               source, replaces, root_id, is_demo)
           SELECT 'mood-' || n, 'mood', '{"score":5}', 'score_0_10', n, n, 'form',
                  CASE WHEN n = 2003 THEN 'mood-1' END, 'stale-root', 0 FROM numbers;
           UPDATE records SET seq = 1 WHERE record_id = 'mood-2003';"#,
    )?;
    for (limit, expected) in [(None, 100), (Some(0), 1), (Some(usize::MAX), 2_000)] {
        let result = store.record_history(RecordQuery {
            limit,
            ..query(Indicator::Mood)
        })?;
        assert_eq!(result.len(), expected);
        assert_eq!(
            result.first().map(|point| point.record_id.as_str()),
            Some("mood-2002")
        );
    }
    Ok(())
}
