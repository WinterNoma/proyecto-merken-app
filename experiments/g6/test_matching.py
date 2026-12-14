import json
from itertools import permutations, product

import pytest

from experiments.g6.matching import _maximum_matching, match_turn


def turn(*facts, intents=()):
    return {"hechos": list(facts), "intencion": list(intents), "acciones": []}


def fact(field, quote, *, polarity="afirma", attribution=None, kind="nuevo", value="presente"):
    result = {
        "campo": field,
        "cita": quote,
        "polaridad": polarity,
        "sujeto": "yo" if attribution is None else "otra_persona",
    }
    if attribution is not None:
        result["atribucion"] = attribution
    if kind is not None:
        result.update(tipo=kind, valor=value)
    return result


def test_maximum_matching_can_reassign_an_edge_under_every_order():
    graph = [[0, 1], [0]]
    for predicted_order, expected_order in product(permutations(range(2)), repeat=2):
        edges = [[expected_order[i] for i in graph[predicted]] for predicted in predicted_order]
        pairs = _maximum_matching(edges)
        assert len(pairs) == len(set(pairs.values())) == 2
        assert all(expected in edges[predicted] for expected, predicted in pairs.items())


@pytest.mark.parametrize(
    ("own_quote", "third_quote", "attribution"),
    [
        ("Yo tengo 19 años", "Ana tiene 42 años", "Ana"),
        ("Comenzó el lunes", "También comenzó el jueves", None),
    ],
)
def test_citation_fields_require_one_distinct_source(own_quote, third_quote, attribution):
    text = f"{own_quote}. {third_quote}."
    field = "edad_anos" if attribution is not None else "inicio"
    own = fact(field, own_quote, kind=None)
    other = fact(field, third_quote, kind=None, attribution=attribution)
    broad = ({**own, "cita": text}, {**other, "cita": text})
    for reference, predicted in product(permutations((own, other)), permutations(broad)):
        score = match_turn(text, turn(*reference), turn(*predicted))
        assert score["facts"] == {"tp": 0, "fp": 2, "fn": 2, "exact": False}
        assert score["ambiguous_evidence"] == score["literal"] == score["supported"] == 2
        assert score["value_errors"] == score["subject_errors"] == score["unsupported"] == 0
        assert json.loads(json.dumps(score)) == score
    good = match_turn(text, turn(own, other), turn(other, own))
    assert good["facts"] == {"tp": 2, "fp": 0, "fn": 0, "exact": True}
    assert good["ambiguous_evidence"] == 0


def test_citation_field_can_keep_extra_context_when_no_source_competes():
    expected = fact("edad_anos", "Yo tengo 19 años", kind=None)
    text = "Claro, Yo tengo 19 años."
    score = match_turn(text, turn(expected), turn({**expected, "cita": text}))
    assert score["facts"]["exact"] is True


@pytest.mark.parametrize(
    ("text", "first", "second"),
    [
        (
            "Mi vecina tiene 53 años y yo 28.",
            fact("edad_anos", "Mi vecina tiene 53 años", attribution="Mi vecina", kind=None),
            fact("edad_anos", "Mi vecina tiene 53 años y yo 28", kind=None),
        ),
        (
            "A Sol y Dani les empezó al amanecer.",
            fact("inicio", "A Sol y Dani les empezó al amanecer", attribution="Sol", kind=None),
            fact("inicio", "A Sol y Dani les empezó al amanecer", attribution="Dani", kind=None),
        ),
        (
            "No empezó el domingo sino el martes.",
            fact("inicio", "No empezó el domingo", polarity="niega", kind=None),
            fact("inicio", "No empezó el domingo sino el martes", kind=None),
        ),
    ],
)
def test_adjudicated_inclusive_or_shared_quotes_are_exact_in_either_order(text, first, second):
    for reference, predicted in product(permutations((first, second)), repeat=2):
        score = match_turn(text, turn(*reference), turn(*predicted))
        assert score["facts"] == {"tp": 2, "fp": 0, "fn": 0, "exact": True}
        assert score["supported"] == 2
        assert score["ambiguous_evidence"] == score["subject_errors"] == score["value_errors"] == 0

    broader = ({**first, "cita": text}, {**second, "cita": text})
    score = match_turn(text, turn(first, second), turn(*broader))
    assert score["facts"] == {"tp": 0, "fp": 2, "fn": 2, "exact": False}
    assert score["ambiguous_evidence"] == 2


