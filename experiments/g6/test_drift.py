import pytest

from experiments.g6.bank import ROOT, read_lines, turns
from experiments.g6.drift import differences, replay_response, windows_reference
from experiments.g6.mobile import messages


def test_drift_compares_the_published_decision_even_if_only_the_referent_changed():
    original = {
        "action": "ayuda",
        "input_sha256": "same",
        "response_sha256": "fast",
        "after": [[{"sujeto": "yo"}]],
        "published_after": [{"aclaracion": None}],
    }
    changed = dict(original, after=[[{"sujeto": "otra_persona"}]])
    timed = dict(original, response_sha256="slow")
    neutral = dict(original, action="resumen")
    clarification = dict(original, published_after=[{"aclaracion": {"campo": "cefalea"}}])
    before = {"a": original, "b": original, "c": neutral, "d": original, "e": original}
    after = {"a": changed, "b": neutral, "c": original, "d": timed, "e": clarification}
    differences_found = differences(before, after)
    assert differences_found["changed_ids_by_field"]["after"] == ["a"]
    assert differences_found["changed_ids_by_field"]["published_after"] == ["e"]
    assert differences_found["help_only_on_windows"] == ["b"]
    assert differences_found["help_only_on_guest"] == ["c"]
    assert all("d" not in keys for keys in differences_found["changed_ids_by_field"].values())
    with pytest.raises(ValueError, match="changed prompt: d"):
        differences(before, {**after, "d": dict(timed, input_sha256="different")})


def test_timeout_replay_keeps_no_model_evidence_even_with_an_output_prefix():
    messages_by_id = turns()
    response = read_lines(ROOT / "results/android/q4-baseline.jsonl")[1]
    key = response["id"]
    text = messages_by_id[key]
    assert key in messages() and response["output"] and response["finish"] == "timeout"
    desktop = windows_reference(ROOT / "results", {key: text})
    guest = replay_response(text, response)
    assert guest["admitted"] is None and guest["error"] is not None
    assert differences(desktop, {key: guest})["changed_ids_by_field"]["error"] == [key]


def test_equal_action_codes_can_hide_the_loss_of_a_question_for_a_third_person():
    key = "S03.1"
    text = turns()[key]
    batch = read_lines(ROOT / "results/android/q4-baseline.jsonl")[1:-1]
    guest = replay_response(text, next(row for row in batch if row["id"] == key))
    desktop = windows_reference(ROOT / "results", {key: text})
    changed = differences(desktop, {key: guest})["changed_ids_by_field"]
    assert desktop[key]["action"] == guest["action"] == "ayuda"
    assert desktop[key]["published_after"][0]["aclaracion"]["referente"] == "nico"
    assert guest["published_after"] == []
    assert changed["action"] == [] and changed["published_before"] == []
    for field in ("action_detail", "text", "published_after"):
        assert changed[field] == [key]
