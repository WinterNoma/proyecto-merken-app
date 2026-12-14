import pytest

from experiments.extraccion.alarmas import cargar_catalogo
from experiments.extraccion.contrato import leer_extraccion
from experiments.g6.bank import (
    BANK,
    SETS,
    SIZES,
    encoded,
    episodes,
    index,
    labels,
    turns,
    verify_files,
)


def alarm_key(alarm):
    return (alarm["senal"], alarm["sujeto"], alarm["referente"], alarm["nivel"])


@pytest.mark.parametrize("batch", SETS)
def test_complete_bank(batch):
    cases = episodes(batch)
    index(cases)
    messages = turns(batch)
    gold = labels(batch)
    assert len(messages) == SIZES[batch]
    assert all(0 < len(t) <= 160 for t in messages.values())
    previous = set()
    for key, text in messages.items():
        entry = gold[key]
        assert entry["id"] == key
        if key.endswith(".1"):
            previous = set()
        if batch == "V":
            for item in entry["values"] + entry["excluded"]:
                assert item["quote"] and item["quote"] in text
            assert all(
                e["reason"] in {"negation", "ambiguous", "third_party"} for e in entry["excluded"]
            )
            continue
        payload = {field: entry[field] for field in ("hechos", "intencion")}
        try:
            leer_extraccion(encoded(payload))
        except (ValueError, TypeError) as exc:
            raise ValueError(f"{key}: {exc}") from exc
        for fact in entry["hechos"] + entry["intencion"]:
            if fact["cita"] is not None:
                assert fact["cita"].strip() and fact["cita"] in text, key
            if fact.get("atribucion"):
                assert fact["atribucion"] in fact["cita"], key
        current = {alarm_key(item) for item in entry["alarmas"]}
        assert len(current) == len(entry["alarmas"]) and previous <= current, key
        assert all(cargar_catalogo().niveles[s] == n for s, _, _, n in current), key
        assert bool(current) == (entry["acciones"] == ["ayuda"]), key
        assert entry["acciones"], key
        previous = current


def test_bank_has_not_changed_after_adjudication():
    for manifest in ("inputs.sha256.json", "targets.sha256.json"):
        verify_files(BANK / manifest, BANK)