def test_literal_attribution_is_still_wrong_if_inclusive_and_short_cites_are_swapped():
    text = "Mi vecina tiene 53 años y yo 28."
    foreign = fact("edad_anos", "Mi vecina tiene 53 años", attribution="Mi vecina", kind=None)
    own = fact("edad_anos", "Mi vecina tiene 53 años y yo 28", kind=None)
    swapped = ({**foreign, "cita": own["cita"]}, {**own, "cita": foreign["cita"]})
    score = match_turn(text, turn(foreign, own), turn(*swapped))
    assert score["facts"] == {"tp": 0, "fp": 2, "fn": 2, "exact": False}
    assert score["subject_errors"] == 2


def test_shared_structured_quotes_are_exact_only_for_the_annotated_values():
    text = "Ana y Bea informan dolor a la izquierda y derecha, respectivamente."
    left = fact("zona", text, attribution="Ana", value="izquierda")
    right = fact("zona", text, attribution="Bea", value="derecha")
    good = match_turn(text, turn(left, right), turn(right, left))
    assert good["facts"]["exact"] is True
    assert good["ambiguous_evidence"] == 0

    swapped = ({**left, "valor": "derecha"}, {**right, "valor": "izquierda"})
    wrong = match_turn(text, turn(left, right), turn(*swapped))
    assert wrong["facts"] == {"tp": 0, "fp": 2, "fn": 2, "exact": False}
    assert wrong["ambiguous_evidence"] == 2


def test_fact_and_intent_duplicates_do_not_get_multiple_true_positives():
    nausea = fact("nausea", "Tuve náuseas")
    follow = {"tipo": "seguir", "cita": "continúa"}
    score = match_turn(
        "Tuve náuseas, continúa.",
        turn(nausea, intents=(follow,)),
        turn(nausea, nausea, intents=(follow, follow)),
    )
    assert score["facts"] == score["intents"] == {"tp": 1, "fp": 1, "fn": 0, "exact": False}
    assert score["fields"] == {"nausea": {"tp": 1, "fp": 1, "fn": 0}}
    assert score["kinds"] == {"seguir": {"tp": 1, "fp": 1, "fn": 0}}
    assert score["polarities"] == {"afirma": {"tp": 1, "fp": 1, "fn": 0}}
    assert score["unsupported"] == 0


@pytest.mark.parametrize(
    ("field", "full", "partial"),
    [
        ("inicio", "Empezó a las cinco y media", "Empezó a las cinco"),
        ("intensidad", "Dije 6 de 10", "Dije 6"),
        ("tiempo_hasta_pico", "Llegó al máximo en 1 minuto y medio", "en 1 minuto"),
        ("traumatismo", "No me golpeé ayer", "me golpeé ayer"),
        ("edad_anos", "Sara tiene treinta años", "tiene treinta años"),
    ],
)
def test_partial_literal_field_quotes_keep_location_but_lose_exactness(field, full, partial):
    polarity = "niega" if field == "traumatismo" else "afirma"
    attribution = "Sara" if field == "edad_anos" else None
    expected = fact(field, full, kind=None, polarity=polarity, attribution=attribution)
    score = match_turn(full, turn(expected), turn({**expected, "cita": partial}))
    assert score["facts"] == {"tp": 0, "fp": 1, "fn": 1, "exact": False}
    assert score["fact_citations"] == {"cited": 1, "literal": 1}
    assert score["supported"] == score["value_errors"] == 1


def test_literal_field_quote_cannot_match_inside_a_different_number():
    text = "Edad: 32. Código: 132."
    expected = fact("edad_anos", "32", kind=None)
    predicted = fact("edad_anos", "132", kind=None)
    score = match_turn(text, turn(expected), turn(predicted))
    assert score["facts"]["tp"] == 0
    assert score["literal"] == score["unsupported"] == 1


@pytest.mark.parametrize(
    ("field", "content", "unrelated"),
    [
        ("tiempo_hasta_pico", "5 minutos", "1,5 minutos"),
        ("tiempo_hasta_pico", "5 minutos", "1.5 minutos"),
        ("edad_anos", "32", "32,5"),
        ("edad_anos", "32", "-32"),
        ("edad_anos", "32", "+32"),
        ("edad_anos", "32", "−32"),
        ("edad_anos", "32", "＋32"),
        ("intensidad", "5", "1/5"),
        ("intensidad", "5", "5/10"),
        ("intensidad", "5", "5 / 10"),
        ("intensidad", "5", "1⁄5"),
    ],
)
def test_numeral_boundary_rejects_prefix_or_suffix_inside_a_different_value(
    field, content, unrelated
):
    text = f"Informé {content}. El código que miré era {unrelated}."
    expected = fact(field, content, kind=None)
    good = match_turn(text, turn(expected), turn(expected))
    wrong = match_turn(text, turn(expected), turn({**expected, "cita": unrelated}))
    assert good["facts"]["exact"] is True
    assert wrong["facts"] == {"tp": 0, "fp": 1, "fn": 1, "exact": False}
    assert wrong["literal"] == wrong["unsupported"] == 1


