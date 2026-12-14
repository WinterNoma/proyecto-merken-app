import json

import pytest

from experiments.g6.bank import SETS, SIZES
from experiments.g6.overlap import (
    CASE_COUNTS,
    INPUTS,
    Document,
    classify,
    make_units,
    matches,
    read_bank,
    read_new,
    read_training,
    read_v2_training,
    rust_inputs,
)


def test_training_takes_only_first_user_literal(tmp_path):
    source = "sample.jsonl"
    row = {"sistema": "system", "accion": "label"}
    texts = ('línea\ncon "comillas"', "posible…recorte")
    rows = [
        row | {"entrada": f'Mensaje del usuario: {json.dumps(message)}\nUsuario: "old memory"'}
        for message in texts
    ]
    (tmp_path / source).write_text("\n".join(map(json.dumps, rows)), encoding="utf-8")

    documents, exclusions = read_training(tmp_path, source)

    assert tuple(document.turns[0] for document in documents) == texts
    assert not exclusions


def test_v2_overlap_checks_the_original_behind_a_clipped_prompt(tmp_path):
    source = "sample.jsonl"
    original = "abcdefghijkl following the whole synthetic observation xyzABC"
    clipped = "abcdefghijkl…xyzABC"
    rows = [
        {
            "caso": "example",
            "turno": 2,
            "entrada": f'Usuario: {json.dumps(clipped)}\nMemory: "old"',
        },
        {"caso": "example", "turno": 1, "entrada": 'Usuario: "unchanged"'},
    ]
    (tmp_path / source).write_text("\n".join(map(json.dumps, rows)), encoding="utf-8")
    selected, counts = read_v2_training(tmp_path, source, {"example": ["unchanged", original]})

    current = make_units([Document("new.jsonl", "new", (original,))])["turn"]
    historical = make_units(selected)["turn"]
    prompt_view = make_units([Document(source, "clipped", (clipped,))])["turn"]
    assert matches(current, prompt_view)["matched_g6_units"] == 0
    assert matches(current, historical)["counts_by_pair"]["exact"] == 1
    assert counts == {
        "resolved_originals": 2,
        "exact_prompt_literals": 1,
        "verified_truncated_prompt_literals": 1,
        "orphan_rows": 0,
        "unexpected_prompt_drift": 0,
    }


@pytest.mark.parametrize(
    ("turn", "literal", "reason"),
    [(0, "synthetic", "No v2 original"), (1, "unexpected…text", "differs from its original")],
)
def test_v2_alignment_rejects_orphans_and_false_clipping(tmp_path, turn, literal, reason):
    source = "sample.jsonl"
    row = {"caso": "example", "turno": turn, "entrada": f"Usuario: {json.dumps(literal)}"}
    (tmp_path / source).write_text(json.dumps(row), encoding="utf-8")

    with pytest.raises(ValueError, match=reason):
        read_v2_training(tmp_path, source, {"example": ["synthetic"]})


@pytest.mark.parametrize(
    ("defect", "reason"),
    [("missing", "batches differ"), ("id", "Unaligned G6 episode IDs"), ("turn", "Expected 24")],
)
def test_g6_reader_rejects_an_incomplete_bank(tmp_path, defect, reason):
    bank = tmp_path / INPUTS
    bank.mkdir(parents=True)
    for batch in SETS:
        if batch == "C" and defect == "missing":
            continue
        rows = [
            {"id": f"{batch}{number:02}", "group": "synthetic", "turns": [{"text": "invented"}]}
            for number in range(1, CASE_COUNTS[batch] + 1)
        ]
        rows[0]["turns"].extend({"text": "invented"} for _ in range(SIZES[batch] - len(rows)))
        if batch == "C" and defect == "id":
            rows[0]["id"] = "C99"
        if batch == "C" and defect == "turn":
            rows[0]["turns"].pop()
        (bank / f"{batch}.jsonl").write_text("\n".join(map(json.dumps, rows)), encoding="utf-8")

    with pytest.raises(ValueError, match=reason):
        read_new(tmp_path)


def test_dialogue_uses_only_ordered_user_turns_and_keeps_prefix(tmp_path):
    source = "sample.json"
    rows = [
        {
            "id": "ordered",
            "prefijo": [{"texto": "Observation one", "accion": "menu output"}],
            "turnos": [{"texto": "Observation two", "hechos": ["label"]}],
        }
    ]
    (tmp_path / source).write_text(json.dumps(rows), encoding="utf-8")
    original = read_bank(tmp_path, source)[0]
    reversed_order = Document(source, "reverse", tuple(reversed(original.turns)))
    dialogue, reversed_dialogue = make_units([original, reversed_order])["dialogue"]

    assert original.turns == ("Observation one", "Observation two")
    assert classify(dialogue, reversed_dialogue) is None


def test_rust_inputs_only_select_interpreter_arguments_and_test_input_fields():
    source = """
    let p = assert_valid("direct user input");
    assert_eq!(expected, "expected quote");
    for txt in ["first inline", "second inline"] {
        let p = assert_valid(txt);
    }
    let sweep = [
        "brackets within [the input]",
    ];
    for (text, indicator, expected) in [
        (
            "first field",
            Indicator::Sample,
            json!({"key": "expected value"}),
        ),
    ] {
        let p = assert_valid(text);
    }
"""

    assert rust_inputs(source.lstrip("\n")) == [
        (1, "direct user input"),
        (3, "first inline"),
        (3, "second inline"),
        (7, "brackets within [the input]"),
        (11, "first field"),
    ]


def test_normalization_similarity_and_c_group_repetitions():
    source = f"{INPUTS}/C.jsonl"
    values = [
        (source, "c1", "CANCIÓN\tDEL ENSAYO", "group-one"),
        (source, "c2", "cancio\u0301n del ensayo", "group-one"),
        (source, "c3", "cancion del ensayo", "group-two"),
        ("old.json", "prior", "cancion del ensayo final", None),
        ("old.json", "punctuation", "7,2", None),
        ("old.json", "decimal", "7.2", None),
        ("old.json", "related", "la campana del taller suena a las siete", None),
        ("old.json", "variant", "la campana del taller suena a las nueve", None),
    ]
    turns = make_units(
        [Document(path, id_, (value,), group) for path, id_, value, group in values]
    )["turn"]

    assert classify(turns[0], turns[1]) == ("exact", 1.0)
    assert classify(turns[1], turns[2]) == ("exact_without_accents", 1.0)
    assert classify(turns[2], turns[3]) is None
    assert classify(turns[4], turns[5]) is None
    assert classify(turns[6], turns[7])[0] == "near"
    internal = matches(turns[:3])
    assert [match["repetition_in_same_c_group"] for match in internal["matches"]] == [
        True,
        False,
        False,
    ]
    assert "ensayo" not in json.dumps(internal)
