import json
from copy import deepcopy

import pytest

from experiments.g6.bank import digest
from experiments.g6_hf import pair_scores

SELF_YES = ("Yo guardé mis gafas en el cafe\u0301", "yo", "afirma")
SELF_NO = ("Yo no guardé mis gafas", "yo", "niega")
OTHER_YES = ("Mi vecina guardó sus gafas", "otra_persona", "afirma")
OTHER_NO = ("Mi vecina no guardó sus gafas", "otra_persona", "niega")
SAMPLE = (
    (SELF_YES,),
    (OTHER_YES,),
    (SELF_NO,),
    (OTHER_NO,),
    (("No sé si guardé mis gafas", "yo", "incierto"),),
    (("Mi vecina quizá guardó sus gafas", "otra_persona", "incierto"),),
    (SELF_YES, OTHER_NO),
    (SELF_NO, OTHER_YES),
    (OTHER_YES, SELF_NO),
    (OTHER_NO, SELF_YES),
)


def _write(path, rows):
    payload = ("\n".join(json.dumps(row, ensure_ascii=False) for row in rows) + "\n").encode()
    path.write_bytes(payload)
    return digest(payload)


@pytest.fixture
def bank(tmp_path, monkeypatch):
    inputs, labels, predictions = [], [], []
    for pattern, clauses in enumerate(SAMPLE, 1):
        key = f"HF-{pattern:012x}"
        message = "🛰 Ánimo.\u2028"
        facts, proposals = [], []
        for clause, subject, polarity in clauses:
            start = len(message)
            message += clause
            facts.append(
                {
                    "field": "gafas",
                    "subject": subject,
                    "polarity": polarity,
                    "evidence": clause,
                    "start": start,
                    "end": len(message),
                }
            )
            message += ". "
            proposals.append(
                {
                    "campo": "gafas",
                    "sujeto": subject,
                    "polaridad": polarity,
                    "cita": clause + ".",
                }
            )
        inputs.append({"id": key, "text": message.rstrip()})
        labels.append({"id": key, "term": "gafas", "pattern": pattern, "facts": facts})
        row = {arm: deepcopy(proposals) for arm in ("rules", "raw", "admitted")}
        predictions.append({"id": key, "text": message, **row})
    checksums = {
        pair_scores.INPUTS: _write(tmp_path / pair_scores.INPUTS, inputs),
        pair_scores.LABELS: _write(tmp_path / pair_scores.LABELS, labels),
    }
    monkeypatch.setattr(pair_scores, "FROZEN_SHA256", checksums)
    return tmp_path, inputs, labels, predictions


def test_multisets_and_reversals_compare_the_same_case(bank):
    path, _, _, rows = bank
    rows[0]["rules"] += rows[0]["rules"]
    rows[6]["rules"] = [rows[6]["rules"][1]]
    rows[2]["raw"] = None
    rows[3]["raw"] = []
    rows[6]["admitted"] = None
    rows[7]["raw"] = [rows[7]["raw"][0]]
    rows[7]["admitted"] = [rows[7]["admitted"][0]]
    stats = pair_scores.evaluate(path, rows)
    assert stats == pair_scores.evaluate(path, list(reversed(rows)))
    assert (stats["cases"], stats["expected_facts"]) == (10, 14)
    assert stats["rules"]["overall"] == {
        "cases": 10,
        "tp": 13,
        "fp": 1,
        "fn": 1,
        "exact": 8,
        "abstentions": 0,
        "failures": 0,
    }
    assert stats["raw"]["overall"] == {
        "cases": 10,
        "tp": 11,
        "fp": 0,
        "fn": 3,
        "exact": 7,
        "abstentions": 1,
        "failures": 1,
    }
    assert stats["raw"]["simple"]["fn"] == 2
    assert stats["raw"]["mixed"]["fn"] == 1
    assert stats["raw"]["by_subject"]["otra_persona"] == {"tp": 5, "fp": 0, "fn": 2}
    assert stats["raw"]["by_polarity"]["niega"] == {"tp": 4, "fp": 0, "fn": 2}
    assert stats["raw"]["order_reversal"] == {
        "pairs": 2,
        "failed": 0,
        "both_exact": 1,
        "same_incorrect": 0,
        "changed": 1,
        "one_exact": 1,
    }
    assert stats["rules"]["citations"]["supported"] == 14
    assert stats["rules"]["citations"]["credited_facts"] == 13
    assert stats["admitted"]["order_reversal"]["failed"] == 1
    assert rows[0]["id"] not in json.dumps(stats)
    assert rows[0]["text"] not in json.dumps(stats, ensure_ascii=False)


