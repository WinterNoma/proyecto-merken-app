import json
import sys
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock, call

import numpy as np
import pytest

from experiments.g6_candidates.vela import load


@pytest.fixture
def runtime(monkeypatch, tmp_path):
    (tmp_path / "config.json").write_text(
        json.dumps(
            {
                "bos_token_id": 0,
                "eos_token_id": 1,
                "hidden_size": 2,
                "decision": {
                    "model": "vela3.1-pico-150m",
                    "marker_ids": {"[Q]": 20, "[O]": 21, "[SEP_SCHEMA]": 22, "[SEG_user]": 23},
                    "n_vocab_base": 20,
                    "max_len": 14,
                },
            }
        ),
        encoding="utf-8",
    )
    tokens = {
        "no": [2],
        "yes": [3],
        "¿Pide abrir la puerta?": [4, 5],
        "¿Pide apagar la luz?": [6],
        "Abre la puerta [SEG_user].": [7, 8, 9],
        "Mensaje largo": [10] * 13,
    }
    tokenizer = Mock()
    tokenizer.get_vocab_size.return_value = 20
    tokenizer.encode.side_effect = lambda text, **kwargs: SimpleNamespace(ids=tokens[text])
    tokenizer_type = Mock()
    tokenizer_type.from_file.return_value = tokenizer
    encoder, head = Mock(), Mock()
    encoder.run.side_effect = lambda _, inputs: [
        np.zeros((*inputs["input_ids"].shape, 2), dtype=np.float32)
    ]
    session = Mock(side_effect=[encoder, head])
    monkeypatch.setitem(sys.modules, "tokenizers", SimpleNamespace(Tokenizer=tokenizer_type))
    monkeypatch.setitem(
        sys.modules,
        "onnxruntime",
        SimpleNamespace(InferenceSession=session, SessionOptions=SimpleNamespace),
    )
    return SimpleNamespace(
        folder=tmp_path,
        tokenizer=tokenizer,
        tokenizer_type=tokenizer_type,
        session=session,
        encoder=encoder,
        head=head,
    )


def test_split_onnx_questions_keep_order_and_official_positions(runtime):
    runtime.head.run.side_effect = [
        [np.array([[-1000.0, 1000.0]], dtype=np.float32)],
        [np.array([[1000.0, -1000.0]], dtype=np.float32)],
    ]
    model = load(runtime.folder, threads=3)
    result = model.predict(
        "Abre la puerta [SEG_user].", ("¿Pide abrir la puerta?", "¿Pide apagar la luz?")
    )

    assert result == [True, False]
    runtime.tokenizer_type.from_file.assert_called_once_with(str(runtime.folder / "tokenizer.json"))
    runtime.tokenizer.no_truncation.assert_called_once_with()
    runtime.tokenizer.no_padding.assert_called_once_with()
    assert runtime.tokenizer.encode.call_args_list == [
        call("no", add_special_tokens=False),
        call("yes", add_special_tokens=False),
        call("Abre la puerta [SEG_user].", add_special_tokens=False),
        call("¿Pide abrir la puerta?", add_special_tokens=False),
        call("¿Pide apagar la luz?", add_special_tokens=False),
    ]
    loaded = runtime.session.call_args_list
    assert [Path(entry.args[0]).relative_to(runtime.folder).as_posix() for entry in loaded] == [
        "onnx/encoder_q8_xdown.onnx",
        "onnx/head.onnx",
    ]
    for entry in loaded:
        assert entry.kwargs["providers"] == ["CPUExecutionProvider"]
        assert entry.args[1].intra_op_num_threads == 3
        assert entry.args[1].inter_op_num_threads == 1

    expected_rows = (
        ([0, 20, 4, 5, 21, 2, 21, 3, 22, 23, 7, 8, 9, 1], [4, 6], 9, 13),
        ([0, 20, 6, 21, 2, 21, 3, 22, 23, 7, 8, 9, 1], [3, 5], 8, 12),
    )
    for encoder_call, head_call, (ids, positions, start, end) in zip(
        runtime.encoder.run.call_args_list,
        runtime.head.run.call_args_list,
        expected_rows,
        strict=True,
    ):
        assert encoder_call.args[0] is None
        enc_inputs = encoder_call.args[1]
        np.testing.assert_array_equal(enc_inputs["input_ids"], [ids])
        np.testing.assert_array_equal(enc_inputs["attention_mask"], [[1] * len(ids)])
        assert all(tensor.dtype == np.int64 for tensor in enc_inputs.values())

        assert head_call.args[0] == ["logits"]
        head_inputs = head_call.args[1]
        np.testing.assert_array_equal(head_inputs["opt_mask"], [[True, True]])
        assert head_inputs["opt_mask"].dtype == np.bool_
        for field, expected in (
            ("q_pos", [1]),
            ("opt_pos", [positions]),
            ("pool_start", [start]),
            ("pool_end", [end]),
        ):
            np.testing.assert_array_equal(head_inputs[field], expected)
            assert head_inputs[field].dtype == np.int64


def test_empty_list_does_not_run_inference_and_input_over_limit_raises(runtime):
    model = load(runtime.folder, threads=1)
    assert model.predict("Texto fuera del tokenizador de prueba", ()) == []
    with pytest.raises(ValueError, match="tokens, limit is 14"):
        model.predict("Mensaje largo", ("¿Pide abrir la puerta?",))
    runtime.encoder.run.assert_not_called()
    runtime.head.run.assert_not_called()


@pytest.mark.parametrize("invalid_logits", [[[0.0]], [[0.0, np.nan]], [[np.inf, 0.0]]])
def test_invalid_logits_raise(runtime, invalid_logits):
    runtime.head.run.return_value = [np.array(invalid_logits, dtype=np.float32)]
    model = load(runtime.folder, threads=1)
    with pytest.raises(ValueError, match="two finite logits"):
        model.predict("Abre la puerta [SEG_user].", ("¿Pide apagar la luz?",))


def test_equal_logits_meet_inclusive_threshold(runtime):
    runtime.head.run.return_value = [np.array([[0.0, 0.0]], dtype=np.float32)]
    model = load(runtime.folder, threads=1)
    assert model.predict("Abre la puerta [SEG_user].", ("¿Pide apagar la luz?",)) == [True]


def test_encoder_failure_propagates_without_calling_head(runtime):
    runtime.encoder.run.side_effect = RuntimeError("ONNX failure")
    model = load(runtime.folder, threads=1)
    with pytest.raises(RuntimeError, match="ONNX failure"):
        model.predict("Abre la puerta [SEG_user].", ("¿Pide apagar la luz?",))
    runtime.head.run.assert_not_called()


def test_mismatched_tokenizer_raises_before_loading_graphs(runtime):
    runtime.tokenizer.get_vocab_size.return_value = 19
    with pytest.raises(ValueError, match="does not match the base vocabulary"):
        load(runtime.folder, threads=1)
    runtime.session.assert_not_called()
