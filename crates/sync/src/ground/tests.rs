#![allow(clippy::expect_used, clippy::indexing_slicing, clippy::unwrap_used)] // Assertions inspect deliberate fixture successes, rejections and fixed roster positions.

use pulsys_core::observation::{ContextAction, Observation};
use serde_json::json;

use super::{MAX_CONTEXT_BYTES, MAX_CREW, MAX_SNAPSHOT_BYTES, parse_snapshot, sample_snapshot};

const LINKED: &[u8] = br#"[{"id":11,"astronautName":"Demo Avery","garminLinked":true}]"#;
const UNLINKED: &[u8] = br#"[{"id":13,"astronautName":"Demo Rowan","garminLinked":false}]"#;
const CONTEXT: &[u8] = br#"{"coreAction":"REVIEW_MEDICAL","quality":"UNKNOWN"}"#;

#[test]
fn rejects_other_roster_formats_and_ambiguous_fields() {
    for body in [
        r#"{"items":[{"id":13,"astronautName":"Demo Rowan","garminLinked":false}]}"#,
        r#"[{"id":13,"astronaut_name":"Demo Rowan","garmin_linked":false}]"#,
        r#"[{"id":13,"astronautName":"Demo Rowan","heart_rate":72}]"#,
        r#"[{"id":13,"astronautName":"Demo Rowan","analysisContext":null}]"#,
        r#"[[13,"Demo Rowan",false,null,null,null,null,null,null,null,null,null,null,null,null]]"#,
        r#"[{"id":13,"id":11,"astronautName":"Demo Rowan","garminLinked":false}]"#,
        r#"[{"id":13,"astronautName":"Demo Rowan","garminLinked":null}]"#,
        r#"[{"id":13,"astronautName":"Demo Rowan","garminLinked":"false"}]"#,
    ] {
        let error = parse_snapshot(body.as_bytes(), &[]).expect_err(body);
        assert_eq!(error.code, "bad_response", "{body}");
    }
}

#[test]
fn bounds_and_validates_roster_identities() {
    for id in [json!(0), json!(-1), json!(1.5), json!("1"), json!(null)] {
        let body = json!([{"id":id,"astronautName":"Demo Rowan","garminLinked":false}]);
        assert!(parse_snapshot(body.to_string().as_bytes(), &[]).is_err());
    }
    for name in [" ".into(), "Demo\nRowan".into(), "é".repeat(101)] {
        let body = json!([{"id":13,"astronautName":name,"garminLinked":false}]);
        assert!(parse_snapshot(body.to_string().as_bytes(), &[]).is_err());
    }
    let name = "é".repeat(100);
    let body = json!([{"id":13,"astronautName":name,"garminLinked":false}]);
    assert_eq!(
        parse_snapshot(body.to_string().as_bytes(), &[]).unwrap()[0].name,
        name
    );
    let duplicate =
        br#"[{"id":13,"astronautName":"Demo Rowan"},{"id":13,"astronautName":"Demo Other"}]"#;
    let duplicate_error = parse_snapshot(duplicate, &[]).unwrap_err();
    assert_eq!(
        duplicate_error.message,
        "Astronaut IDs must be positive and unique"
    );

    for count in [0, MAX_CREW, MAX_CREW + 1] {
        let rows = (1..=count)
            .map(|id| json!({"id":id,"astronautName":"Demo Crew"}))
            .collect::<Vec<_>>();
        let result = parse_snapshot(&serde_json::to_vec(&rows).unwrap(), &[]);
        if count == MAX_CREW {
            assert_eq!(result.unwrap().len(), MAX_CREW);
        } else {
            assert!(result.is_err());
        }
    }
}

#[test]
fn keeps_absence_distinct_from_unrepresentable_and_invalid_values() {
    let body = br#"[{"id":13,"astronautName":"Demo Rowan","heartRate":null,"bloodPressure":null,
        "mood":null,"spaceRadiation":0,"nutrition":null}]"#;
    let crew = parse_snapshot(body, &[]).unwrap();
    assert!(!crew[0].linked);
    assert_eq!(crew[0].assessment, None);
    assert!(crew[0].readings.is_empty());
    assert_eq!(crew[0].excluded, 1);
    assert_eq!(parse_snapshot(UNLINKED, &[]).unwrap()[0].excluded, 0);

    for reading in [
        r#""heartRate":1e309"#,
        r#""heartRate":"1e309""#,
        r#""heartRate":"72""#,
        r#""heartRate":true"#,
        r#""heartRate":72,"heartRate":null"#,
        r#""spaceRadiation":[]"#,
        r#""nutrition":"2200 kcal""#,
        r#""nutrition":1e309"#,
        r#""mood":75"#,
        r#""mood":"   ""#,
        r#""mood":"Calm\n""#,
    ] {
        let body = format!(r#"[{{"id":13,"astronautName":"Demo Rowan",{reading}}}]"#);
        assert_eq!(
            parse_snapshot(body.as_bytes(), &[])
                .expect_err(reading)
                .code,
            "bad_response"
        );
    }
}

