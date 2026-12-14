"""Rho1 noul on CPU. Protocol: FataLabs/Rho1@66a31418e4541620905a3bd565fae891df37fd56."""

from __future__ import annotations

import json
import math
import re
from dataclasses import dataclass
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from tokenizers import Tokenizer
    from torch import Tensor
    from transformers import Phi3Model

_WINDOW = 2048
_PAD = 199999
_GROUP = 128


@dataclass(frozen=True)
class _Calibration:
    temperature: float
    abstain_confidence: float
    abstain_margin: float

    def __post_init__(self) -> None:
        for value in (self.temperature, self.abstain_confidence, self.abstain_margin):
            if type(value) not in (int, float) or not math.isfinite(value):
                raise ValueError("Invalid Rho1 calibration value")
        if self.temperature <= 0 or not (
            0 <= self.abstain_confidence <= 1 and 0 <= self.abstain_margin <= 1
        ):
            raise ValueError("Rho1 calibration outside valid range")

    def answer(self, yes: float, no: float) -> bool | None:
        yes, no = yes / self.temperature, no / self.temperature
        if not math.isfinite(yes) or not math.isfinite(no):
            raise ValueError("Non-finite Rho1 logits")
        runner_up = math.exp(-abs(yes - no))
        confidence = 1 / (1 + runner_up)
        margin = confidence - runner_up / (1 + runner_up)
        if confidence < self.abstain_confidence or margin < self.abstain_margin:
            return None
        return yes >= no


@dataclass(frozen=True)
class _Prompt:
    ids: list[int]
    options: list[slice]


def _validate(text: str, limit: int) -> None:
    if not isinstance(text, str) or len(text) > limit or not text.strip():
        raise ValueError("Invalid Rho1 context or question length")
    if re.search(r"[\x00\ud800-\udfff]", text):
        raise ValueError("Invalid Rho1 context or question character")


def _prompt(tokenizer: Tokenizer, context: list[int], question: str) -> _Prompt:
    _validate(question, 20_000)

    def encode(piece: str) -> list[int]:
        return tokenizer.encode(piece, add_special_tokens=False).ids

    # The training protocol tokenizes each segment independently, including option labels.
    ids = encode("<|user|>")
    ids += encode("Choose the single best option for the question below.\n\nContext:\n")
    ids += context
    ids += encode(f"\n\nQuestion:\n{question.strip()}\n")
    ids += encode("\nOptions:\n")
    options = []
    for index, option in enumerate(("yes", "no"), start=1):
        ids += encode(f"{index}. ")
        start = len(ids)
        ids += encode(option)
        if start == len(ids):
            raise ValueError("Rho1 option has no tokens")
        options.append(slice(start, len(ids)))
        ids += encode("\n")
    ids += encode("<|end|><|assistant|>")
    if len(ids) > _WINDOW or len(ids) - len(context) > _WINDOW - 16:
        raise ValueError("Rho1 prompt would truncate context or leave insufficient room")
    return _Prompt(ids, options)


