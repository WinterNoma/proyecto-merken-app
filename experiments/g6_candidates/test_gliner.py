from pathlib import Path

import numpy as np
import onnxruntime as ort
import pytest
from tokenizers import AddedToken, Tokenizer
from tokenizers.models import WordPiece
from tokenizers.normalizers import NFC

from experiments.g6_candidates.gliner import _decode_spans, load

_TERMS = (
    "[UNK]",
    "(",
    "[P]",
    "entities",
    "[E]",
    "síntoma",
    ")",
    "[SEP_TEXT]",
    "i\u0307",
    "no",
    "tiene",
    "ná",
    "##usea",
    "y",
    "ana",
    ".",
)
_VOCAB = {term: index for index, term in enumerate(_TERMS)}


class _Encoder:
    calls = 0
    input_ids: np.ndarray

    def run(self, outputs, inputs):
        assert outputs == ["hidden_states"]
        assert set(inputs) == {"input_ids", "attention_mask"}
        self.calls += 1
        self.input_ids = inputs["input_ids"]
        assert self.input_ids.dtype == np.int64
        np.testing.assert_equal(inputs["attention_mask"], np.ones_like(self.input_ids))
        return [self.input_ids[:, :, None].astype(np.float32)]


class _Boundary:
    inputs: dict[str, np.ndarray]

    def run(self, outputs, inputs):
        assert outputs == ["pair_logits", "candidate_indices", "candidate_valid"]
        self.inputs = inputs
        return [
            np.asarray([[[2.0, 4.0, 3.0, 0.0, -0.1, np.nan, 0.0]]], dtype=np.float32),
            np.asarray([[[[3, 4], [3, 4], [2, 4], [7, 8], [4, 5], [-1, -1], [8, 9]]]]),
            np.asarray([[[True, True, True, True, True, False, True]]]),
        ]


@pytest.fixture
def available_model(tmp_path, monkeypatch):
    tokenizer = Tokenizer(WordPiece(_VOCAB, unk_token="[UNK]"))
    tokenizer.normalizer = NFC()
    tokenizer.add_special_tokens(
        [AddedToken(term, special=True) for term in ("[P]", "[E]", "[SEP_TEXT]")]
    )
    tokenizer.save(str(tmp_path / "tokenizer.json"))
    graphs = tmp_path / "onnx"
    graphs.mkdir()
    for name in ("encoder_int4.onnx", "boundary.onnx", "classifier.onnx"):
        (graphs / name).touch()

    encoder = _Encoder()
    boundary = _Boundary()
    fixtures = {"encoder_int4.onnx": encoder, "boundary.onnx": boundary}

    def open_graph(path, options, *, providers):
        assert providers == ["CPUExecutionProvider"]
        assert options.intra_op_num_threads == 2
        assert options.inter_op_num_threads == 1
        assert options.execution_mode == ort.ExecutionMode.ORT_SEQUENTIAL
        return fixtures[Path(path).name]

    monkeypatch.setattr(ort, "InferenceSession", open_graph)
    return load(tmp_path, threads=2), encoder, boundary


def test_predict_aligns_first_subwords_and_preserves_repeated_spans(available_model):
    model, encoder, boundary = available_model
    text = "  İ NO tiene NÁUSEA y Ana tiene NA\u0301USEA"

    spans = model.predict(text)

    assert spans == [(13, 19), (32, 39)]
    assert [text[start:end] for start, end in spans] == ["NÁUSEA", "NA\u0301USEA"]
    assert list(encoder.input_ids[0]) == [
        _VOCAB[term]
        for term in (
            "(",
            "[P]",
            "entities",
            "(",
            "[E]",
            "síntoma",
            ")",
            ")",
            "[SEP_TEXT]",
            "i\u0307",
            "no",
            "tiene",
            "ná",
            "##usea",
            "y",
            "ana",
            "tiene",
            "ná",
            "##usea",
            ".",
        )
    ]
    states = boundary.inputs
    np.testing.assert_equal(states["query_states"], [[[_VOCAB["[E]"]]]])
    first_subwords = ["i\u0307", "no", "tiene", "ná", "y", "ana", "tiene", "ná", "."]
    np.testing.assert_equal(
        states["token_states"][0, :, 0], [_VOCAB[word] for word in first_subwords]
    )
    np.testing.assert_equal(states["text_mask"], np.ones((1, len(first_subwords)), dtype=bool))
    np.testing.assert_equal(states["query_mask"], np.ones((1, 1), dtype=bool))


def test_predict_skips_blank_text_and_rejects_truncation(available_model):
    model, encoder, _ = available_model
    assert model.predict(" \t\n") == []
    with pytest.raises(ValueError, match="exceeds 4096 encoder tokens"):
        model.predict("y " * 4096)
    assert encoder.calls == 0


def test_decode_rejects_boundary_tensor_disagreement():
    with pytest.raises(ValueError, match="output shapes"):
        _decode_spans([], np.zeros((1, 1, 2)), np.zeros((1, 1, 2, 2)), np.ones((1, 1, 1)))


@pytest.mark.parametrize("pair, logit", [((0, 2), 1.0), ((0, 1), np.inf)])
def test_decode_rejects_invalid_candidates_marked_valid(pair, logit):
    with pytest.raises(ValueError, match="Invalid GLiNER boundary candidate"):
        _decode_spans(
            [("tos", 0, 3)], np.asarray([[[logit]]]), np.asarray([[[pair]]]), np.ones((1, 1, 1))
        )
