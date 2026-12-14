use super::*;
use crate::{Scenario, api::ListRecordsInput};
use pulsys_core::{
    catalog::Indicator,
    record::{Certainty, Priority},
    rules,
};
use serde_json::json;

#[test]
fn changed_record_warnings_require_a_fresh_approval() -> TestResult {
    let mut store = Store::open_in_memory()?;
    let prepared = store.prepare_action(temperature(1), now())?;
    assert!(!prepared.requires_confirmation());

    let earlier = now().saturating_add_ms(-rules::FUTURE - 1);
    let future = pending(store.confirm_action(prepared, || Ok(earlier), VERSION)?)?;
    assert!(future.requires_confirmation());
    assert_eq!(future.warnings.len(), 1);
    assert_eq!(
        future
            .warnings
            .first()
            .map(|warning| warning.rule_id.as_str()),
        Some(rules::FUTURE_ID)
    );
    let current = pending(store.confirm_action(future.approve(), || Ok(now()), VERSION)?)?;
    assert!(current.requires_confirmation());
    assert!(current.warnings.is_empty());
    assert_eq!(counts(&store)?, (0, 0, 0, 0));

    let receipt = saved(store.confirm_action(current.approve(), || Ok(now()), VERSION)?)?;
    assert_eq!(receipt.root_id.as_deref(), Some(receipt.entity_id.as_str()));
    assert_eq!(receipt.outbox_state, PulseOutboxState::Pending);
    assert_eq!(counts(&store)?, (1, 0, 1, 1));
    Ok(())
}

#[test]
fn changing_local_identity_expires_the_pending_record() -> TestResult {
    let mut store = Store::open_in_memory()?;
    let prepared = store.prepare_action(temperature(1), now())?;
    let fictional_profile = json!({
        "astronaut": {"astronaut_id": "synthetic-crew"},
        "medical_profile": {"profile_version": 1},
        "medical_conditions": []
    });
    store.upsert_profile(&fictional_profile, false, now())?;
    let error = rejected(store.confirm_action(prepared, || Ok(now()), VERSION))?;
    assert_eq!(error.code, "action_expired");
    assert_eq!(error.field.as_deref(), Some("key"));
    assert_eq!(counts(&store)?, (0, 0, 0, 0));
    Ok(())
}

#[test]
fn event_requires_explicit_approval_even_without_demo() -> TestResult {
    let mut store = Store::open_in_memory()?;
    let input = event(1, EventKind::FeelingReport);
    let mut prepared = store.prepare_action(input, now())?;
    assert!(prepared.requires_confirmation());
    prepared.confirmation = Confirmation::NotRequired;
    let pending = pending(store.confirm_action(prepared, || Ok(now()), VERSION)?)?;
    assert!(pending.requires_confirmation());
    assert_eq!(counts(&store)?, (0, 0, 0, 0));

    let invalid = event(2, EventKind::Syncope);
    let error = rejected(store.prepare_action(invalid, now()))?;
    assert_eq!(error.code, "invalid_value");
    assert_eq!(error.field.as_deref(), Some("kind"));
    let mut invalid = pending.clone().approve();
    invalid.content = event(1, EventKind::SuspectedClot).content;
    let error = rejected(store.confirm_action(invalid, || Ok(now()), VERSION))?;
    assert_eq!(error.field.as_deref(), Some("kind"));

    let mut substituted = pending.clone().approve();
    substituted.content = event(1, EventKind::NeedHelp).content;
    let attempt = store.confirm_action(substituted, || Ok(now()), VERSION);
    assert!(
        matches!(attempt, Err(error) if error.code == "action_expired"),
        "The approval for FeelingReport accepted a substituted NeedHelp action",
    );
    assert_eq!(counts(&store)?, (0, 0, 0, 0));

    let receipt = saved(store.confirm_action(pending.approve(), || Ok(now()), VERSION)?)?;
    let timeline = store.list_events(10)?;
    let entry = timeline.first().ok_or("Expected a saved event")?;
    assert_eq!(entry.event_id, receipt.entity_id);
    assert_eq!(entry.priority, Priority::Normal);
    assert_eq!(counts(&store)?, (0, 1, 1, 1));
    Ok(())
}

#[test]
fn approval_cannot_be_reused_for_another_key_note_time_or_warning_set() -> TestResult {
    let mut store = Store::open_in_memory()?;
    let earlier = now().saturating_add_ms(-rules::FUTURE - 1);
    let approved = store.prepare_action(temperature(1), earlier)?.approve();
    let changed_note = match approved.content.clone() {
        ActionContent::Record {
            value, replaces, ..
        } => ActionContent::Record {
            value,
            note: Some("Changed note".into()),
            replaces,
        },
        ActionContent::Event { .. } => return Err("Expected a prepared record".into()),
    };
    let cases = [
        PreparedAction {
            key: key(2),
            ..approved.clone()
        },
        PreparedAction {
            content: changed_note,
            ..approved.clone()
        },
        PreparedAction {
            at_ms: NOW_MS + 1,
            ..approved.clone()
        },
        PreparedAction {
            warnings: Vec::new(),
            ..approved.clone()
        },
        PreparedAction {
            correction_root_id: Some(key(3)),
            ..approved.clone()
        },
    ];
    for modified in cases {
        let error = rejected(store.confirm_action(modified, || Ok(now()), VERSION))?;
        assert_eq!(error.code, "action_expired");
        assert_eq!(error.field.as_deref(), Some("key"));
    }
    assert_eq!(counts(&store)?, (0, 0, 0, 0));
    let receipt = saved(store.confirm_action(approved, || Ok(earlier), VERSION)?)?;
    assert_eq!(receipt.key, key(1));
    assert_eq!(counts(&store)?, (1, 0, 1, 1));
    Ok(())
}