def _dequantize(matrix: Tensor, scales: Tensor) -> Tensor:
    import torch

    rows, cols = matrix.shape
    if matrix.dtype != torch.int8 or cols % _GROUP or scales.shape != (rows, cols // _GROUP):
        raise ValueError("Invalid Rho1 INT8 group layout")
    if scales.dtype != torch.float16 or not torch.isfinite(scales).all():
        raise ValueError("Invalid Rho1 group scales")
    grouped = matrix.view(rows, -1, _GROUP).float()
    grouped.mul_(scales.float().unsqueeze(-1))
    return grouped.view(rows, cols).half()


def _cpu_layers(model: Phi3Model, projections: set[str]) -> None:
    import torch

    # CPU reference arithmetic is FP32. Only the current projection needs a full-size cast.
    class Projection(torch.nn.Module):
        def __init__(self, layer: torch.nn.Linear):
            super().__init__()
            if layer.bias is not None:
                raise ValueError("Unexpected bias in Rho1 projection")
            self.weight = layer.weight

        def forward(self, inputs: Tensor) -> Tensor:
            return torch.nn.functional.linear(inputs, self.weight.float())

    class Embeddings(torch.nn.Embedding):
        def forward(self, inputs: Tensor) -> Tensor:
            return super().forward(inputs).float()

    for name in projections:
        model.set_submodule(name, Projection(model.get_submodule(name)))
    model.embed_tokens = Embeddings.from_pretrained(
        model.embed_tokens.weight, padding_idx=model.embed_tokens.padding_idx
    )


def _backbone(path: Path, config) -> Phi3Model:
    import torch
    from safetensors import safe_open
    from transformers import Phi3Model
    from transformers.models.phi3.modeling_phi3 import Phi3RotaryEmbedding

    # Meta construction avoids a second backbone. Nonpersistent RoPE buffers need real storage.
    config.dtype = torch.float32
    with torch.device("meta"):
        model = Phi3Model(config)
    model.rotary_emb = Phi3RotaryEmbedding(config)
    model.requires_grad_(False)
    projections = {
        name for name, module in model.named_modules() if isinstance(module, torch.nn.Linear)
    }
    matrices = {f"{name}.weight" for name in projections}
    expected = set(model.state_dict()) | {f"{name}.scale" for name in matrices}
    with safe_open(path, framework="pt", device="cpu") as source:
        if set(source.keys()) != expected:
            raise ValueError("Rho1 backbone and INT8 group keys do not match")
        state = {
            name: source.get_tensor(name) for name in model.state_dict() if name not in matrices
        }
    if any(tensor.dtype != torch.float16 for tensor in state.values()):
        raise ValueError("Rho1 embeddings and norms must be FP16")
    for name in state:
        if name != "embed_tokens.weight":
            state[name] = state[name].float()
    # Separate mappings release the INT8 pages as each projection becomes FP16.
    for name in sorted(matrices):
        with safe_open(path, framework="pt", device="cpu") as source:
            state[name] = _dequantize(source.get_tensor(name), source.get_tensor(name + ".scale"))
    model.load_state_dict(state, strict=True, assign=True)
    _cpu_layers(model, projections)
    return model.eval()


@dataclass
class RhoDecision:
    tokenizer: Tokenizer
    model: Phi3Model
    query: Tensor
    option: Tensor
    calibration: _Calibration

    def predict(self, text: str, questions: tuple[str, ...]) -> list[bool | None]:
        if not questions:
            return []
        if len(questions) > 50:
            raise ValueError("Rho1 supports up to 50 independent questions")
        _validate(text, 200_000)
        context = self.tokenizer.encode(text, add_special_tokens=False).ids
        prompts = [_prompt(self.tokenizer, context, question) for question in questions]
        batch_size = min(32, _WINDOW // max(len(prompt.ids) for prompt in prompts))
        answers = []
        for start in range(0, len(prompts), batch_size):
            answers.extend(self._batch(prompts[start : start + batch_size]))
        return answers

    def _batch(self, prompts: list[_Prompt]) -> list[bool | None]:
        import torch

        width = max(len(prompt.ids) for prompt in prompts)
        ids = torch.full((len(prompts), width), _PAD, dtype=torch.long, device="cpu")
        mask = torch.zeros_like(ids)
        for i, prompt in enumerate(prompts):
            ids[i, : len(prompt.ids)] = torch.tensor(prompt.ids, device="cpu")
            mask[i, : len(prompt.ids)] = 1
        with torch.inference_mode(), torch.autocast("cpu", enabled=False):
            states = self.model(
                input_ids=ids, attention_mask=mask, use_cache=False
            ).last_hidden_state
            if states.dtype != torch.float32 or states.shape[:2] != ids.shape:
                raise ValueError("Expected Rho1 FP32 states for every input token")
            scores = self._scores(states, prompts)
            return [self.calibration.answer(yes, no) for yes, no in scores.tolist()]

    def _scores(self, states: Tensor, prompts: list[_Prompt]) -> Tensor:
        import torch

        positions = [len(prompt.ids) - 1 for prompt in prompts]
        decisions = states[torch.arange(len(prompts), device="cpu"), positions]
        spans = states.new_zeros((len(prompts), 2, states.shape[1]))
        for index, prompt in enumerate(prompts):
            for option, span in enumerate(prompt.options):
                spans[index, option, span] = 1
        pooled = (spans @ states) / spans.sum(-1, keepdim=True)
        queries = torch.nn.functional.linear(decisions, self.query)
        options = torch.nn.functional.linear(pooled, self.option)
        return torch.einsum("bd,bod->bo", queries, options) / math.sqrt(self.query.shape[0])


def load(folder: Path, *, threads: int) -> RhoDecision:
    if threads < 1:
        raise ValueError("Rho1 requires at least one CPU thread")
    bundle = folder / "versions" / "int8_g128"
    calibration = json.loads((bundle / "calibration.json").read_text(encoding="utf-8"))
    if calibration["calibrated"] is not True or calibration.get("per_family"):
        raise ValueError("Rho1 requires calibrated global thresholds")
    policy = _Calibration(
        calibration["temperature"], calibration["abstain_confidence"], calibration["abstain_margin"]
    )
    settings = json.loads((bundle / "config.json").read_text(encoding="utf-8"))
    if (
        settings["model_type"] != "phi3"
        or settings["rho1"]["variant"] != "int8_g128"
        or settings["vocab_size"] != 200064
        or settings["hidden_size"] != 3072
        or settings["pad_token_id"] != _PAD
    ):
        raise ValueError("Unexpected Rho1 INT8 configuration")

    import torch
    from safetensors import safe_open
    from tokenizers import Tokenizer
    from transformers import Phi3Config

    torch.set_num_threads(threads)
    tokenizer = Tokenizer.from_file(str(bundle / "tokenizer.json"))
    tokenizer.no_padding()
    tokenizer.no_truncation()
    with safe_open(bundle / "head.safetensors", framework="pt", device="cpu") as source:
        query = source.get_tensor("W_q.weight")
        option = source.get_tensor("W_o.weight")
    if any(
        weight.dtype != torch.float32 or weight.shape != (512, 3072) for weight in (query, option)
    ):
        raise ValueError("Unexpected Rho1 decision head dimensions or dtype")
    config = Phi3Config.from_dict(settings, attn_implementation="sdpa", use_cache=False)
    with torch.device("cpu"):
        model = _backbone(bundle / "model.safetensors", config)
    return RhoDecision(tokenizer, model, query, option, policy)
