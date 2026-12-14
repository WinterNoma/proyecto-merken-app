import json

import pytest

from experiments.g6 import bank
from experiments.g6_hf.pair_scores import Case, Reference

from . import nuextract, protocol, span_scores, trace


def test_equal_words_are_different_occurrences_and_swapping_scope_loses_both():
    text = "Tengo tos. Ella niega tos."
    first = text.index("tos")
    second = text.rindex("tos")
    case = Case(
        text,
        (
            Reference(("c", "yo", "afirma"), 0, first + 3),
            Reference(("c", "otra_persona", "niega"), text.index("Ella"), second + 3),
        ),
    )
    refs = span_scores._expected(case, "tos")
    left, right = (first, first + 3), (second, second + 3)
    assert refs == {left: "outside_scope", right: "negation_scope"}
    assert span_scores._compare([left, left], refs) == dict(cases=1, tp=1, fp=1, fn=1, exact=0)
    assert span_scores._compare([right, left], refs)["exact"] == 1
    assert span_scores._compare([(first, first + 4)], refs)["tp"] == 0
    swapped = [(second, "outside_scope"), (first, "negation_scope")]
    scores = span_scores._scope_counts({"case": swapped}, {"case": refs})
    assert (
        scores["overall"]
        == scores["mixed"]
        == dict(cases=1, mentions=2, covered=2, extra=0, correct=0, exact=0)
    )
    assert scores["confusion"]["negation_scope"]["outside_scope"] == 1


def test_missing_classification_reduces_coverage_and_extra_offsets_never_compensate():
    data = {"case": {(4, 9): "uncertainty_scope"}}
    scores = span_scores._scope_counts({"case": [(9, "uncertainty_scope")]}, data)
    assert scores["simple"]["covered"] == 0
    assert scores["simple"]["extra"] == 1
    assert scores["confusion"]["uncertainty_scope"]["absent"] == 1
    with pytest.raises(ValueError, match="repeated"):
        span_scores._scope_counts({"case": [(4, "outside_scope")] * 2}, data)
    with pytest.raises(ValueError, match="unaligned|missing"):
        span_scores._scope_counts({}, data)


def test_verbatim_lists_keep_missing_or_uncodable_citations_in_the_denominator():
    groups = {name: [] for name, *_ in nuextract._GROUPS}
    groups[next(iter(groups))] = ["tos", "fiebre", "náuseas y fiebre"]
    out = json.dumps(groups)
    limited = dict(output=out, finish="limit", error=None)
    assert [r["campo"] for r in span_scores._extracted(limited)] == [
        "unmapped",
        "fiebre",
        "unmapped",
    ]
    assert span_scores._extracted({**limited, "output": out[:-1]}) is None
    assert span_scores._extracted({**limited, "error": "incomplete_output_utf8"}) is None
    assert span_scores._extracted({**limited, "error": "timeout", "finish": "timeout"}) is None


def test_reject_invalid_spans_and_class_order_lengths():
    for bad in ([(0, 2)], [[True, 1]], [[2, 1]], [[0, 5]]):
        with pytest.raises(ValueError, match="offsets"):
            trace._validate_answers("gliner", {"text": "hola"}, bad)
    for bad in ([], ["invented"], ["negation_scope", "outside_scope"]):
        with pytest.raises(ValueError, match="labels"):
            trace._validate_answers("scope", {"spans": [(0, 2)]}, bad)


def test_lexical_bridge_marks_complete_original_words_across_normalizations(tmp_path, monkeypatch):
    text = "No tuve na\u0301useas, ella sí tuvo náuseas. Otro dolor-tensión."
    path = tmp_path / "terminos.jsonl"
    path.write_text('{"term":"náuseas"}\n{"term":"dolor"}\n', encoding="utf8")
    monkeypatch.setattr(protocol, "TERMS", bank.file_digest(path))
    [req] = protocol.payloads("scope", [{"text": text}], tmp_path)
    left, right = text.index("na"), text.index("ná")
    assert req["spans"] == [(left, left + 8), (right, right + 7)]
    case = Case(
        text,
        (
            Reference(("nausea", "yo", "niega"), 0, left + 8),
            Reference(("nausea", "otra_persona", "afirma"), text.index("ella"), right + 7),
        ),
    )
    assert span_scores._expected(case, "náuseas") == {
        (left, left + 8): "negation_scope",
        (right, right + 7): "outside_scope",
    }
