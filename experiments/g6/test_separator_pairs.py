import json

import pytest

from experiments.g6.native import response_id
from experiments.g6.separator_pairs import compare

VALID = '{"hechos":[],"intencion":[]}'
FACTS = r'[{"campo":"inicio","polaridad":"afirma","sujeto":"yo","cita":"synthetic \"] [ "}]'
PREFIX = f'{{"hechos":{FACTS}'
WHITESPACE = " \t\n\r" * 25


def _response(key, output=VALID, *, prompt="fixed", finish="eog", tokens=25, error=None):
    return {
        "id": key,
        "input_sha256": prompt,
        "output": output,
        "finish": finish,
        "output_tokens": tokens,
        "error": error,
    }


def _capture(fixed, *, invalid=(), own=None, backup=None):
    own = own or {}
    backup = backup or {}
    rows = {}
    decisions = {}
    for row in fixed:
        key = row["id"]
        entry = {"admitted": None, "schema": key not in invalid}
        arms = {"fixed": row, "own": own.get(key, row), "backup": backup.get(key)}
        for arm, response in arms.items():
            if response is None:
                entry[arm] = {"called": False}
                continue
            prompt = response["input_sha256"]
            rows[key, prompt] = response
            entry[arm] = {
                "called": True,
                "input_sha256": prompt,
                "response_sha256": response_id(response),
            }
        decisions[key] = entry
    return list(rows.values()), decisions


def test_pair_counts_separate_history_divergence_consultation_and_native_failure():
    before = [_response(key) for key in ("Z", "C", "B", "A")]
    after = [dict(row, wall_ms=50) for row in reversed(before)]
    reference = _capture(
        before,
        own={"C": _response("C", prompt="reference history"), "A": _response("A", prompt="own")},
        backup={"Z": before[0], "B": _response("B", prompt="backup")},
    )
    trial = _capture(
        after,
        own={
            "C": _response("C", prompt="trial history"),
            "Z": _response("Z", prompt="trial history", finish="timeout"),
            "A": _response("A", "partial", prompt="own", finish="timeout"),
        },
        backup={"A": after[0], "B": _response("B", "", prompt="backup", error="failed")},
    )
    targets = dict.fromkeys("ZCBA", {})

    report = compare(*reference, *trial, targets)
    fixed, own, backup = report["by_trajectory"].values()

    assert fixed["identical_output"] == {"count": 4, "ids": ["A", "B", "C", "Z"]}
    assert own["divergent_prompt"] == {"count": 2, "ids": ["C", "Z"]}
    assert own["native_failure"] == {"count": 1, "ids": ["A"]}
    assert own["matching_prompts"] == 2 and own["comparable_outputs"] == 1
    assert backup["neither_called"] == {"count": 1, "ids": ["C"]}
    assert backup["reference_only_called"] == {"count": 1, "ids": ["Z"]}
    assert backup["trial_only_called"] == {"count": 1, "ids": ["A"]}
    assert backup["native_failure"] == {"count": 1, "ids": ["B"]}
    assert all(
        "raw" not in entry for _, decisions in (reference, trial) for entry in decisions.values()
    )
    reversed_report = compare(
        reference[0][::-1],
        dict(reversed(reference[1].items())),
        trial[0][::-1],
        dict(reversed(trial[1].items())),
        dict(reversed(targets.items())),
    )
    assert json.dumps(reversed_report) == json.dumps(report)


def test_cut_recovery_compares_parsed_arrays_and_control_includes_only_compatible_spacing():
    cuts = [_response(key, PREFIX + WHITESPACE, finish="limit", tokens=384) for key in "CBA"]
    controls = [
        _response("D", '{"hechos":[]\t,"intencion":[]}', finish="limit", tokens=384),
        _response("E", '{"hechos":[]\n\r,"intencion":[]}'),
        _response("F"),
    ]
    reference = _capture([*cuts, *controls], invalid="ABC", backup={"A": cuts[2]})
    reformatted_facts = json.dumps(json.loads(FACTS), sort_keys=True)
    trial = _capture(
        [
            _response("A", f'{{"hechos":{reformatted_facts},"intencion":[]}}'),
            _response("B"),
            _response("C", '{"hechos":['),
            _response("D", '{"hechos":[],"intencion":['),
            _response("E", "", finish="timeout"),
            _response("F"),
        ],
        invalid="CDE",
    )

    report = compare(*reference, *trial, dict.fromkeys("ABCDEF", {}))
    schema = report["fixed_schema"]

    assert report["by_trajectory"]["fixed"]["reference_separator_cut"] == {
        "count": 3,
        "ids": ["A", "B", "C"],
    }
    backup = report["by_trajectory"]["backup"]
    assert backup["reference_separator_cut"]["ids"] == ["A"]
    assert backup["noncomparable_reference_separator_cut"]["by_reason"][
        "reference_only_called"
    ] == {
        "count": 1,
        "ids": ["A"],
    }
    assert schema["recovered_after_reference_cut"] == {"count": 2, "ids": ["A", "B"]}
    assert schema["comparable_without_schema_after_reference_cut"] == {"count": 1, "ids": ["C"]}
    assert schema["facts_after_reference_cut"] == {
        "identical": {"count": 1, "ids": ["A"]},
        "changed": {"count": 1, "ids": ["B"]},
        "unavailable": {"count": 1, "ids": ["C"]},
    }
    assert schema["lost"] == {"count": 1, "ids": ["D"]}
    assert schema["unavailable_after_valid_reference"] == {"count": 1, "ids": ["E"]}
    assert schema["compatible_control"] == {
        "eligible": {"count": 2, "ids": ["D", "F"]},
        "altered_output": {"count": 1, "ids": ["D"]},
        "lost_schema": {"count": 1, "ids": ["D"]},
        "unavailable_schema": {"count": 0, "ids": []},
    }
    assert "synthetic" not in json.dumps(report)


