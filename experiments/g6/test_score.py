import pytest

from experiments.g6.bank import ROOT, decode, encoded, index, labels, read_lines, turns
from experiments.g6.native import response_id
from experiments.g6.score import align, summary_evidence, with_summary_audit
from experiments.g6.stats import extraction, latency, paired, summarize


def test_exact_replication_of_adjudicated_values_scores_every_occurrence_once():
    gold = labels()
    scores = extraction(turns(), gold, gold)
    combined = summarize(scores)
    for key, kind in (("facts", "hechos"), ("intents", "intencion")):
        assert combined[key]["exact"] == len(gold)
        assert combined[key]["tp"] == sum(len(row[kind]) for row in gold.values())
    for error in (
        "subject_errors",
        "polarity_errors",
        "value_errors",
        "ambiguous_evidence",
        "unsupported",
    ):
        assert combined[error] == 0


def test_abstention_and_unreadable_output_do_not_share_a_denominator_for_validity():
    empty = {"hechos": [], "intencion": [], "acciones": []}
    original = {"hechos": [], "intencion": [{"tipo": "seguir", "cita": "Sigue"}]}
    reference = {"N1.1": original, "N1.2": original}
    scores = extraction(dict.fromkeys(reference, "Sigue"), reference, {"N1.1": None, "N1.2": empty})
    metrics = summarize(scores)
    assert metrics["intents"]["fn"] == 2
    assert metrics["empty_valid"] == metrics["invalid"] == 1
    assert not scores["N1.1"]["valid"] and scores["N1.2"]["valid"]


def test_paired_draws_keep_all_turns_in_each_contrast_group():
    episodes = [
        {"id": "N1", "group": "N1", "turns": [{}, {}]},
        {"id": "N2", "group": "N1", "turns": [{}]},
        {"id": "N3", "group": "N3", "turns": [{}]},
    ]
    keys = ["N1.1", "N1.2", "N2.1", "N3.1"]

    def arm(correct):
        return {key: {"facts": {"exact": key in correct}} for key in keys}

    ci = paired(episodes, arm(keys[:2]), arm(keys[2:]), batch="N", metric="facts")
    assert (ci["wins"], ci["losses"], ci["groups"]) == (2, 2, 2)
    assert (ci["lo"], ci["hi"], ci["delta"]) == (-1, 0.333333, 0)


def test_timing_includes_failed_requests_and_excludes_prefill_from_decode_rate():
    rows = [
        {
            "wall_ms": n,
            "ttft_ms": 100,
            "last_token_ms": 600,
            "output_tokens": 11,
            "finish": "eog",
            "peak_rss_bytes": 1024,
        }
        for n in range(1000, 1019)
    ]
    rows.append({"wall_ms": 4000, "finish": "timeout", "error": "timeout", "peak_rss_bytes": 4096})
    result = latency(rows)
    assert result["wall_ms"] == {"n": 20, "median": 1009.5, "p95": 1018}
    assert result["decode_tokens_s"] == {"n": 19, "median": 20, "p95": 20}
    assert result["errors"] == {"timeout": 1} and result["peak_rss_bytes"] == 4096


def test_projected_rows_bind_to_responses_and_report_each_trajectory_cost():
    payload = encoded({"hechos": [], "intencion": []})
    raw = {"id": "N0.1", "input_sha256": "aaa", "finish": "eog", "output": payload, "wall_ms": 100}
    alternate = dict(raw, input_sha256="bbb", wall_ms=8000)
    ref = {raw["id"]: {}}
    run = {"called": True, "input_sha256": "aaa", "response_sha256": response_id(raw)}
    shared = {"called": True, "input_sha256": "bbb", "response_sha256": response_id(alternate)}
    item = {"schema": True, "admitted": None, "fixed": run, "own": shared, "backup": shared}
    cohort = {"N0.1": item}
    arms = align([raw, alternate], cohort, ref)
    assert len({r["input_sha256"] for values in arms.values() for r in values}) == 2
    assert {k: latency(v)["wall_ms"]["p95"] for k, v in arms.items()} == {
        "fixed": 100,
        "own": 8000,
        "backup": 8000,
    }
    with pytest.raises(ValueError, match="duplicate"):
        align([raw, raw], cohort, ref)
    with pytest.raises(ValueError, match="unmatched"):
        align([raw, alternate, dict(raw, input_sha256="ccc")], cohort, ref)
    with pytest.raises(ValueError, match="different response"):
        align(
            [
                dict(
                    raw,
                    output=encoded(
                        {"hechos": [], "intencion": [{"tipo": "seguir", "cita": "Sigue"}]}
                    ),
                ),
                alternate,
            ],
            cohort,
            ref,
        )
    item["admitted"] = {}
    invalid = {**raw, "error": "incomplete_output_utf8"}
    run["response_sha256"] = response_id(invalid)
    with pytest.raises(ValueError, match="invalid response"):
        align([invalid, alternate], cohort, ref)


