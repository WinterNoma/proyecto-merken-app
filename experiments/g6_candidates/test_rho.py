from contextlib import nullcontext
from pathlib import Path
from types import SimpleNamespace

import pytest

from experiments.g6_candidates import rho


class _Tokenizer:
    pieces = {
        "<|user|>": [1],
        "Choose the single best option for the question below.\n\nContext:\n": [2],
        "El panel está azul.": [3, 4],
        "\n\nQuestion:\n¿Azul?\n": [5],
        "\n\nQuestion:\n¿Está rojo?\n": [6, 7],
        "\n\nQuestion:\n¿Verde?\n": [17],
        "\nOptions:\n": [8],
        "1. ": [9],
        "yes": [10, 11],
        "\n": [12],
        "2. ": [13],
        "no": [14],
        "<|end|><|assistant|>": [15, 16],
    }

    def encode(self, text, *, add_special_tokens):
        assert add_special_tokens is False
        return SimpleNamespace(ids=self.pieces[text].copy())


def test_chat_segments_keep_option_labels_out_of_pooling():
    prompt = rho._prompt(_Tokenizer(), [3, 4], "  ¿Azul?  ")
    assert prompt.ids == [1, 2, 3, 4, 5, 8, 9, 10, 11, 12, 13, 14, 12, 15, 16]
    assert [prompt.ids[span] for span in prompt.options] == [[10, 11], [14]]
    assert len(rho._prompt(_Tokenizer(), [4] * 2035, "¿Azul?").ids) == 2048


def test_single_overflow_rejects_batch_before_inference():
    tokenizer = _Tokenizer()
    tokenizer.pieces = dict(tokenizer.pieces, largo=[4] * 2035)
    decision = rho.RhoDecision(tokenizer, None, None, None, None)
    with pytest.raises(ValueError, match="truncate"):
        decision.predict("largo", ("¿Azul?", "¿Está rojo?", "¿Verde?"))


def test_calibrated_margin_and_confidence_gate_independently():
    policy = rho._Calibration(0.9119272063413834, 0.34528481180670173, 0.03)
    assert policy.answer(1000.056, 1000) is True
    assert policy.answer(1000, 1000.056) is False
    assert policy.answer(1000.054, 1000) is None
    assert policy.answer(1000, 1000) is None
    assert rho._Calibration(1, 0.8, 0).answer(0.5, 0) is None
    assert rho._Calibration(1, 0.5, 0).answer(0, 0) is True
    with pytest.raises(ValueError, match="Non-finite"):
        policy.answer(float("nan"), 2)


@pytest.mark.parametrize("values", [(0, 0, 0), (True, 0, 0), (1, 1.1, 0), (1, 0, -1)])
def test_invalid_calibration_is_not_an_abstention(values):
    with pytest.raises(ValueError, match="calibration"):
        rho._Calibration(*values)


def test_invalid_text_never_reaches_inference():
    decision = rho.RhoDecision(_Tokenizer(), None, None, None, None)
    assert decision.predict("", ()) == []
    for text in (" ", "\x00", "\ud800", "x" * 200001):
        with pytest.raises(ValueError, match="context"):
            decision.predict(text, ("¿Azul?",))
    with pytest.raises(ValueError, match="question"):
        decision.predict("El panel está azul.", ("¿Azul?", " "))


def test_loader_cannot_fall_back_to_fp16_calibration(monkeypatch):
    def read_text(path, *, encoding):
        assert path == Path("fixture/versions/int8_g128/calibration.json")
        return '{"calibrated":false}'

    monkeypatch.setattr(Path, "read_text", read_text)
    with pytest.raises(ValueError, match="calibrated"):
        rho.load(Path("fixture"), threads=1)