def test_reference_cut_stays_visible_when_trial_times_out_or_changes_prompt():
    cut = _response("A", PREFIX + WHITESPACE, finish="limit", tokens=384)
    stable = _response("B")
    reference = _capture([cut, stable], invalid="A", backup={"A": cut})
    trial = _capture(
        [_response("A", VALID, finish="timeout"), _response("B", VALID, error="failed")],
        own={"A": _response("A", prompt="different history")},
    )

    report = compare(*reference, *trial, {"A": {}, "B": {}})

    for arm, reason in (
        ("fixed", "native_failure"),
        ("own", "divergent_prompt"),
        ("backup", "reference_only_called"),
    ):
        trajectory = report["by_trajectory"][arm]
        assert trajectory["reference_separator_cut"] == {"count": 1, "ids": ["A"]}
        assert trajectory["noncomparable_reference_separator_cut"]["by_reason"][reason] == {
            "count": 1,
            "ids": ["A"],
        }
    schema = report["fixed_schema"]
    assert schema["unavailable"]["ids"] == ["A", "B"]
    assert schema["unavailable_after_valid_reference"]["ids"] == ["B"]
    assert schema["recovered_after_reference_cut"]["ids"] == []
    assert schema["noncomparable_after_reference_cut"]["ids"] == ["A"]
    assert schema["facts_after_reference_cut"]["unavailable"]["ids"] == ["A"]
    assert schema["compatible_control"]["unavailable_schema"]["ids"] == ["B"]


@pytest.mark.parametrize(
    ("output", "finish"),
    [
        ('{"hechos":[]\t ,"intencion":[]}', "eog"),
        ('{"hechos":[]\n\r', "limit"),
        ('{"hechos":[]\n\r', "eog"),
        ('{"hechos":[]\n\r', "timeout"),
        ('{"hechos":[]\n\r', "error"),
        ('{"hechos":[]\n\r}', "limit"),
    ],
)
def test_rejects_impossible_trial_spacing_even_in_a_call_without_a_reference(output, finish):
    reference = _capture([_response("A")])
    trial = _capture(
        [_response("A")],
        backup={
            "A": _response(
                "A",
                output,
                prompt="trial backup",
                finish=finish,
                tokens=384,
                error="failed" if finish == "error" else None,
            )
        },
    )

    with pytest.raises(ValueError, match="invalid trial separator spacing: A"):
        compare(*reference, *trial, {"A": {}})


def test_trial_validation_allows_more_than_one_whitespace_in_other_positions():
    reference = _capture([_response("A")])
    accepted = '{\t  "hechos":  [\r\n]\t,\r\n "intencion": [   ]\n\n}\t\t'
    trial = _capture([_response("A", accepted)])

    report = compare(*reference, *trial, {"A": {}})

    assert report["by_trajectory"]["fixed"]["altered_output"]["ids"] == ["A"]


@pytest.mark.parametrize(
    ("output", "finish", "tokens"),
    [
        ('{"hechos":[]' + WHITESPACE[:-1], "limit", 384),
        ('{"hechos":[]' + WHITESPACE + "\u00a0", "limit", 384),
        ('{"hechos":[]' + WHITESPACE + ",", "limit", 384),
        ('{"hechos":[{"cita":"]"}' + WHITESPACE, "limit", 384),
        ('{"otro":{"hechos":[]' + WHITESPACE, "limit", 384),
        ('{"hechos":[NaN]' + WHITESPACE, "limit", 384),
        ('{"hechos":[]' + WHITESPACE, "limit", 383),
        ('{"hechos":[]' + WHITESPACE, "eog", 384),
    ],
)
def test_distinct_nonseparator_endings_are_not_cuts(output, finish, tokens):
    reference = _capture([_response("A", output, finish=finish, tokens=tokens)], invalid="A")
    trial = _capture([_response("A")])

    report = compare(*reference, *trial, {"A": {}})

    assert report["by_trajectory"]["fixed"]["reference_separator_cut"] == {"count": 0, "ids": []}


def test_matching_empty_array_is_a_cut_and_fixed_prompt_mismatch_is_rejected():
    reference = _capture(
        [_response("A", '{"hechos":[]' + WHITESPACE, finish="limit", tokens=384)], invalid="A"
    )
    trial = _capture([_response("A")])
    targets = {"A": {}}

    report = compare(*reference, *trial, targets)

    assert report["fixed_schema"]["facts_after_reference_cut"]["identical"]["ids"] == ["A"]
    with pytest.raises(ValueError, match="changed fixed prompt: A"):
        compare(*reference, *_capture([_response("A", prompt="different")]), targets)


def test_aligner_rejects_a_decision_for_an_unrelated_physical_response():
    reference = _capture([_response("A")])
    trial = _capture([_response("A")])
    trial[0][0]["output_tokens"] += 1

    with pytest.raises(ValueError, match="different response for A in fixed"):
        compare(*reference, *trial, {"A": {}})
