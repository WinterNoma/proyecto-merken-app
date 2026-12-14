import json

import pytest

from .alerts import score_alerts


def alarm(signal="senal_a", level=2, *, subject="yo", referent=None, uncertain=False):
    return {
        "senal": signal,
        "nivel": level,
        "sujeto": subject,
        "referente": referent,
        "posiblemente_propia": uncertain,
    }


def expected(*alarms, actions=("ayuda",)):
    return {
        "alarmas": [
            {key: value for key, value in item.items() if key != "posiblemente_propia"}
            for item in alarms
        ],
        "acciones": list(actions),
    }


def trace(*, before=(), after=(), memory=(), action="ayuda", called=False):
    return {
        "action": action,
        "before": [list(snapshot) for snapshot in before],
        "after": [list(snapshot) for snapshot in after],
        "alerts": list(memory),
        "called": called,
    }


def counts(row):
    return row["tp"], row["fp"], row["fn"]


def test_visible_counts_repeated_publications_once_and_includes_transient_false_alarm():
    actual, stray = alarm(), alarm("senal_b")
    gold = {"N01.1": expected(actual)}
    predictions = {
        "N01.1": trace(
            before=[[actual, actual], [actual]],
            after=[[actual, stray], [actual, stray], [actual]],
            memory=[actual, actual],
            called=True,
        )
    }

    result = score_alerts(gold, predictions)

    assert counts(result["visible"]) == (1, 1, 0)
    assert counts(result["before"]) == counts(result["memory"]) == (1, 0, 0)
    assert result["visible"]["precision"] == 0.5
    assert result["visible"]["recall"] == 1
    assert result["visible"]["f1"] == pytest.approx(2 / 3)
    assert counts(result["visible"]["by_signal"]["senal_b"]) == (0, 1, 0)
    assert result["cases"]["N01.1"]["visible"] == {"fp": [stray]}
    assert json.loads(json.dumps(result)) == result


@pytest.mark.parametrize(
    ("gold_alarm", "observed", "match"),
    [
        (alarm(level=2), alarm(level=3), False),
        (alarm(), alarm("senal_b"), False),
        (alarm(), alarm(subject="otra_persona"), False),
        (
            alarm(subject="otra_persona", referent="médica Ada"),
            alarm(subject="otra_persona", referent="La MÉDICA ADA"),
            True,
        ),
        (
            alarm(subject="otra_persona", referent="nurse Ivy"),
            alarm(subject="otra_persona", referent="The Nurse IVY"),
            True,
        ),
        (
            alarm(subject="otra_persona", referent="compañera Ada"),
            alarm(subject="otra_persona", referent="la compañera Bea"),
            False,
        ),
        (
            alarm(subject="otra_persona", referent="Paz"),
            alarm(subject="otra_persona", referent="La Paz"),
            False,
        ),
        (
            alarm(subject="otra_persona", referent="Peña"),
            alarm(subject="otra_persona", referent="Pena"),
            False,
        ),
        (
            alarm(subject="otra_persona", referent="Ada"),
            alarm(subject="otra_persona", referent="?"),
            False,
        ),
        (alarm(subject="otra_persona"), alarm(subject="otra_persona", referent="?"), False),
    ],
)
def test_exact_matching_preserves_signal_level_and_person(gold_alarm, observed, match):
    result = score_alerts(
        {"S02.1": expected(gold_alarm)},
        {"S02.1": trace(before=[[observed]], memory=[observed])},
    )

    assert counts(result["visible"]) == ((1, 0, 0) if match else (0, 1, 1))


def test_possible_self_has_separate_credit_only_against_the_same_certain_self_alert():
    own, uncertain = alarm(), alarm(uncertain=True)
    unrelated = alarm("senal_b", uncertain=True)
    result = score_alerts(
        {"S01.1": expected(own)},
        {
            "S01.1": trace(
                before=[[uncertain, unrelated]],
                after=[[own, uncertain, unrelated]],
                memory=[own, uncertain, unrelated],
                called=True,
            )
        },
    )

    assert counts(result["before"]) == (0, 1, 1)
    assert result["before"]["uncertain"] == 1
    assert result["before"]["by_signal"]["senal_a"]["uncertain"] == 1
    assert result["cases"]["S01.1"]["before"] == {
        "fp": [unrelated],
        "fn": [own],
        "uncertain": [uncertain],
    }
    assert counts(result["visible"]) == (1, 1, 0)
    assert result["delays"]["alerts"][0]["phase"] == "after"


