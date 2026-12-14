import pytest

from experiments.g6.bank import encoded
from experiments.g6.reach import _read_decisions, analyze


def decision(action: str = "preguntar_forma_inicio", *, called: bool = False) -> dict:
    return {"action": action, "called": called, "alerts": [], "before": [], "after": []}


def test_ceiling_excludes_first_call_and_later_uncalled_turns_in_each_episode():
    targets = dict.fromkeys(
        ("N01.1", "N01.2", "N01.3", "N02.1", "E01.1", "E02.1"), {"acciones": ["ayuda"]}
    )
    targets["N01.1"] = {"acciones": ["ayuda", "resumen"]}
    rules = dict.fromkeys(targets, decision())
    rules["N01.1"] = decision("resumen")
    rules["E02.1"] = decision("ayuda")
    backup = {
        **rules,
        "N01.2": decision("resumen", called=True),
        "N01.3": decision("resumen"),
        "E01.1": decision("resumen", called=True),
    }
    other = {
        **backup,
        "N01.2": decision("ayuda", called=True),
        "N01.3": decision("ayuda", called=True),
    }
    result = analyze(targets, rules, {"first": backup, "second": other})
    assert result["es"] == {
        "turns": 4,
        "prefix_turns": 2,
        "expected_help": 4,
        "unavoidable_action_errors": 1,
        "unavoidable_help_omissions": 2,
        "max_correct_actions": 3,
        "max_true_help": 2,
        "first_call_by_episode": {"N01": "N01.2", "N02": None},
        "action_error_ids": ["N02.1"],
        "help_omission_ids": ["N01.1", "N02.1"],
    }
    assert result["en"] == {
        "turns": 2,
        "prefix_turns": 1,
        "expected_help": 2,
        "unavoidable_action_errors": 0,
        "unavoidable_help_omissions": 0,
        "max_correct_actions": 2,
        "max_true_help": 2,
        "first_call_by_episode": {"E01": "E01.1", "E02": None},
        "action_error_ids": [],
        "help_omission_ids": [],
    }


def test_different_first_call_is_rejected_even_with_equal_earlier_decisions():
    targets = dict.fromkeys(("N01.1", "N01.2"), {"acciones": ["ayuda"]})
    rules = dict.fromkeys(targets, decision())
    first = {**rules, "N01.1": decision(called=True)}
    second = {**rules, "N01.2": decision(called=True)}
    with pytest.raises(ValueError, match=r"first call differs at N01: .*N01\.1.*N01\.2"):
        analyze(targets, rules, {"first": first, "second": second})


def test_same_action_with_changed_pre_call_trace_is_rejected():
    targets = dict.fromkeys(("N01.1",), {"acciones": ["ayuda"]})
    rules = {"N01.1": decision("resumen")}
    backup = {"N01.1": {**rules["N01.1"], "after": [[]]}}
    with pytest.raises(ValueError, match=r"differs from rules before first call at N01\.1"):
        analyze(targets, rules, {"model": backup})


def test_projection_requires_unique_ids_and_full_coverage_even_after_first_call(tmp_path):
    targets = dict.fromkeys(("N01.1", "N01.2"), {"acciones": ["ayuda"]})
    rules = dict.fromkeys(targets, decision())
    path = tmp_path / "model.jsonl"
    first = encoded({"id": "N01.1", "backup": decision(called=True)}) + "\n"
    path.write_text(first + first, encoding="utf-8")
    with pytest.raises(ValueError, match="duplicate id"):
        _read_decisions(path, "backup")
    path.write_text(first, encoding="utf-8")
    with pytest.raises(ValueError, match=r"missing=\['N01\.2'\]"):
        analyze(targets, rules, {"model": _read_decisions(path, "backup")})
