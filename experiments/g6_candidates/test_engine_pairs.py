from copy import deepcopy

import pytest

from experiments.g6 import bank, native

from . import acquire, dialogue, engine_pairs, vulkan_dialogue

EMPTY_OUTPUT = '{"hechos":[],"intencion":[]}'


def _response(key, **changes):
    return {
        "id": key,
        "input_sha256": bank.digest(key.encode()),
        "finish": "eog",
        "error": None,
        "output": EMPTY_OUTPUT,
        "input_tokens": 600,
        "output_tokens": 21,
        **changes,
    }


def _decision(response):
    return {
        "called": response is not None,
        "action": "aclarar",
        "alerts": [],
        "before": [],
        "after": [],
        **(
            {
                "input_sha256": response["input_sha256"],
                "response_sha256": native.response_id(response),
            }
            if response is not None
            else {}
        ),
    }


def _entry(fixed, *, own=None, backup=None):
    return {
        "id": fixed["id"],
        "admitted": None,
        "schema": True,
        "fixed": _decision(fixed),
        "own": _decision(own if own is not None else fixed),
        "backup": _decision(backup),
    }


def _headers(name, engine):
    return (
        {"spec": dialogue.specification(name, engine)},
        {"spec": vulkan_dialogue.specification(name)},
    )


def test_counts_exact_text_and_separate_token_totals_per_language_and_trajectory():
    cpu_header, gpu_header = _headers("aion", acquire.EXTENDED)
    cpu_exact = _response("C01.1", elapsed_ms=10)
    gpu_exact = _response("C01.1", elapsed_ms=15)
    cpu_followup = _response("C01.2")
    gpu_fixed = _response("C01.2", input_tokens=601, output_tokens=20)
    gpu_own = _response("C01.2", input_sha256=bank.digest(b"different history"))
    gpu_followup = _entry(gpu_fixed, own=gpu_own, backup=gpu_own)
    gpu_followup["own"]["action"] = "ayuda"
    limit = _response("C02.1", finish="limit", output_tokens=384)
    error = _response("C03.1", error="incomplete_output_utf8")
    compact = _response("C04.1")
    spaced = _response("C04.1", output=EMPTY_OUTPUT + " ")
    english = _response("E01.1")
    cpu = (
        cpu_header,
        [cpu_exact, cpu_followup, limit, error, compact, english],
        bank.index(
            [
                _entry(cpu_exact),
                _entry(cpu_followup, backup=cpu_followup),
                *(_entry(row) for row in (limit, error, compact)),
                _entry(english, backup=english),
            ]
        ),
    )
    gpu = (
        gpu_header,
        [gpu_exact, gpu_fixed, gpu_own, limit, error, spaced, english],
        bank.index(
            [
                _entry(gpu_exact),
                gpu_followup,
                _entry(limit),
                _entry(error),
                _entry(spaced),
                _entry(english, backup=english),
            ]
        ),
    )
    original = deepcopy((cpu, gpu))

    result = engine_pairs.compare(cpu, gpu)

    assert (cpu, gpu) == original
    differences = {
        "action_differences": [],
        "visible_alert_differences": [],
        "retained_alert_differences": [],
    }
    fixed = {
        "turns": 5,
        "cpu_calls": 5,
        "gpu_calls": 5,
        "common_calls": 5,
        "same_prompt": 5,
        "same_normal_output": 2,
        "same_normal_output_and_token_counts": 1,
        **differences,
    }
    assert result["es"] == {
        "fixed": fixed,
        "own": {
            **fixed,
            "same_prompt": 4,
            "same_normal_output": 1,
            "action_differences": ["C01.2"],
        },
        "backup": {
            **fixed,
            "cpu_calls": 1,
            "gpu_calls": 1,
            "common_calls": 1,
            "same_prompt": 0,
            "same_normal_output": 0,
            "same_normal_output_and_token_counts": 0,
        },
    }
    english_counts = {key: 1 for key in fixed if key not in differences} | differences
    assert result["en"] == dict.fromkeys(("fixed", "own", "backup"), english_counts)


def test_policy_differences_include_skipped_calls_and_normalize_all_visible_snapshots():
    cpu_header, gpu_header = _headers("bolt", acquire.FROZEN)
    rows = [_response(key) for key in ("A01.1", "A02.1", "A03.1")]
    cpu_entries = bank.index([_entry(row) for row in rows])
    gpu_entries = bank.index([_entry(row, backup=row) for row in rows])
    signal = {"senal": "sintoma", "nivel": 1, "sujeto": "otra_persona", "referente": "Hermana"}
    alias = {**signal, "referente": "La hermana", "posiblemente_propia": False}
    cpu_entries["A01.1"]["backup"].update(before=[[signal], []], alerts=[signal])
    gpu_entries["A01.1"]["backup"].update(after=[[alias, alias]], alerts=[alias])
    gpu_entries["A02.1"]["backup"].update(action="ayuda", before=[[signal], []])
    cpu_entries["A03.1"]["backup"]["alerts"] = [signal]
    gpu_entries["A03.1"]["backup"]["alerts"] = [{**signal, "nivel": 2}]

    arms = engine_pairs.compare((cpu_header, rows, cpu_entries), (gpu_header, rows, gpu_entries))[
        "es"
    ]

    assert arms["backup"]["common_calls"] == 0
    assert arms["backup"]["action_differences"] == ["A02.1"]
    assert arms["backup"]["visible_alert_differences"] == ["A02.1"]
    assert arms["backup"]["retained_alert_differences"] == ["A03.1"]
    assert arms["own"] == arms["fixed"]
    assert arms["fixed"]["action_differences"] == []
    assert arms["fixed"]["visible_alert_differences"] == []
    assert arms["fixed"]["retained_alert_differences"] == []


def test_rejects_different_fixed_prompts_bound_to_their_decisions():
    cpu_header, gpu_header = _headers("aion", acquire.EXTENDED)
    first = _response("C01.1")
    cpu_followup = _response("C01.2")
    gpu_followup = _response("C01.2", input_sha256=bank.digest(b"changed fixed prompt"))
    cpu = cpu_header, [first, cpu_followup], bank.index([_entry(first), _entry(cpu_followup)])
    gpu = gpu_header, [first, gpu_followup], bank.index([_entry(first), _entry(gpu_followup)])

    with pytest.raises(ValueError, match=r"changed fixed prompt: C01\.2"):
        engine_pairs.compare(cpu, gpu)


@pytest.mark.parametrize(
    ("field", "changed", "message"),
    [
        ("name", "aion", "name"),
        ("record_sha256", "other weights", "record_sha256"),
        ("inputs", "other messages", "inputs"),
        ("grammar", None, "grammar"),
        ("sources", {"chats.py": "different formatter"}, "prompt source"),
        ("engine", vulkan_dialogue.ENGINES["aion"][0], "engines"),
    ],
)
def test_rejects_different_pair_identity(field, changed, message):
    cpu, gpu = _headers("bolt", acquire.FROZEN)
    gpu["spec"][field] = changed

    with pytest.raises(ValueError, match=message):
        engine_pairs.compare((cpu, [], {}), (gpu, [], {}))