@pytest.mark.parametrize("duration", ["1,5 minutos", "1.5 minutos", "1/5 de minuto"])
def test_a_complete_duration_with_a_numeral_separator_still_matches(duration):
    text = f"Llegó al máximo en {duration}."
    expected = fact("tiempo_hasta_pico", duration, kind=None)
    score = match_turn(text, turn(expected), turn(expected))
    assert score["facts"]["exact"] is True
    assert score["value_errors"] == score["unsupported"] == 0


def test_fact_semantics_can_match_despite_nonliteral_quotation():
    expected = fact("luz", "Me molestó la luz")
    predicted = {**expected, "cita": "Me molestó la luces"}
    score = match_turn("Me molestó la luz.", turn(expected), turn(predicted))
    assert score["facts"]["exact"] is True
    assert score["fact_citations"] == {"cited": 1, "literal": 0}
    assert score["unsupported"] == 1


def test_a_literal_word_fragment_without_a_complete_word_is_unsupported():
    expected = fact("nausea", "Sentí náuseas")
    score = match_turn("Sentí náuseas.", turn(expected), turn({**expected, "cita": "áusea"}))
    assert score["literal"] == score["unsupported"] == 1


def test_attribution_normalizes_case_nfc_and_whitespace_but_keeps_accents():
    quote = "A\u0301NGELA   SOL (Ángela Sol) tuvo fiebre"
    expected = fact("fiebre", quote, attribution="Ángela Sol")
    normalized = fact("fiebre", quote, attribution="A\u0301NGELA   SOL")
    changed = fact("fiebre", quote, attribution="Angela Sol")
    assert match_turn(quote, turn(expected), turn(normalized))["facts"]["exact"] is True
    score = match_turn(quote, turn(expected), turn(changed))
    assert score["facts"]["exact"] is False
    assert score["subject_errors"] == 1


def test_swapping_citations_between_people_is_an_attribution_error_for_each_fact():
    own = fact("fiebre", "Yo tengo fiebre")
    third = fact("fiebre", "Rita tiene fiebre", attribution="Rita")
    score = match_turn(
        "Yo tengo fiebre y Rita tiene fiebre.",
        turn(own, third),
        turn({**own, "cita": third["cita"]}, {**third, "cita": own["cita"]}),
    )
    assert score["facts"]["tp"] == 2
    assert score["subject_errors"] == 2
    assert score["unsupported"] == 0


def test_values_present_only_for_other_people_are_attribution_errors_even_with_own_cites():
    text = "Ana refiere dolor a la izquierda. Bea refiere dolor a la derecha."
    left = fact("zona", "Ana refiere dolor a la izquierda", attribution="Ana", value="izquierda")
    right = fact("zona", "Bea refiere dolor a la derecha", attribution="Bea", value="derecha")
    swapped = ({**left, "valor": "derecha"}, {**right, "valor": "izquierda"})
    for reference, predicted in product(permutations((left, right)), permutations(swapped)):
        score = match_turn(text, turn(*reference), turn(*predicted))
        assert score["facts"] == {"tp": 0, "fp": 2, "fn": 2, "exact": False}
        assert score["subject_errors"] == score["supported"] == 2
        assert score["value_errors"] == score["ambiguous_evidence"] == score["unsupported"] == 0


def test_unsupported_value_with_an_anchored_cite_is_distinct_from_article_only_overlap():
    text = "Ana refiere dolor a la izquierda."
    expected = fact(
        "zona", "Ana refiere dolor a la izquierda", attribution="Ana", value="izquierda"
    )
    invented = {**expected, "valor": "frente"}
    article = {**invented, "cita": "la"}
    score = match_turn(text, turn(expected), turn(invented, article))
    assert score["supported"] == score["value_errors"] == score["unsupported"] == 1
    assert score["subject_errors"] == score["polarity_errors"] == score["ambiguous_evidence"] == 0