#[test]
fn parses_only_the_historical_pressure_string() {
    let body = br#"[{"id":13,"astronautName":"Demo Rowan","bloodPressure":"124.5 / 81.5"}]"#;
    assert_eq!(
        parse_snapshot(body, &[]).unwrap()[0].readings,
        vec![Observation::BloodPressure {
            systolic: 124.5,
            diastolic: 81.5
        }]
    );
    for value in [
        json!("120/80/10"),
        json!("120/"),
        json!("120/NaN"),
        json!("120/1e309"),
        json!("120\n/80"),
        json!("120/80 mmHg"),
        json!(120),
        json!([120, 80]),
        json!({"systolic": 120, "diastolic": 80}),
    ] {
        let body = json!([{"id":13,"astronautName":"Demo Rowan","bloodPressure":value}]);
        assert!(
            parse_snapshot(body.to_string().as_bytes(), &[]).is_err(),
            "{value}"
        );
    }
}

#[test]
fn requires_one_context_per_linked_id_and_looks_up_by_id() {
    assert_eq!(
        parse_snapshot(LINKED, &[(11, CONTEXT)]).unwrap()[0].assessment,
        Some(ContextAction::ReviewMedical)
    );
    for contexts in [
        &[][..],
        &[(12, CONTEXT)][..],
        &[(11, CONTEXT), (11, CONTEXT)][..],
        &[(11, CONTEXT), (13, CONTEXT)][..],
    ] {
        assert!(parse_snapshot(LINKED, contexts).is_err());
    }
    assert!(parse_snapshot(UNLINKED, &[(13, CONTEXT)]).is_err());

    let crew = br#"[{"id":11,"astronautName":"Demo Avery","garminLinked":true},
        {"id":12,"astronautName":"Demo Kai","garminLinked":true}]"#;
    let not_assessed = br#"{"coreAction":"NOT_ASSESSED"}"#;
    let parsed = parse_snapshot(crew, &[(12, CONTEXT), (11, not_assessed)]).unwrap();
    assert_eq!(parsed[0].assessment, Some(ContextAction::NotAssessed));
    assert_eq!(parsed[1].assessment, Some(ContextAction::ReviewMedical));
}

#[test]
fn accepts_only_an_explicit_context_action_from_the_historical_set() {
    for body in [
        "null",
        "{}",
        r#"["REVIEW_MEDICAL"]"#,
        r#"{"core_action":"REVIEW_MEDICAL"}"#,
        r#"{"coreAction":"review_medical"}"#,
        r#"{"coreAction":"CLEARED"}"#,
        r#"{"coreAction":{"REVIEW_MEDICAL":null}}"#,
        r#"{"coreAction":null}"#,
        r#"{"coreAction":"REVIEW_MEDICAL","coreAction":"NOT_ASSESSED"}"#,
    ] {
        assert!(
            parse_snapshot(LINKED, &[(11, body.as_bytes())]).is_err(),
            "{body}"
        );
    }
}

#[test]
fn checks_per_context_and_total_byte_limits_before_json() {
    let mut context = CONTEXT.to_vec();
    context.resize(MAX_CONTEXT_BYTES, b' ');
    let mut roster = LINKED.to_vec();
    roster.resize(MAX_SNAPSHOT_BYTES - context.len(), b' ');
    assert!(parse_snapshot(&roster, &[(11, &context)]).is_ok());

    roster.push(b'!');
    let aggregate_error = parse_snapshot(&roster, &[(11, &context)]).unwrap_err();
    assert_eq!(aggregate_error.code, "too_much_data");
    context.push(b'!');
    let context_error = parse_snapshot(b"!", &[(11, &context)]).unwrap_err();
    assert_eq!(context_error.code, "too_much_data");
    let roster_error = parse_snapshot(&vec![b'!'; MAX_SNAPSHOT_BYTES + 1], &[]).unwrap_err();
    assert_eq!(roster_error.code, "too_much_data");
}

#[test]
fn sample_update_preserves_identity_and_replays_changed_values() {
    let first = sample_snapshot(false).unwrap();
    let second = sample_snapshot(true).unwrap();
    let identities = [
        (11, "Demo Avery", true),
        (12, "Demo Kai", true),
        (13, "Demo Rowan", false),
    ];
    for crew in [&first, &second] {
        let actual = crew
            .iter()
            .map(|row| (row.id, row.name.as_str(), row.linked))
            .collect::<Vec<_>>();
        assert_eq!(actual, identities);
        assert_eq!(crew[0].excluded, 2);
        assert_eq!(crew[0].readings.len(), 10);
        assert_eq!(crew[2].assessment, None);
    }
    assert_eq!(first[0].assessment, Some(ContextAction::NotAssessed));
    assert_eq!(first[1].assessment, Some(ContextAction::ReviewMedical));
    assert_eq!(second[1].assessment, Some(ContextAction::ImmediateProtocol));
    assert!(
        first[0]
            .readings
            .contains(&Observation::HeartRate { bpm: 72.0 })
    );
    assert!(
        second[0]
            .readings
            .contains(&Observation::HeartRate { bpm: 76.0 })
    );
    assert_eq!(sample_snapshot(false).unwrap(), first);
    assert_eq!(sample_snapshot(true).unwrap(), second);
}
