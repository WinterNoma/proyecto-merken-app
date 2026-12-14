import json

import pytest

from experiments.g6_candidates.nuextract import parse, prompt

GROUP_KEYS = (
    "Síntomas que el hablante afirma tener",
    "Síntomas que el hablante niega tener",
    "Síntomas que el hablante menciona como posibles en sí mismo",
    "Síntomas que se afirma que tiene otra persona",
    "Síntomas que se niega que tenga otra persona",
    "Síntomas que el hablante menciona como posibles en otra persona",
)
TEXT = "  Hoy noto hormigueo.\n Mi vecino niega dolor en el brazo.  "


def test_tiny_uses_official_raw_frame_and_empty_arrays():
    template = json.dumps(dict.fromkeys(GROUP_KEYS, []), indent=4, ensure_ascii=False)

    assert prompt("nuextract-tiny", TEXT) == (
        f"<|input|>\n### Template:\n{template}\n### Text:\n{TEXT}\n\n<|output|>"
    )


def test_v2_uses_official_extraction_chat_frame_and_verbatim_arrays():
    template = json.dumps(
        dict.fromkeys(GROUP_KEYS, ["verbatim-string"]), indent=4, ensure_ascii=False
    )

    assert prompt("nuextract2", TEXT) == (
        "<|im_start|>system\nYou are NuExtract, an information extraction tool created by NuMind."
        "<|im_end|>\n<|im_start|>user\n"
        f"# Template:\n{template}\n# Context:\n{TEXT.strip()}<|im_end|>\n<|im_start|>assistant\n"
    )


def test_unknown_variant_is_rejected():
    with pytest.raises(ValueError, match="Variante"):
        prompt("nuextract-unknown", TEXT)


def test_parse_preserves_quotes_subject_polarity_and_multiplicity():
    output = json.dumps(
        {
            GROUP_KEYS[5]: ["náuseas"],
            GROUP_KEYS[4]: ["dolor en el brazo"],
            GROUP_KEYS[3]: ["ardor"],
            GROUP_KEYS[2]: ["comezón"],
            GROUP_KEYS[1]: ["ardor"],
            GROUP_KEYS[0]: ["  hormigueo ", "vértigo", "vértigo"],
        },
        ensure_ascii=True,
    )

    assert parse(output) == [
        ("  hormigueo ", "yo", "afirma"),
        ("vértigo", "yo", "afirma"),
        ("vértigo", "yo", "afirma"),
        ("ardor", "yo", "niega"),
        ("comezón", "yo", "incierto"),
        ("ardor", "otra_persona", "afirma"),
        ("dolor en el brazo", "otra_persona", "niega"),
        ("náuseas", "otra_persona", "incierto"),
    ]


def test_parse_allows_empty_lists_and_json_whitespace():
    assert parse("\n " + json.dumps(dict.fromkeys(GROUP_KEYS, [])) + "\r\n") == []


@pytest.mark.parametrize("fragment", [None, "hormigueo", [""], [" \t"], [True], ["\ud800"]])
def test_parse_rejects_malformed_groups(fragment):
    output = dict.fromkeys(GROUP_KEYS, [])
    output[GROUP_KEYS[2]] = fragment

    with pytest.raises(ValueError):
        parse(json.dumps(output))


@pytest.mark.parametrize("malformation", ["missing", "unknown", "duplicate", "object_expected"])
def test_parse_requires_exactly_six_unique_group_keys(malformation):
    output = dict.fromkeys(GROUP_KEYS, [])
    if malformation == "missing":
        output.pop(GROUP_KEYS[0])
    if malformation == "unknown":
        output["Otra clave"] = []

    serialized = json.dumps(output)
    if malformation == "duplicate":
        serialized = serialized[:-1] + ", " + json.dumps(GROUP_KEYS[0]) + ": []}"
    if malformation == "object_expected":
        serialized = f"[{serialized}]"

    with pytest.raises(ValueError):
        parse(serialized)


def test_parse_rejects_wrapped_or_truncated_responses():
    output = json.dumps(dict.fromkeys(GROUP_KEYS, []))
    for malformed in (f"```json\n{output}\n```", f"{output}<|im_end|>", output[:-1]):
        with pytest.raises(ValueError):
            parse(malformed)