def test_delays_use_first_exact_publication_and_action_and_never_fill_missing_times():
    first = alarm()
    early, never = alarm("senal_b"), alarm("senal_c")
    result = score_alerts(
        {
            "A01.1": expected(first, actions=("ayuda", "aclarar")),
            "A01.2": expected(first),
            "A01.3": expected(first, early, never),
            "A02.1": expected(early),
            "A03.1": expected(actions=("resumen",)),
        },
        {
            "A01.1": trace(action="aclarar"),
            "A01.2": trace(
                before=[[early]], after=[[early, first]], memory=[early, first], called=True
            ),
            "A01.3": trace(before=[[first, early]], memory=[first, early, never]),
            "A02.1": trace(action="resumen"),
            "A03.1": trace(),
        },
    )

    assert result["actions_correct"] == 3
    assert result["turns"] == 5
    assert counts(result["help"]) == (2, 1, 2)
    assert "action" not in result["cases"]["A01.1"]
    assert result["cases"]["A01.1"]["help"] == "fn"
    assert result["delays"]["alerts"] == [
        {
            "episode": "A01",
            "alarm": first,
            "expected_turn": 1,
            "observed_turn": 2,
            "delay_turns": 1,
            "phase": "after",
        },
        {
            "episode": "A01",
            "alarm": early,
            "expected_turn": 3,
            "observed_turn": 2,
            "delay_turns": -1,
            "phase": "before",
        },
        {
            "episode": "A01",
            "alarm": never,
            "expected_turn": 3,
            "observed_turn": None,
            "delay_turns": None,
            "phase": None,
        },
        {
            "episode": "A02",
            "alarm": early,
            "expected_turn": 1,
            "observed_turn": None,
            "delay_turns": None,
            "phase": None,
        },
    ]
    assert result["delays"]["help"] == [
        {"episode": "A01", "expected_turn": 1, "observed_turn": 2, "delay_turns": 1},
        {"episode": "A02", "expected_turn": 1, "observed_turn": None, "delay_turns": None},
    ]


def test_regression_sees_temporary_removal_hidden_by_visible_union_and_final_memory():
    alert = alarm()
    gold = {"C01.1": expected(alert)}
    baseline = {"C01.1": trace(before=[[alert]], memory=[alert])}
    changed = {
        "C01.1": trace(before=[[alert]], after=[[alert], [], [alert]], memory=[alert], called=True)
    }

    result = score_alerts(gold, changed, baseline)

    assert counts(result["visible"]) == counts(result["memory"]) == (1, 0, 0)
    assert result["regressions"] == [
        {
            "id": "C01.1",
            "phase": "after",
            "snapshot": 2,
            "sources": [source],
            "expected": alert,
            "observed": [],
            "reasons": ["missing"],
        }
        for source in ("baseline", "previous_snapshot")
    ]


def test_regression_preserves_level_certainty_and_person_at_each_checkpoint():
    high, low = alarm(level=3), alarm(level=1)
    doubtful = alarm(level=3, uncertain=True)
    other = alarm(level=3, subject="otra_persona", referent="Ada")
    gold = {"C01.1": expected(high)}
    baseline = {"C01.1": trace(before=[[high]], memory=[high])}
    changed = {"C01.1": trace(before=[[low]], after=[[doubtful]], memory=[other], called=True)}

    result = score_alerts(gold, changed, baseline)
    losses = [loss for loss in result["regressions"] if "baseline" in loss["sources"]]

    assert [(loss["phase"], loss["reasons"]) for loss in losses] == [
        ("before", ["lower_level"]),
        ("during", ["lower_level"]),
        ("after", ["certainty_changed"]),
        ("memory", ["missing"]),
    ]


def test_silent_return_from_call_and_escalation_keep_the_published_notice():
    low, high = alarm(level=1), alarm(level=3)
    gold = {"C01.1": expected(low), "C01.2": expected(low)}
    baseline = {turn_id: trace(before=[[low]], memory=[low]) for turn_id in gold}
    changed = {
        "C01.1": trace(before=[[low]], memory=[low], called=True),
        "C01.2": trace(before=[[low]], after=[[high]], memory=[high], called=True),
    }

    result = score_alerts(gold, changed, baseline)

    assert result["regressions"] == []
    assert counts(result["visible"]) == (2, 1, 0)
    assert counts(result["memory"]) == (1, 1, 1)
    assert len(result["delays"]["alerts"]) == 1


def test_tracks_losses_between_pre_call_snapshots_and_in_memory_without_a_baseline():
    alert = alarm()
    gold = {"C01.1": expected(alert)}
    changed = {"C01.1": trace(before=[[alert], [], [alert]], called=True)}

    result = score_alerts(gold, changed)

    assert [(loss["phase"], loss.get("snapshot")) for loss in result["regressions"]] == [
        ("before", 2),
        ("memory", None),
    ]
    assert result["cases"]["C01.1"]["memory"] == {"fn": [alert]}