#[test]
fn help_approval_is_renewed_when_demo_generation_changes() -> TestResult {
    let mut store = Store::open_in_memory()?;
    store.load_demo(Scenario::Routine, now(), VERSION)?;
    let prepared = store.prepare_action(event(1, EventKind::NeedHelp), now())?;
    let previous_demo = prepared.demo_to_replace.clone().ok_or("Expected DEMO")?;

    store.load_demo(Scenario::Routine, now(), VERSION)?;
    let before = counts(&store)?;
    let pending = pending(store.confirm_action(prepared.approve(), || Ok(now()), VERSION)?)?;
    let current_demo = pending.demo_to_replace.as_ref().ok_or("Expected DEMO")?;
    assert_eq!(previous_demo.astronaut_id, current_demo.astronaut_id);
    assert_ne!(previous_demo.generation, current_demo.generation);
    assert!(pending.requires_confirmation());
    assert_eq!(counts(&store)?, before);
    assert!(store.get_profile()?.is_demo);

    let receipt = saved(store.confirm_action(pending.approve(), || Ok(now()), VERSION)?)?;
    assert_eq!(receipt.root_id, None);
    assert!(!receipt.is_demo);
    assert_eq!(receipt.outbox_state, PulseOutboxState::Pending);
    assert_eq!(counts(&store)?, (0, 1, 1, 1));
    assert!(!store.get_profile()?.is_demo);
    let timeline = store.list_events(10)?;
    let entry = timeline.first().ok_or("Expected a saved event")?;
    assert_eq!(entry.event_id, receipt.entity_id);
    assert_eq!(entry.kind, EventKind::NeedHelp);
    assert_eq!(entry.certainty, Certainty::Symptom);
    assert_eq!(entry.priority, Priority::Urgent);
    assert_eq!(entry.body_zone, Some(BodyZone::LeftFoot));
    let outbox = store.pending_outbox(10)?;
    let payload = &outbox.first().ok_or("Expected a pending event")?.payload;
    assert_eq!(payload["event_id"], receipt.entity_id);
    assert_eq!(payload["priority"], "urgent");
    assert_eq!(payload["certainty"], "symptom");
    Ok(())
}

#[test]
fn demo_correction_stays_with_its_series_zone_and_generation() -> TestResult {
    let mut store = Store::open_in_memory()?;
    store.load_demo(Scenario::AlarmEvent, now(), VERSION)?;
    let original = store
        .list_records(ListRecordsInput {
            indicator: Some(Indicator::Symptom),
            ..ListRecordsInput::default()
        })?
        .into_iter()
        .next()
        .ok_or("DEMO needs a symptom")?;
    let correction = |number| ManualDraft {
        content: ActionContent::Record {
            value: RecordValue::Symptom {
                body_zone: BodyZone::LeftFoot,
                score: 6,
                description: Some("Synthetic correction".into()),
            },
            note: Some("Synthetic note".into()),
            replaces: Some(original.record_id.clone()),
        },
        ..temperature(number)
    };
    for value in [
        RecordValue::Mood { score: 6 },
        RecordValue::Symptom {
            body_zone: BodyZone::Head,
            score: 6,
            description: None,
        },
    ] {
        let invalid = ManualDraft {
            content: ActionContent::Record {
                value,
                note: None,
                replaces: Some(original.record_id.clone()),
            },
            ..temperature(1)
        };
        let error = rejected(store.prepare_action(invalid, now()))?;
        assert_eq!(error.code, "invalid_value");
        assert_eq!(error.field.as_deref(), Some("replaces"));
    }
    let original_counts = counts(&store)?;
    let queued = store.prepare_action(correction(1), now())?;
    let prepared = store.prepare_action(correction(2), now())?;
    assert!(matches!(prepared.target, PulseTarget::Demo(_)));
    let receipt = saved(store.confirm_action(prepared.clone(), || Ok(now()), VERSION)?)?;
    assert!(receipt.is_demo);
    assert_eq!(
        receipt.root_id.as_deref(),
        Some(original.record_id.as_str())
    );
    assert_eq!(receipt.outbox_state, PulseOutboxState::LocalOnly);
    assert_eq!(
        counts(&store)?,
        (original_counts.0 + 1, original_counts.1, 0, 1)
    );
    assert_eq!(
        saved(store.confirm_action(prepared.clone(), || Ok(now()), VERSION)?)?,
        receipt
    );

    store.load_demo(Scenario::AlarmEvent, now(), VERSION)?;
    for stale in [queued, prepared] {
        assert_eq!(
            rejected(store.confirm_action(stale, || Ok(now()), VERSION))?.code,
            "action_expired"
        );
    }
    assert_eq!(
        counts(&store)?,
        (original_counts.0, original_counts.1, 0, 1)
    );
    let purged: bool = store.conn.query_row(
        "SELECT fingerprint IS NULL AND receipt_json IS NULL FROM pulse_operations WHERE key = ?1",
        [receipt.key],
        |row| row.get(0),
    )?;
    assert!(purged);
    Ok(())
}
