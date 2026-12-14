import json
import sys
from types import SimpleNamespace

import numpy as np
import pytest

from experiments.g6_candidates import uno


class FakeTokenizer:
    def __init__(self) -> None:
        self.special_tokens = {"<bos>": 2, "<eos>": 1, "<mask>": 4}
        self.pieces = {
            " false: No": [10, 11],
            " true: Yes": [12, 13, 14],
            "Escena ficticia.": [20, 21],
            "noul question: ¿Pide abrirlo?": [30, 31],
            "noul question: ¿Pide cerrarlo?": [40],
        }
        self.encoded: list[str] = []
        self.padding_disabled = False
        self.truncation_disabled = False

    def token_to_id(self, token: str) -> int | None:
        return self.special_tokens.get(token)

    def encode(self, text: str, *, add_special_tokens: bool) -> SimpleNamespace:
        assert add_special_tokens is False
        self.encoded.append(text)
        return SimpleNamespace(ids=self.pieces[text])

    def no_padding(self) -> None:
        self.padding_disabled = True

    def no_truncation(self) -> None:
        self.truncation_disabled = True


class FakeSession:
    def __init__(self, *results: list[list[float]] | RuntimeError) -> None:
        self.results = iter(results)
        self.feeds: list[dict[str, np.ndarray]] = []

    def run(self, outputs: list[str], inputs: dict[str, np.ndarray]) -> list[np.ndarray]:
        assert outputs == ["logits"]
        self.feeds.append(inputs)
        result = next(self.results)
        if isinstance(result, RuntimeError):
            raise result
        return [np.array(result, dtype=np.float32)]


def test_packets_keep_questions_independent_and_ordered() -> None:
    tokenizer = FakeTokenizer()
    session = FakeSession([[0, 2]], [[1, -3]], [[0, 0]])
    decision = uno.UnoDecision(session=session, tokenizer=tokenizer, temperature=1.3)

    assert decision.predict(
        "Escena ficticia.", ("¿Pide abrirlo?", "¿Pide cerrarlo?", "¿Pide abrirlo?")
    ) == [True, False, False]
    assert tokenizer.encoded.count("Escena ficticia.") == 1
    first, second, third = session.feeds
    assert first["input_ids"].tolist() == [[2, 30, 31, 1, 4, 10, 11, 4, 12, 13, 14, 1, 20, 21, 1]]
    assert second["input_ids"].tolist() == [[2, 40, 1, 4, 10, 11, 4, 12, 13, 14, 1, 20, 21, 1]]
    assert second["marker_pos"].tolist() == [[3, 6]]
    assert first["marker_pos"].tolist() == [[4, 7]]
    assert first["attention_mask"].tolist() == [[1] * 15]
    assert first["marker_mask"].tolist() == [[True, True]]
    assert first["qtype"].tolist() == [0]
    for name, tensor in first.items():
        assert tensor.dtype == (np.bool_ if name == "marker_mask" else np.int64)
        np.testing.assert_array_equal(tensor, third[name])


def test_empty_questions_do_not_tokenize_or_call_the_model() -> None:
    tokenizer = FakeTokenizer()
    session = FakeSession()
    decision = uno.UnoDecision(session=session, tokenizer=tokenizer, temperature=1.3)

    assert decision.predict("Texto sin fixture", ()) == []
    assert tokenizer.encoded == [" false: No", " true: Yes"]
    assert session.feeds == []


def test_sequence_budget_truncates_only_state() -> None:
    tokenizer = FakeTokenizer()
    tokenizer.pieces["Escena ficticia."] = list(range(100, 650))
    session = FakeSession([[0, 1]])
    decision = uno.UnoDecision(session=session, tokenizer=tokenizer, temperature=1.3)

    assert decision.predict("Escena ficticia.", ("¿Pide abrirlo?",)) == [True]
    ids = session.feeds[0]["input_ids"][0].tolist()
    assert len(ids) == 512
    assert ids[:12] == [2, 30, 31, 1, 4, 10, 11, 4, 12, 13, 14, 1]
    assert ids[12:-1] == list(range(100, 599))
    assert ids[-1] == 1


def test_question_that_would_drop_markers_raises() -> None:
    tokenizer = FakeTokenizer()
    tokenizer.pieces["noul question: ¿Pide abrirlo?"] = [30] * 512
    session = FakeSession()
    decision = uno.UnoDecision(session=session, tokenizer=tokenizer, temperature=1.3)

    with pytest.raises(ValueError, match="sequence limit"):
        decision.predict("Escena ficticia.", ("¿Pide abrirlo?",))
    assert session.feeds == []


def test_temperature_scales_logits_before_the_binary_softmax() -> None:
    logits = np.array([[1000.0, 1002.0]])
    assert uno._probability_yes(logits, 2.0) == pytest.approx(0.7310586)


@pytest.mark.parametrize("logits", [[[1]], [[0, 1, 2]], [[float("nan"), 1]], [[1, float("inf")]]])
def test_invalid_logits_raise(logits: list[list[float]]) -> None:
    decision = uno.UnoDecision(
        session=FakeSession(logits), tokenizer=FakeTokenizer(), temperature=1.3
    )

    with pytest.raises(ValueError, match="two finite binary logits"):
        decision.predict("Escena ficticia.", ("¿Pide abrirlo?",))


def test_runtime_error_propagates() -> None:
    session = FakeSession(RuntimeError("CPU runtime failed"))
    decision = uno.UnoDecision(session=session, tokenizer=FakeTokenizer(), temperature=1.3)

    with pytest.raises(RuntimeError, match="CPU runtime failed"):
        decision.predict("Escena ficticia.", ("¿Pide abrirlo?",))


def test_load_uses_local_int8_files_and_cpu(tmp_path, monkeypatch) -> None:
    (tmp_path / "calibration.json").write_text(
        json.dumps({"temperatures": {"noul": 1.25}}), encoding="utf-8"
    )
    tokenizer = FakeTokenizer()
    session = FakeSession([[0, 1]])

    def load_tokenizer(path: str) -> FakeTokenizer:
        assert path == str(tmp_path / "tokenizer.json")
        return tokenizer

    def load_session(
        path: str, *, sess_options: SimpleNamespace, providers: list[str]
    ) -> FakeSession:
        assert path == str(tmp_path / "model_int8.onnx")
        assert sess_options.intra_op_num_threads == 3
        assert sess_options.inter_op_num_threads == 1
        assert providers == ["CPUExecutionProvider"]
        return session

    monkeypatch.setitem(
        sys.modules,
        "tokenizers",
        SimpleNamespace(Tokenizer=SimpleNamespace(from_file=load_tokenizer)),
    )
    monkeypatch.setitem(
        sys.modules,
        "onnxruntime",
        SimpleNamespace(SessionOptions=SimpleNamespace, InferenceSession=load_session),
    )

    decision = uno.load(tmp_path, threads=3)

    assert tokenizer.padding_disabled and tokenizer.truncation_disabled
    assert decision.predict("Escena ficticia.", ("¿Pide abrirlo?",)) == [True]


@pytest.mark.parametrize("temperature", [0, -1.0, True, "1.0", float("inf")])
def test_load_rejects_invalid_calibration(tmp_path, temperature: object) -> None:
    (tmp_path / "calibration.json").write_text(
        json.dumps({"temperatures": {"noul": temperature}}), encoding="utf-8"
    )

    with pytest.raises(ValueError, match="temperature"):
        uno.load(tmp_path, threads=1)


def test_load_requires_calibration_file(tmp_path) -> None:
    with pytest.raises(FileNotFoundError, match="calibration.json"):
        uno.load(tmp_path, threads=1)