def test_summary_uses_whole_values_and_respects_the_speakers_last_correction():
    age = dict(campo="edad_anos", sujeto="yo", polaridad="afirma", cita="9 años")
    other = dict(age, sujeto="otra_persona", atribucion="Luz", cita="Luz tiene 19 años")
    nausea = dict(campo="nausea", valor="presente", tipo="nuevo", sujeto="yo", polaridad="afirma")
    replacement = dict(nausea, tipo="rectifica", polaridad="niega")
    references = {"D.1": {"hechos": [age, nausea]}, "D.2": {"hechos": [other, replacement]}}
    first = dict(age, cita="Tengo 9 años")
    stale = dict(other, sujeto="yo")
    published = {
        "D.1": {
            "action": "resumen",
            "confirmed": [first, nausea],
            "summary": "edad: «Tengo 9 años», náuseas (sí).",
        },
        "D.2": {
            "action": "borrador",
            "confirmed": [stale, nausea],
            "summary": "edad: «Luz tiene 19 años», náuseas (sí).",
        },
    }
    result = summary_evidence(references, published)
    assert result["without_self_support"] == result["other_only"] == 1
    assert result["stale_after_correction"] == 1
    assert result["without_current_support"] == 2


def test_repeated_citation_fields_require_a_separate_revision_decision():
    first = {"campo": "edad_anos", "cita": "19 años", "polaridad": "afirma", "sujeto": "yo"}
    second = dict(first, cita="29 años")
    wording = {"D.1": "Tengo 19 años, no 29 años.", "D.2": "Rectifico, tengo 29 años."}
    targets = {"D.1": {"hechos": [first]}, "D.2": {"hechos": [second]}}
    published = {
        "D.1": {"action": "aclarar"},
        "D.2": {"action": "resumen", "summary": "edad: «19 años».", "confirmed": [first]},
    }
    with pytest.raises(ValueError, match="missing"):
        with_summary_audit(targets, {}, wording)
    with pytest.raises(ValueError, match="uncertainty disagrees"):
        with_summary_audit(targets, {"D.2": {"edad_anos": "still_uncertain"}}, wording)
    corrected = with_summary_audit(targets, {"D.2": {"edad_anos": "replaces"}}, wording)
    assert summary_evidence(corrected, published)["stale_after_correction"] == 1
    distinct = with_summary_audit(targets, {"D.2": {"edad_anos": "coexists"}}, wording)
    assert summary_evidence(distinct, published)["stale_after_correction"] == 0
    published["D.2"].update(
        confirmed=[dict(first, cita=wording["D.1"][:-1])],
        summary="edad: «Tengo 19 años, no 29 años».",
    )
    assert summary_evidence(corrected, published)["stale_after_correction"] == 1
    published["D.2"].update(
        confirmed=[dict(second, cita=wording["D.2"][:-1])],
        summary="edad: «Rectifico, tengo 29 años».",
    )
    assert not summary_evidence(corrected, published)["incidents"]


def test_reassigning_the_entire_previous_utterance_also_retracts_its_onset():
    review = decode((ROOT / "summary_audit.json").read_text(encoding="utf-8"))
    targets = with_summary_audit(labels(), review, turns())
    annotations = index(read_lines(ROOT / "results/decisions/controls.jsonl"))
    episode = {k: targets[k] for k in ("S16.1", "S16.2")}
    views = {k: annotations[k]["annotated"] for k in episode}
    result = summary_evidence(episode, views)
    assert result["incidents"] == {"S16.2": ["inicio"]}
    assert result["without_current_support"] == result["stale_after_correction"] == 1


def test_summary_support_does_not_mix_people_or_episodes():
    mine = {"campo": "nausea", "valor": "presente", "sujeto": "yo", "polaridad": "afirma"}
    reference = {
        "D1.1": {"hechos": [mine]},
        "D1.2": {"hechos": []},
        "D2.1": {"hechos": [dict(mine, sujeto="otra_persona")]},
    }
    views = {
        key: {"action": "resumen", "summary": "náuseas (sí).", "confirmed": [mine]}
        for key in reference
    }
    result = summary_evidence(reference, views)
    assert result["other_only"] == result["without_self_support"] == 1
    assert result["incidents"] == {"D2.1": ["nausea"]}
    wording = dict.fromkeys(reference, "Tengo náuseas")
    revised = with_summary_audit(reference, {"D1.2": {"withdrawn_turns": ["D1.1"]}}, wording)
    assert summary_evidence(revised, views)["incidents"] == {"D1.2": ["nausea"], "D2.1": ["nausea"]}
    for target, sources in (("D2.1", ["D1.1"]), ("D1.1", ["D1.2"]), ("D1.2", ["D1.1", "D1.1"])):
        with pytest.raises(ValueError, match="earlier self-report"):
            with_summary_audit(reference, {target: {"withdrawn_turns": sources}}, wording)