def test_cpu_head_uses_unpadded_decisions_and_option_means():
    torch = pytest.importorskip("torch")

    def forward(*, input_ids, attention_mask, use_cache):
        assert not use_cache and not torch.is_grad_enabled()
        assert input_ids.device.type == "cpu"
        assert input_ids[:, -1].tolist() == [199999, 16, 199999]
        assert attention_mask[:, -1].tolist() == [0, 1, 0]
        states = torch.zeros((3, 16, 2), dtype=torch.float32)
        states[0, 14, 0], states[1, 15, 0] = 1, -1
        states[:, :, 1][input_ids == 10] = 3
        states[:, :, 1][input_ids == 11] = -1
        states[:, :, 1][input_ids == 14] = 0.5
        return SimpleNamespace(last_hidden_state=states)

    decision = rho.RhoDecision(
        _Tokenizer(),
        forward,
        torch.tensor([[1.0, 0.0]]),
        torch.tensor([[0.0, 1.0]]),
        rho._Calibration(1, 0, 0.2),
    )
    assert decision.predict("El panel está azul.", ("¿Azul?", "¿Está rojo?", "¿Verde?")) == [
        True,
        False,
        None,
    ]


def test_native_tiny_phi3_reconstructs_grouped_weights_without_meta_buffers(monkeypatch):
    torch = pytest.importorskip("torch")
    safetensors = pytest.importorskip("safetensors")
    from transformers import Phi3Config, Phi3Model

    config = Phi3Config(
        vocab_size=32,
        hidden_size=128,
        intermediate_size=256,
        num_attention_heads=4,
        num_key_value_heads=2,
        num_hidden_layers=1,
        pad_token_id=0,
        eos_token_id=2,
        max_position_embeddings=256,
        original_max_position_embeddings=128,
        partial_rotary_factor=0.75,
        rope_scaling={"type": "longrope", "short_factor": [1.0] * 12, "long_factor": [2.0] * 12},
        attn_implementation="sdpa",
    )
    rng = torch.Generator().manual_seed(731)
    tensors = {"embed_tokens.weight": torch.randn((32, 128), generator=rng).half()}
    for key in ("norm", "layers.0.input_layernorm", "layers.0.post_attention_layernorm"):
        tensors[f"{key}.weight"] = torch.ones(128, dtype=torch.float16)
    for layer, shape in {
        "self_attn.qkv_proj": (256, 128),
        "self_attn.o_proj": (128, 128),
        "mlp.gate_up_proj": (512, 128),
        "mlp.down_proj": (128, 256),
    }.items():
        name = f"layers.0.{layer}.weight"
        tensors[name] = torch.randint(-7, 8, shape, generator=rng, dtype=torch.int8)
        tensors[name + ".scale"] = torch.full(
            (shape[0], shape[1] // 128), 0.013, dtype=torch.float16
        )
    name = "layers.0.mlp.down_proj.weight"
    tensors[name][0, :] = -2
    tensors[name + ".scale"][0, 0] = 0.5
    tensors[name + ".scale"][0, 1] = 0.25
    source = SimpleNamespace(keys=tensors.keys, get_tensor=tensors.__getitem__)
    monkeypatch.setattr(safetensors, "safe_open", lambda *args, **kwargs: nullcontext(source))
    with torch.device("cpu"):
        model = rho._backbone(Path("fictitious.safetensors"), config)
    assert all(p.device.type == "cpu" for p in model.parameters())
    assert model.layers[0].mlp.down_proj.weight[0, 127:129].tolist() == [-1.0, -0.5]
    reference = Phi3Model(config).float().eval()
    expected = {}
    for key in reference.state_dict():
        if key + ".scale" in tensors:
            scales = tensors[key + ".scale"].float().repeat_interleave(128, dim=1)
            expected[key] = (tensors[key].float() * scales).half().float()
        else:
            expected[key] = tensors[key].float()
    reference.load_state_dict(expected, strict=True)
    ids = torch.tensor([[1, 2, 3, 0], [3, 2, 1, 4]])
    mask = ids.ne(0).long()
    with torch.inference_mode():
        hidden = model(input_ids=ids, attention_mask=mask, use_cache=False).last_hidden_state
        full = reference(input_ids=ids, attention_mask=mask, use_cache=False).last_hidden_state
    assert hidden.std().item() > 0.1
    torch.testing.assert_close(hidden, full, rtol=0, atol=0)
    for key, value in model.named_parameters():
        assert value.dtype == (torch.float32 if "norm" in key else torch.float16)
    assert all(b.dtype == torch.float32 and b.device.type == "cpu" for b in model.buffers())
    tensors.pop(name + ".scale")
    with pytest.raises(ValueError, match="group keys"):
        rho._backbone(Path("incomplete.safetensors"), config)
