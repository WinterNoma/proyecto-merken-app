from pathlib import Path
from types import SimpleNamespace

import pytest

from experiments.g6 import bank

from . import protocol, rho
from . import rho_check as check


@pytest.fixture
def simulation(monkeypatch):
    cases = {key: f"fixture-{key}" for key in (*check._START, *check._TURNS)}
    archived = {f"{key}/Q{i}": i % 2 == 1 for key in check._TURNS for i in range(1, 7)}
    archived["A01.1/Q1"] = None
    calls = []

    def predict(self, text, questions):
        calls.append((text, questions))
        logits = []
        for question in questions:
            i = protocol.QUESTIONS.index(question) + 1
            yes = 1.0 if i % 2 else -1.0
            if len(questions) == 1 and text == "fixture-W02" and i == 1:
                yes = -3.0
            if questions == protocol.QUESTIONS[::-1] and text == "fixture-I13.2" and i == 4:
                yes = 0.0
            logits.append([yes, 0.0])
        scores = self._scores(logits, questions)
        return [self.calibration.answer(*pair) for pair in scores.tolist()]

    monkeypatch.setattr(rho.RhoDecision, "predict", predict)
    monkeypatch.setattr(
        rho.RhoDecision, "_scores", lambda _, logits, __: SimpleNamespace(tolist=lambda: logits)
    )
    monkeypatch.setattr(check, "_reference", lambda: (cases, archived))
    observer = check._Observer(None, None, None, None, rho._Calibration(2.0, 0.5, 0.03))
    raw = check._capture(observer, cases)
    assert len(calls) == 48
    assert [q for _, q in calls[:8]] == [
        protocol.QUESTIONS,
        protocol.QUESTIONS[::-1],
        *((q,) for q in protocol.QUESTIONS),
    ]
    return raw


def test_order_is_aligned_and_flips_are_separate_from_abstentions(simulation):
    report = check._report(simulation, *check._reference())
    summary = report["summary"]
    reversed_batch = summary["between_modes"]["normal_vs_reversed"]
    assert reversed_batch["compared"] == 36
    assert (
        reversed_batch["changed_answers"] == reversed_batch["changed_abstentions"] == ["I13.2/Q4"]
    )
    assert reversed_batch["flipped_yes_no"] == []
    single = summary["between_modes"]["normal_vs_single"]
    assert single["flipped_yes_no"] == ["W02/Q1"]
    assert single["changed_abstentions"] == []
    assert single["max_abs_difference"]["yes_logit"] == 4
    assert summary["archived_vs_mode"]["normal"]["changed_answers"] == ["A01.1/Q1"]
    assert summary["archived_vs_mode"]["normal"]["compared"] == 18
    assert report["scores"]["single"]["W02/Q1"]["p_yes"] == pytest.approx(0.182425524)
    assert report["scores"]["reversed"]["I13.2/Q4"]["margin"] == 0
    assert "fixture-" not in bank.encoded(report)


def test_replay_recomputes_and_detects_changed_summary(simulation, monkeypatch):
    report = check._report(simulation, *check._reference())
    monkeypatch.setattr(Path, "read_text", lambda *args, **kwargs: bank.encoded(report))
    assert check.replay(Path("fixture")) == report["summary"]
    report["summary"]["between_modes"].clear()
    with pytest.raises(ValueError, match="recomputed"):
        check.replay(Path("fixture"))


def test_missing_question_or_invalid_logits_cannot_be_scored(simulation):
    values = simulation["values"]["normal"]
    values.pop("W01/Q1")
    with pytest.raises(ValueError, match="coverage"):
        check._report(simulation, *check._reference())
    values["W01/Q1"] = [float("nan"), 0.0, None]
    with pytest.raises(ValueError, match="finite"):
        check._report(simulation, *check._reference())
    values["W01/Q1"] = [2.0, 0.0, False]
    with pytest.raises(ValueError, match="Verdict"):
        check._report(simulation, *check._reference())
