import math
from hashlib import sha256

import numpy as np
import pytest
import torch
from gguf import GGUFWriter

from experiments.g6_candidates import laya_gguf as laya


def _vocab():
    terms = ["<pad>", "<eos>", "<bos>", "<unk>", "<mask>", "▁", "s", "í", "▁s", "▁sí"]
    terms.extend(["\n", "\n\n", "<0xC3>", "<0xB1>"])
    types = [3] * 5 + [1] * 5 + [4, 4, 1, 1]
    return terms, types, ["▁ s", "▁s í"]


def test_mmbert_uses_metaspace_longest_special_and_utf8_fallback():
    vocab, types, merges = _vocab()
    tokenize = laya._MmBertTokenizer.build(vocab, types, merges, 3).encode

    assert tokenize("sí  sí\n\nñ<eos>sí") == [9, 5, 9, 11, 5, 12, 13, 1, 9]
    assert tokenize("") == []


def _prompt(*, context_limit=128):
    return laya._BinaryPrompt(
        lambda text: [len(word) + 5 for word in text.split()],
        bos=2,
        sep=1,
        marker=4,
        head_limit=20,
        context_limit=context_limit,
    )


def test_binary_prompt_uses_false_then_true_and_keeps_state_after_options():
    prompt = _prompt()
    ids, (no, yes) = prompt.prepare("¿Quieres té?", [24, 25])

    assert ids[:no] == [2, 9, 14, 13, 8, 1]
    assert ids[no:yes] == [4, 11, 8, 8]
    assert ids[yes:] == [4, 10, 9, 8, 1, 24, 25, 1]


@pytest.mark.parametrize(
    ("question", "state", "limit", "message"),
    (("", [], 128, "non-empty"), ("¿Té?", [4], 128, "marker"), ("¿Té?", [20] * 20, 24, "limit")),
)
def test_malformed_and_oversize_prompts_raise(question, state, limit, message):
    with pytest.raises(ValueError, match=message):
        _prompt(context_limit=limit).prepare(question, state)


def test_predict_gives_independent_answers_and_preserves_question_order():
    calls = []

    def score(ids, markers):
        calls.append((ids, markers))
        return [(0.0, 1.0), (2.0, 0.0), (5.0, 5.0)][len(calls) - 1]

    model = laya.Laya(_prompt(), score, temperature=2.0)
    assert model.predict("Para la mesa", ("¿Té?", "¿Necesita cucharas?", "¿Pide agua?")) == [
        True,
        False,
        False,
    ]
    assert len({tuple(ids) for ids, _ in calls}) == 3
    assert all(ids[no] == ids[yes] == 4 for ids, (no, yes) in calls)
    assert model.predict("Para la mesa", ()) == []
    assert len(calls) == 3


@pytest.mark.parametrize(
    ("text", "question"), (("sí<mask>sí", "¿Pides té?"), ("sí sí", "¿Pides<mask>té?"))
)
def test_literal_markers_in_input_turn_into_spaces(text, question):
    prompt = _prompt()
    captured = []

    def score(ids, markers):
        captured.append((ids, markers))
        return (0.0, 1.0)

    model = laya.Laya(prompt, score, temperature=1.0)
    assert model.predict(text, (question,)) == [True]
    assert captured == [prompt.prepare("¿Pides té?", prompt.encode("sí sí"))]
    ids, markers = captured[0]
    assert [index for index, token in enumerate(ids) if token == prompt.marker] == list(markers)


def test_binary_calibration_validates_logits_and_is_stable():
    assert laya._binary_probability((1000.0, 1002.0), 2.0) == pytest.approx(1 / (1 + math.exp(-1)))
    with pytest.raises(ValueError, match="non-finite"):
        laya._binary_probability((0.0, math.nan), 1.0)


def _write_metadata(writer):
    vocab, types, merges = _vocab()
    for key, value in {
        "modern-bert.decision.type": "laya",
        "modern-bert.hidden_activation": "gelu",
        "modern-bert.rope.scaling.type": "none",
        "tokenizer.ggml.model": "gpt2",
        "tokenizer.ggml.pre": "mmbert",
        "tokenizer.chat_template.systemone": "test systemone template",
    }.items():
        writer.add_string(key, value)
    for key, value in {
        "modern-bert.block_count": 2,
        "modern-bert.embedding_length": 4,
        "modern-bert.context_length": 128,
        "modern-bert.vocab_size": len(vocab),
        "modern-bert.attention.head_count": 1,
        "modern-bert.attention.sliding_window": 4,
        "modern-bert.attention.sliding_window_pattern": 2,
        "modern-bert.decision.block_count": 1,
        "modern-bert.decision.max_head_tokens": 64,
        "tokenizer.ggml.token_type_count": 3,
        "tokenizer.ggml.bos_token_id": 2,
        "tokenizer.ggml.seperator_token_id": 1,
        "tokenizer.ggml.mask_token_id": 4,
        "tokenizer.ggml.unknown_token_id": 3,
    }.items():
        writer.add_uint32(key, value)
    writer.add_bool("modern-bert.attention.causal", False)
    writer.add_float32("modern-bert.attention.layer_norm_epsilon", 1e-5)
    writer.add_float32("modern-bert.rope.freq_base", 10_000.0)
    writer.add_float32("modern-bert.rope.freq_base_swa", 1000.0)
    writer.add_float32("modern-bert.decision.temperature.noul", 3.0)
    writer.add_float32("modern-bert.decision.temperature.noul.2", 2.0)
    writer.add_array("modern-bert.feed_forward_length", [4, 4])
    writer.add_array("tokenizer.ggml.tokens", vocab)
    writer.add_array("tokenizer.ggml.token_type", types)
    writer.add_array("tokenizer.ggml.merges", merges)
    return len(vocab)