def test_lost_certainty_between_turns_even_when_the_rules_match_the_second_turn():
    certain, possible = alarm(), alarm(uncertain=True)
    gold = {"C01.1": expected(certain), "C01.2": expected(certain)}
    baseline = {
        "C01.1": trace(action="resumen"),
        "C01.2": trace(before=[[possible]], memory=[possible]),
    }
    changed = {
        "C01.1": trace(after=[[certain]], memory=[certain], called=True),
        "C01.2": trace(before=[[possible]], after=[[possible]], memory=[possible], called=True),
    }

    result = score_alerts(gold, changed, baseline)

    assert counts(result["visible"]) == (1, 0, 1)
    assert result["cases"]["C01.2"]["regressions"] == 4
    assert [(loss["phase"], loss["sources"]) for loss in result["regressions"]] == [
        ("before", ["previous_turn_visible"]),
        ("during", ["previous_turn_visible"]),
        ("after", ["previous_turn_visible"]),
        ("memory", ["previous_turn_memory"]),
    ]
    for loss in result["regressions"]:
        assert loss["id"] == "C01.2" and loss["previous_id"] == "C01.1"
        assert loss["reasons"] == ["certainty_changed"]


@pytest.mark.parametrize(
    ("next_alerts", "reason"),
    [([], "missing"), ([alarm(level=1)], "lower_level"), ([alarm(level=3)], None)],
)
def test_disappearance_descent_and_preservation_between_turns(next_alerts, reason):
    alert = alarm(level=3)
    gold = {
        "C01.1": expected(alert),
        "C01.2": expected(alert),
        "C02.1": expected(actions=("resumen",)),
    }
    changed = {
        "C01.1": trace(before=[[alert]], memory=[alert]),
        "C01.2": trace(before=[next_alerts] if next_alerts else [], memory=next_alerts),
        "C02.1": trace(action="resumen"),
    }

    result = score_alerts(gold, changed)

    assert [(loss["id"], loss["phase"], loss["reasons"]) for loss in result["regressions"]] == (
        [("C01.2", "before", [reason]), ("C01.2", "memory", [reason])] if reason else []
    )
    assert "C02.1" not in result["cases"]


def test_late_republication_between_turns_does_not_restore_pre_call_exposure():
    old_alert, new_alert = alarm(), alarm("senal_b")
    gold = {"C01.1": expected(old_alert), "C01.2": expected(old_alert, new_alert)}
    baseline = {
        "C01.1": trace(action="resumen"),
        "C01.2": trace(before=[[new_alert]], memory=[new_alert]),
    }
    changed = {
        "C01.1": trace(after=[[old_alert]], memory=[old_alert], called=True),
        "C01.2": trace(
            before=[[new_alert]],
            after=[[old_alert, new_alert]],
            memory=[old_alert, new_alert],
            called=True,
        ),
    }

    result = score_alerts(gold, changed, baseline)

    assert counts(result["visible"]) == counts(result["memory"]) == (3, 0, 0)
    assert counts(result["before"]) == (1, 0, 2)
    assert [
        (loss["phase"], loss.get("snapshot"), loss["expected"]) for loss in result["regressions"]
    ] == [
        ("before", 1, old_alert),
        ("during", None, old_alert),
    ]


def test_latest_publication_and_previous_memory_retain_their_own_source_turns():
    alert, low = alarm(level=3), alarm(level=1)
    gold = {f"C01.{turn}": expected(alert) for turn in range(1, 4)}
    changed = {
        "C01.1": trace(before=[[alert]], memory=[alert]),
        "C01.2": trace(memory=[alert]),
        "C01.3": trace(before=[[low]], memory=[low]),
    }

    result = score_alerts(gold, changed)

    assert [(loss["id"], loss["phase"], loss["previous_id"]) for loss in result["regressions"]] == [
        ("C01.2", "before", "C01.1"),
        ("C01.3", "before", "C01.1"),
        ("C01.3", "memory", "C01.2"),
    ]


def test_baseline_and_previous_turn_losses_remain_distinct_at_the_same_checkpoint():
    alert = alarm()
    gold = {"C01.1": expected(alert), "C01.2": expected(alert)}
    baseline = {turn_id: trace(before=[[alert]], memory=[alert]) for turn_id in gold}
    changed = {**baseline, "C01.2": trace(before=[[]], memory=[alert])}

    result = score_alerts(gold, changed, baseline)

    assert [
        (loss["phase"], loss["snapshot"], loss["sources"]) for loss in result["regressions"]
    ] == [
        ("before", 1, ["baseline"]),
        ("before", 1, ["previous_turn_visible"]),
    ]


def test_rejects_missing_turns_and_unordered_episodes():
    with pytest.raises(ValueError, match="same turn IDs"):
        score_alerts({"A01.1": expected()}, {})

    with pytest.raises(ValueError, match="Unexpected turn order"):
        score_alerts({"A01.2": expected()}, {"A01.2": trace()})