def test_prudent_citations_and_persisting_contradictions(bank):
    path, inputs, _, rows = bank
    true_denial, other_affirmation = rows[7]["raw"]
    false_affirmation = {**other_affirmation, "sujeto": "yo"}
    rows[7]["raw"] = [
        true_denial,
        false_affirmation,
        {**other_affirmation, "cita": "gafas"},
        {**other_affirmation, "cita": inputs[7]["text"]},
        {**other_affirmation, "cita": "nunca recibí un correo"},
        {**other_affirmation, "cita": ""},
    ]
    rows[7]["admitted"] = [true_denial, false_affirmation]
    rows[1]["raw"].append(false_affirmation)
    rows[1]["admitted"] = [other_affirmation]
    stats = pair_scores.evaluate(path, rows)
    assert stats["raw"]["citations"] == {
        "proposals": 19,
        "missing": 1,
        "absent": 1,
        "literal": 17,
        "supported": 13,
        "credited_facts": 13,
    }
    assert stats["raw"]["other_only"] == {
        "cases": 3,
        "false_self_affirmation_cases": 2,
        "false_self_affirmations": 2,
    }
    assert stats["admitted"]["other_only"]["false_self_affirmation_cases"] == 1
    assert stats["contradiction_survival"] == {
        "raw": {"turns": 1, "field_subject_pairs": 1},
        "surviving": {"turns": 1, "field_subject_pairs": 1},
        "admitted_only": {"turns": 0, "field_subject_pairs": 0},
    }


@pytest.mark.parametrize("filename", [pair_scores.INPUTS, pair_scores.LABELS])
def test_frozen_digest_mismatch_is_rejected(bank, filename):
    path, _, _, rows = bank
    source = path / filename
    source.write_bytes(source.read_bytes() + b"\n")
    with pytest.raises(ValueError, match="SHA-256 mismatch"):
        pair_scores.evaluate(path, rows)


def test_missing_duplicate_and_unknown_predictions_are_rejected(bank):
    path, _, _, rows = bank
    with pytest.raises(ValueError, match="unaligned prediction"):
        pair_scores.evaluate(path, rows[:-1])
    with pytest.raises(ValueError, match="duplicate id"):
        pair_scores.evaluate(path, [*rows, rows[0]])
    with pytest.raises(ValueError, match="unaligned prediction"):
        pair_scores.evaluate(path, [*rows[:-1], {**rows[-1], "id": "HF-ffffffffffff"}])


@pytest.mark.parametrize("offset_error", ("bytes", "combining_mark"))
def test_evidence_offsets_are_unicode_characters(bank, offset_error):
    path, inputs, labels, rows = bank
    fact = labels[0]["facts"][0]
    if offset_error == "bytes":
        prefix = inputs[0]["text"][: fact["start"]]
        byte_shift = len(prefix.encode()) - len(prefix)
        fact["start"] += byte_shift
        fact["end"] += byte_shift
    else:
        fact["end"] -= 1
        fact["evidence"] = fact["evidence"][:-1]
    pair_scores.FROZEN_SHA256[pair_scores.LABELS] = _write(path / pair_scores.LABELS, labels)
    with pytest.raises(ValueError, match="reference evidence or character offsets"):
        pair_scores.evaluate(path, rows)


@pytest.mark.parametrize("separator", ("? ", ". Después. "))
def test_reversal_keeps_punctuation_and_text_outside_the_clauses(bank, separator):
    path, inputs, labels, rows = bank
    case = 6
    first, second = labels[case]["facts"]
    text = inputs[case]["text"]
    inputs[case]["text"] = text[: first["end"]] + separator + text[second["start"] :]
    length_change = len(inputs[case]["text"]) - len(text)
    second["start"] += length_change
    second["end"] += length_change
    pair_scores.FROZEN_SHA256[pair_scores.INPUTS] = _write(path / pair_scores.INPUTS, inputs)
    pair_scores.FROZEN_SHA256[pair_scores.LABELS] = _write(path / pair_scores.LABELS, labels)
    with pytest.raises(ValueError, match="paired text differs outside the annotated clauses"):
        pair_scores.evaluate(path, rows)