def _write_weights(writer, vocab_size):
    def zeros(shape):
        return np.zeros(shape, dtype=np.float32)

    ones = np.ones(4, dtype=np.float32)
    vectors = np.zeros((vocab_size, 4), dtype=np.float32)
    vectors[5] = [2, -1, 2, -1]
    vectors[6] = [-1, 2, -1, 2]
    for name, weight in {
        "token_embd.weight": vectors,
        "token_embd_norm.weight": ones,
        "output_norm.weight": ones,
        "token_types.weight": zeros((3, 4)),
        "cls.norm.weight": ones,
        "cls.norm.bias": zeros((4,)),
        "cls.weight": np.eye(4, dtype=np.float32),
        "cls.bias": zeros((4,)),
        "cls.output.weight": np.array([1, -1, 1, -1], dtype=np.float16),
        "cls.output.bias": zeros((1,)),
        "blk.0.attn_qkv.weight": zeros((12, 4)),
        "blk.0.attn_output.weight": zeros((4, 4)),
        "blk.0.ffn_norm.weight": ones,
        "blk.0.ffn_up.weight": zeros((8, 4)),
        "blk.0.ffn_down.weight": zeros((4, 4)),
        "blk.1.attn_norm.weight": ones,
        "blk.1.attn_norm.bias": zeros((4,)),
        "blk.1.attn_qkv.weight": zeros((12, 4)),
        "blk.1.attn_qkv.bias": zeros((12,)),
        "blk.1.attn_output.weight": zeros((4, 4)),
        "blk.1.attn_output.bias": zeros((4,)),
        "blk.1.ffn_norm.weight": ones,
        "blk.1.ffn_norm.bias": zeros((4,)),
        "blk.1.ffn_up.weight": zeros((4, 4)),
        "blk.1.ffn_up.bias": zeros((4,)),
        "blk.1.ffn_down.weight": zeros((4, 4)),
        "blk.1.ffn_down.bias": zeros((4,)),
    }.items():
        writer.add_tensor(name, weight)


def test_loads_tiny_gguf_and_reads_the_marker_scores_with_the_binary_head(tmp_path, monkeypatch):
    writer = GGUFWriter(tmp_path / laya._FILENAME, "modern-bert")
    _write_weights(writer, _write_metadata(writer))
    writer.write_header_to_file()
    writer.write_kv_data_to_file()
    writer.write_tensors_to_file()
    writer.close()
    monkeypatch.setattr(laya, "_SYSTEMONE_SHA256", sha256(b"test systemone template").hexdigest())

    model = laya.load(tmp_path, threads=1)

    assert model.temperature == 2.0
    assert model.score([5, 6], (0, 1)) == pytest.approx((2, -2), rel=1e-4)
    assert model.predict("Sí", ("¿Quiere té?",)) == [False]


def test_attention_respects_a_symmetric_mask_and_nonuniform_rotary_logits():
    identity = torch.eye(2)
    key = torch.diag(torch.tensor([2.0, 0.5]))
    value = torch.flip(identity, dims=[0])
    norms = laya._LayerNorm(torch.ones(2), 1e-5)
    block = laya._Block(
        None,
        laya._Projection(torch.cat((identity, key, value))),
        laya._Projection(identity),
        norms,
        laya._Projection(torch.zeros((2, 2))),
        laya._Projection(torch.zeros((2, 2))),
        1,
        False,
    )
    inputs = torch.tensor([[1.0, 0.0], [0.0, 1.0], [1.0, 1.0]])
    rope = (torch.tensor([[0.0], [1.0], [0.0]]), torch.tensor([[1.0], [0.0], [-1.0]]))
    mask = torch.tensor([[True, True, False], [True, True, True], [False, True, True]])

    result = block.forward(inputs, rope=rope, mask=mask)

    first = torch.softmax(torch.tensor([2.0, -0.5]) / math.sqrt(2), dim=0)
    second = torch.softmax(torch.tensor([-2.0, 0.5, 2.0]) / math.sqrt(2), dim=0)
    third = torch.softmax(torch.tensor([0.5, 2.5]) / math.sqrt(2), dim=0)
    expected = torch.tensor(
        [
            [1 + first[1], first[0]],
            [second[1] + second[2], 1 + second[0] + second[2]],
            [2, 1 + third[1]],
        ]
    )
    torch.testing.assert_close(result, expected)


def test_rotary_embedding_pairs_channels_across_halves():
    channels = torch.tensor([[1.0, 2.0, 3.0, 4.0]])
    sine = torch.tensor([[1.0, 0.0]])
    cosine = torch.tensor([[0.0, 1.0]])

    rotated = laya._rotate_halves(channels, sine, cosine)

    torch.testing.assert_close(rotated, torch.tensor([[-3.0, 2.0, 1.0, 4.0]]))
