#![allow(clippy::unwrap_used, clippy::indexing_slicing)] // Failed fixture assertions should stop the test.

use super::*;

fn anchor() -> Timestamp {
    Timestamp::parse_rfc3339("2026-12-14T12:00:00Z").unwrap()
}

#[test]
fn both_itineraries_load_all_pages_with_distinct_records_and_complete_sleep() {
    let astronauts = sample_astronauts().unwrap();
    let names: Vec<_> = astronauts
        .iter()
        .map(|item| item.display_name.as_str())
        .collect();
    assert_eq!(names, ["Demo Atlas", "Demo Nova"]);

    let mut record_ids = HashSet::new();
    for astronaut in astronauts {
        let records = sample_records(&astronaut.astronaut_id, anchor()).unwrap();
        assert_eq!(records.len(), 5);
        for record in &records {
            assert_eq!(record["astronaut_id"], astronaut.astronaut_id);
            assert_eq!(record["source"], "simulation_archive");
            assert!(record_ids.insert(record["record_id"].as_str().unwrap().to_owned()));
        }
        let sleep = records.iter().find(|r| r["indicator"] == "sleep").unwrap();
        assert_eq!(sleep["value"]["window_start"], "2026-12-14T01:00:00.000Z");
        assert_eq!(sleep["value"]["window_end"], "2026-12-14T09:00:00.000Z");
        assert_eq!(sleep["value"]["window_end"], sleep["measured_at"]);

        let shifted_anchor = anchor().saturating_add_ms(3_600_000);
        let shifted = sample_records(&astronaut.astronaut_id, shifted_anchor).unwrap();
        for row in &shifted {
            assert!(record_ids.insert(row["record_id"].as_str().unwrap().to_owned()));
        }
        assert_eq!(
            records,
            sample_records(&astronaut.astronaut_id, anchor()).unwrap()
        );
        assert_eq!(shifted[4]["measured_at"], "2026-12-14T12:40:00.000Z");
    }
}

#[test]
fn rejects_unknown_ids_repeated_roster_entries_and_out_of_range_anchors() {
    let astronauts = sample_astronauts().unwrap();
    let atlas = &astronauts[0];
    let duplicate = json!({"simulation": true, "astronauts": [atlas, atlas]});
    assert_eq!(
        read_astronauts(&serde_json::to_vec(&duplicate).unwrap())
            .unwrap_err()
            .code,
        "bad_response"
    );
    assert_eq!(
        sample_records("../astronauts", anchor()).unwrap_err().code,
        "invalid_value"
    );
    assert_eq!(
        sample_records("6bc61906-21b3-4ebf-8366-9336fa4ac90f", anchor())
            .unwrap_err()
            .code,
        "not_found"
    );
    for millis in [i64::MIN, i64::MAX] {
        assert_eq!(
            sample_records(&atlas.astronaut_id, Timestamp::from_millis(millis))
                .unwrap_err()
                .code,
            "invalid_value"
        );
    }
}

type ChangePage = fn(&Value, &mut Value);

#[test]
fn rejects_any_corrupt_continuation_as_a_whole() {
    let atlas = &sample_astronauts().unwrap()[0].astronaut_id;
    let astronaut = fixtures::astronaut(atlas).unwrap();
    let first = astronaut.records_response(0, anchor()).unwrap();
    let body: Value = serde_json::from_slice(&first).unwrap();
    let terminal = astronaut.records_response(3, anchor()).unwrap();
    let variants: [(ChangePage, &str); 4] = [
        (
            |first, last| last["records"][0] = first["records"][0].clone(),
            "Duplicate archived simulation record",
        ),
        (
            |_, last| {
                last["records"][0]["astronaut_id"] = json!("6bc61906-21b3-4ebf-8366-9336fa4ac90f")
            },
            "Invalid archived simulation record",
        ),
        (
            |_, last| last["records"][0]["source"] = json!("earth"),
            "Invalid archived simulation record",
        ),
        (
            |_, last| last["next_cursor"] = json!(5),
            "Incomplete archived simulation pagination",
        ),
    ];
    for (modify, message) in variants {
        let mut damaged = serde_json::from_slice(&terminal).unwrap();
        modify(&body, &mut damaged);
        let err = read_records(atlas, anchor(), |cursor| {
            if cursor == 0 {
                Ok(first.clone())
            } else {
                assert_eq!(cursor, 3);
                Ok(serde_json::to_vec(&damaged).unwrap())
            }
        })
        .unwrap_err();
        assert_eq!(err.code, "bad_response");
        assert_eq!(err.message, message);
    }
}

#[test]
fn body_and_accumulated_byte_limits_run_before_json_deserialization() {
    let oversized = vec![b'x'; MAX_RESPONSE_BYTES as usize + 1];
    let mut bytes_read = 0;
    assert_eq!(
        decode_response(&oversized, &mut bytes_read)
            .unwrap_err()
            .code,
        "too_much_data"
    );

    let mut bytes_read = MAX_TOTAL_BYTES - 1;
    assert_eq!(
        decode_response(b"{", &mut bytes_read).unwrap_err().code,
        "bad_response"
    );
    assert_eq!(
        decode_response(b"{", &mut bytes_read).unwrap_err().code,
        "too_much_data"
    );
}