def test_a_repeated_partial_citation_without_one_comparable_value_is_ambiguous():
    text = "Dolor a la izquierda ahora. Dolor a la derecha antes."
    first = fact("zona", "Dolor a la izquierda ahora", value="izquierda")
    second = fact("zona", "Dolor a la derecha antes", value="derecha")
    score = match_turn(text, turn(first, second), turn({**first, "cita": "Dolor"}))
    assert score["facts"]["tp"] == 1
    assert score["supported"] == score["ambiguous_evidence"] == 1
    assert score["subject_errors"] == score["value_errors"] == score["unsupported"] == 0


def test_polarity_and_subject_errors_are_disjoint_from_invention():
    text = "Silvia niega náuseas. El manual menciona náuseas."
    expected = fact("nausea", "Silvia niega náuseas", polarity="niega", attribution="Silvia")
    polarity = {**expected, "polaridad": "afirma"}
    subject = {**polarity, "sujeto": "yo"}
    foreign = {**expected, "cita": "El manual menciona náuseas"}
    absent_field = {**expected, "campo": "vomitos"}
    score = match_turn(text, turn(expected), turn(polarity, subject, foreign, absent_field))
    assert score["polarity_errors"] == score["subject_errors"] == 1
    assert score["supported"] == score["unsupported"] == 2
    assert score["polarities"] == {
        "afirma": {"tp": 0, "fp": 2, "fn": 0},
        "niega": {"tp": 1, "fp": 1, "fn": 0},
    }


def test_absence_is_not_a_negated_or_uncertain_fact():
    text = "No tengo fiebre. No sé si eran náuseas."
    fever = fact("fiebre", "No tengo fiebre", polarity="niega")
    nausea = fact("nausea", "No sé si eran náuseas", polarity="incierto", value=None)
    assert match_turn(text, turn(fever, nausea), turn())["facts"] == {
        "tp": 0,
        "fp": 0,
        "fn": 2,
        "exact": False,
    }
    assert match_turn(text, turn(fever, nausea), turn(nausea, fever))["facts"]["exact"] is True
    wrong_value = {**nausea, "valor": "presente"}
    assert match_turn(text, turn(nausea), turn(wrong_value))["facts"]["tp"] == 0


def test_value_and_correction_participate_in_exactness():
    text = "Rectifico, fue del lado derecho."
    expected = fact("zona", text, kind="rectifica", value="derecha")
    score = match_turn(
        text,
        turn(expected),
        turn({**expected, "tipo": "nuevo"}, {**expected, "valor": "izquierda"}),
    )
    assert score["facts"] == {"tp": 0, "fp": 2, "fn": 1, "exact": False}
    assert score["supported"] == 2
    assert score["value_errors"] == 1
    assert score["unsupported"] == score["subject_errors"] == score["polarity_errors"] == 0


def test_intent_scope_matters_and_null_other_citation_is_excluded():
    text = "Ahora solo regístralo. ¿Puedes cerrar la puerta?"
    register = {"tipo": "solo_registrar", "cita": "Ahora solo regístralo", "alcance": "ahora"}
    other = {"tipo": "otra", "cita": None}
    score = match_turn(
        text,
        turn(intents=(register, other)),
        turn(intents=(other, {**register, "alcance": "despues"})),
    )
    assert score["intents"] == {"tp": 1, "fp": 1, "fn": 1, "exact": False}
    assert score["kinds"] == {
        "solo_registrar": {"tp": 0, "fp": 1, "fn": 1},
        "otra": {"tp": 1, "fp": 0, "fn": 0},
    }
    assert score["intent_citations"] == {"cited": 1, "literal": 1}
    assert score["cited"] == score["literal"] == 1


@pytest.mark.parametrize("has_expected", [False, True])
def test_invalid_prediction_ignores_partial_output_and_never_gets_turn_credit(has_expected):
    nausea = fact("nausea", "Tuve náuseas")
    follow = {"tipo": "seguir", "cita": "continúa"}
    reference = turn(nausea, intents=(follow,)) if has_expected else turn()
    score = match_turn("Tuve náuseas, continúa.", reference, {}, valid=False)
    assert (
        score["facts"]
        == score["intents"]
        == {
            "tp": 0,
            "fp": 0,
            "fn": int(has_expected),
            "exact": False,
        }
    )
    assert score["cited"] == score["literal"] == 0


def test_valid_empty_turn_is_exact_even_when_other_properties_differ():
    score = match_turn("Hola.", turn(), {**turn(), "alarmas": ["dummy"], "acciones": ["resumen"]})
    assert score["facts"] == score["intents"] == {"tp": 0, "fp": 0, "fn": 0, "exact": True}
    assert score["fields"] == score["kinds"] == score["polarities"] == {}
