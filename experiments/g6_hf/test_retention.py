import pytest

from experiments.g6.bank import encoded
from experiments.g6_hf import pair_scores, retention, score


def _example(quote, attribution):
    text = "Tengo fiebre. Mi tía niega fiebre."
    second = text.index("Mi tía")
    case = pair_scores.Case(
        text,
        (
            pair_scores.Reference(("fiebre", "yo", "afirma"), 0, second - 2),
            pair_scores.Reference(("fiebre", "otra_persona", "niega"), second, len(text) - 1),
        ),
    )
    facts = [
        dict(
            campo="fiebre",
            sujeto="yo",
            polaridad="afirma",
            valor="presente",
            cita="Tengo fiebre",
            tipo="nuevo",
        ),
        dict(
            campo="fiebre",
            sujeto="otra_persona",
            atribucion=attribution,
            polaridad="niega",
            valor="presente",
            cita=quote,
            tipo="nuevo",
        ),
    ]
    output = encoded({"hechos": facts, "intencion": []})
    row = dict(output=output, output_tokens=110, finish="eog")
    measured, _ = score.replay_one({"id": "toy", "text": text}, row)
    return case, output, measured


@pytest.mark.parametrize(
    ("quote", "role", "reason"),
    [
        ("Mi tía no tiene fiebre", "Mi tía", "quote_only"),
        ("Mi tía niega fiebre", "otra tía", "attribution_only"),
        ("No tiene fiebre", "otra tía", "both"),
    ],
)
def test_distinct_reasons_at_literal_gate(quote, role, reason):
    item = _example(quote, role)
    counts = retention._row(*item)
    assert counts["raw_exact_turns"] == counts["literal"] == counts[reason] == 1
    assert counts["raw"] == 2
    assert counts["raw_both_supported"] == int(reason == "attribution_only")
    assert counts["admitted_both_supported"] == 0


def test_outside_the_raw_exact_subset_and_changed_admission():
    case, output, predictions = _example("Mi tía niega fiebre", "Mi tía")
    assert not retention._row(case, output, {**predictions, "raw": []})
    with pytest.raises(ValueError, match="admitted facts"):
        retention._row(case, output, {**predictions, "admitted": None})
