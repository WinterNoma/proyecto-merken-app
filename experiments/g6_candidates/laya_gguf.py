from __future__ import annotations

import math
import re
from collections.abc import Callable
from dataclasses import dataclass
from hashlib import sha256
from pathlib import Path

import numpy as np
import torch
import torch.nn.functional as functional
from gguf import GGUFReader
from gguf.gguf_reader import ReaderTensor
from gguf.quants import dequantize
from tokenizers import Tokenizer
from tokenizers.models import BPE
from torch import Tensor

_FILENAME = "Laya-Multilingual-Q8_0-embd-Q5_K.gguf"
_ARCH = "modern-bert"
_DECISION = f"{_ARCH}.decision"
_VOCAB = "tokenizer.ggml"
_SYSTEMONE_SHA256 = "44d167f7c85668a49f64b534fc0a4dd8a04d423d8fbd2bf3306d232229aa9f52"
_NOUL_TYPE = 2
_CARD_CONTEXT_TOKENS = 1024
_MARKER_TEXT = "<mask>"
_METASPACE = "▁"
_LINE_RUNS = re.compile(r"[^\n]+|\n+")
_WORDS = re.compile(r"▁[^▁]*")


def _metadata(reader: GGUFReader, key: str) -> object:
    field = reader.get_field(key)
    if field is None:
        raise ValueError(f"Laya GGUF metadata missing {key}")
    return field.contents()


def _integer(reader: GGUFReader, key: str) -> int:
    value = _metadata(reader, key)
    if type(value) is not int or value <= 0:
        raise ValueError(f"Laya GGUF requires a positive integer for {key}")
    return value


@dataclass(frozen=True)
class _MmBertTokenizer:
    bpe: Tokenizer
    special_ids: dict[str, int]
    specials: re.Pattern[str]

    @classmethod
    def build(
        cls, vocabulary: list[str], types: list[int], merges: list[str], unknown: int
    ) -> _MmBertTokenizer:
        if len(vocabulary) != len(types) or not 0 <= unknown < len(vocabulary):
            raise ValueError("Invalid Laya vocabulary or unknown token")
        vocab = {text: index for index, text in enumerate(vocabulary)}
        if len(vocab) != len(vocabulary):
            raise ValueError("Duplicate token in Laya vocabulary")
        merge_pairs = [tuple(merge.split(" ", 1)) for merge in merges]
        model = BPE(vocab, merge_pairs, unk_token=vocabulary[unknown], byte_fallback=True)
        special_ids = {
            text: vocab[text] for text, kind in zip(vocabulary, types) if kind in (2, 3, 4)
        }
        names = sorted(special_ids, key=lambda name: len(name.encode()), reverse=True)
        specials = re.compile("(" + "|".join(map(re.escape, names)) + ")")
        return cls(Tokenizer(model), special_ids, specials)

    def encode(self, text: str) -> list[int]:
        ids = []
        for fragment in self.specials.split(text):
            if fragment in self.special_ids:
                ids.append(self.special_ids[fragment])
            elif fragment:
                ids.extend(self._encode_fragment(fragment))
        return ids

    def _encode_fragment(self, fragment: str) -> list[int]:
        ids = []
        # llama.cpp b13171 groups LF runs and starts every other mmBERT fragment with metaspace.
        for run in _LINE_RUNS.findall(fragment.replace(" ", _METASPACE)):
            if run.startswith("\n"):
                index = self.bpe.token_to_id(run)
                ids.extend(
                    [index]
                    if index is not None
                    else self.bpe.encode(run, add_special_tokens=False).ids
                )
            else:
                words = run if run.startswith(_METASPACE) else _METASPACE + run
                for word in _WORDS.findall(words):
                    ids.extend(self.bpe.encode(word, add_special_tokens=False).ids)
        return ids


@dataclass(frozen=True)
class _BinaryPrompt:
    encode: Callable[[str], list[int]]
    bos: int
    sep: int
    marker: int
    head_limit: int
    context_limit: int

    def encode_payload(self, text: str) -> list[int]:
        return self.encode(text.replace(_MARKER_TEXT, " "))

    def prepare(self, question: str, state_tokens: list[int]) -> tuple[list[int], tuple[int, int]]:
        if not question.strip():
            raise ValueError("Laya requires a non-empty question")
        question_ids = self.encode_payload(f"noul question: {question}")
        no = self.encode(" false: no, the statement does not hold")[:48]
        yes = self.encode(" true: yes, the statement holds")[:48]
        option_size = len(no) + len(yes) + 2
        if option_size + 16 > self.head_limit:
            option_limit = max(4, (self.head_limit - min(self.head_limit, 16)) // 2) - 1
            no, yes = no[:option_limit], yes[:option_limit]
            option_size = len(no) + len(yes) + 2
        question_limit = max(8, self.head_limit - min(self.head_limit, option_size))
        header = [self.bos, *question_ids[:question_limit], self.sep]
        markers = (len(header), len(header) + 1 + len(no))
        ids = [*header, self.marker, *no, self.marker, *yes, self.sep, *state_tokens, self.sep]
        if ids.count(self.marker) != len(markers):
            raise ValueError("Laya prompt requires exactly two option markers")
        if len(ids) > self.context_limit:
            raise ValueError(f"Laya prompt has {len(ids)} tokens, limit {self.context_limit}")
        return ids, markers


def _binary_probability(scores: tuple[float, float], temperature: float) -> float:
    if not all(map(math.isfinite, scores)):
        raise ValueError("Laya returned non-finite binary scores")
    peak = max(scores)
    no, yes = (math.exp((score - peak) / temperature) for score in scores)
    return yes / (no + yes)


@dataclass(frozen=True)
class Laya:
    prompt: _BinaryPrompt
    score: Callable[[list[int], tuple[int, int]], tuple[float, float]]
    temperature: float

    def predict(self, text: str, questions: tuple[str, ...]) -> list[bool | None]:
        if not questions:
            return []
        state_tokens = self.prompt.encode_payload(text)
        answers: list[bool | None] = []
        for question in questions:
            ids, markers = self.prompt.prepare(question, state_tokens)
            probability = _binary_probability(self.score(ids, markers), self.temperature)
            answers.append(probability > 0.5)
        return answers


@dataclass(frozen=True)
class _Projection:
    weight: Tensor
    bias: Tensor | None = None

    def __call__(self, x: Tensor) -> Tensor:
        return functional.linear(x, self.weight, self.bias)


@dataclass(frozen=True)
class _LayerNorm:
    weight: Tensor
    epsilon: float
    bias: Tensor | None = None

    def __call__(self, x: Tensor) -> Tensor:
        return functional.layer_norm(x, self.weight.shape, self.weight, self.bias, self.epsilon)


def _rotate_halves(x: Tensor, sine: Tensor, cosine: Tensor) -> Tensor:
    left, right = x.chunk(2, dim=-1)
    return torch.cat((cosine * left - sine * right, cosine * right + sine * left), dim=-1)


@dataclass(frozen=True)
class _Block:
    attn_norm: _LayerNorm | None
    qkv: _Projection
    attn_out: _Projection
    ffn_norm: _LayerNorm
    up: _Projection
    down: _Projection
    heads: int
    gated: bool

    def forward(
        self, x: Tensor, *, rope: tuple[Tensor, Tensor] | None, mask: Tensor | None
    ) -> Tensor:
        qkv_input = x if self.attn_norm is None else self.attn_norm(x)
        qkv = self.qkv(qkv_input).reshape(len(x), 3, self.heads, -1).permute(1, 2, 0, 3)
        query, key, value = qkv.unbind()
        if rope is not None:
            query = _rotate_halves(query, *rope)
            key = _rotate_halves(key, *rope)
        attended = functional.scaled_dot_product_attention(query, key, value, attn_mask=mask)
        x = x + self.attn_out(attended.transpose(0, 1).reshape_as(x))
        activated = self.up(self.ffn_norm(x))
        if self.gated:
            gate, value = activated.chunk(2, dim=-1)
            activated = functional.gelu(gate) * value
        else:
            activated = functional.relu(activated)
        return x + self.down(activated)


@dataclass(frozen=True)
class _Network:
    embeddings: ReaderTensor
    embed_norm: _LayerNorm
    encoder: tuple[_Block, ...]
    encoder_norm: _LayerNorm
    head: tuple[_Block, ...]
    type_embedding: Tensor
    scorer_norm: _LayerNorm
    scorer_inner: _Projection
    scorer_output: _Projection
    global_freq: Tensor
    local_freq: Tensor
    local_window: int
    global_period: int

    @torch.inference_mode()
    def logits(self, ids: list[int], markers: tuple[int, int]) -> tuple[float, float]:
        # Advanced indexing copies just the requested Q5_K rows out of the read-only memory map.
        rows = self.embeddings.data[ids]
        x = self.embed_norm(torch.from_numpy(dequantize(rows, self.embeddings.tensor_type)))
        positions = torch.arange(len(ids))
        global_angles = positions[:, None] * self.global_freq
        local_angles = positions[:, None] * self.local_freq
        global_rope = (global_angles.sin(), global_angles.cos())
        local_rope = (local_angles.sin(), local_angles.cos())
        mask = (positions[:, None] - positions).abs() <= self.local_window // 2
        for index, layer in enumerate(self.encoder):
            local = self.local_window > 0 and index % self.global_period != 0
            x = layer.forward(
                x, rope=local_rope if local else global_rope, mask=mask if local else None
            )
        x = self.encoder_norm(x) + self.type_embedding[_NOUL_TYPE]
        for layer in self.head:
            x = layer.forward(x, rope=None, mask=None)
        x = self.scorer_norm(x[list(markers)])
        scores = self.scorer_output(functional.gelu(self.scorer_inner(x)))
        return float(scores[0, 0]), float(scores[1, 0])


class _Weights:
    def __init__(self, reader: GGUFReader):
        self.tensors = {tensor.name: tensor for tensor in reader.tensors}
        self.width = _integer(reader, f"{_ARCH}.embedding_length")
        self.heads = _integer(reader, f"{_ARCH}.attention.head_count")
        self.epsilon = float(_metadata(reader, f"{_ARCH}.attention.layer_norm_epsilon"))
        if self.width % (2 * self.heads) or not math.isfinite(self.epsilon) or self.epsilon <= 0:
            raise ValueError("Invalid Laya head dimension or layer norm epsilon")

    def tensor(self, name: str, shape: tuple[int, ...]) -> Tensor:
        stored = self.tensors.get(name)
        if stored is None or tuple(reversed(stored.shape)) != shape:
            raise ValueError(f"Laya GGUF requires {name} with shape {shape}")
        array = np.array(dequantize(stored.data, stored.tensor_type), dtype=np.float32, copy=True)
        return torch.from_numpy(array)

    def norm(self, name: str, *, bias: bool = False) -> _LayerNorm:
        shape = (self.width,)
        scale = self.tensor(f"{name}.weight", shape)
        offset = self.tensor(f"{name}.bias", shape) if bias else None
        return _LayerNorm(scale, self.epsilon, offset)

    def linear(self, name: str, rows: int, cols: int, *, bias: bool) -> _Projection:
        weight = self.tensor(f"{name}.weight", (rows, cols))
        offset = self.tensor(f"{name}.bias", (rows,)) if bias else None
        return _Projection(weight, offset)

    def block(self, index: int, ffn: int, *, head: bool) -> _Block:
        base = f"blk.{index}"
        width = self.width
        return _Block(
            self.norm(f"{base}.attn_norm", bias=head) if index else None,
            self.linear(f"{base}.attn_qkv", 3 * width, width, bias=head),
            self.linear(f"{base}.attn_output", width, width, bias=head),
            self.norm(f"{base}.ffn_norm", bias=head),
            self.linear(f"{base}.ffn_up", ffn if head else 2 * ffn, width, bias=head),
            self.linear(f"{base}.ffn_down", width, ffn, bias=head),
            self.heads,
            not head,
        )


def _weights(reader: GGUFReader) -> _Network:
    weights = _Weights(reader)
    depth = _integer(reader, f"{_ARCH}.block_count")
    head_layers = _integer(reader, f"{_DECISION}.block_count")
    ffn = _metadata(reader, f"{_ARCH}.feed_forward_length")
    if depth <= head_layers or len(ffn) != depth or any(width <= 0 for width in ffn):
        raise ValueError("Invalid Laya encoder and decision-head dimensions")
    hidden = weights.width
    head_width = hidden // weights.heads
    embedding = weights.tensors.get("token_embd.weight")
    vocab_size = _integer(reader, f"{_ARCH}.vocab_size")
    if embedding is None or tuple(embedding.shape) != (hidden, vocab_size):
        raise ValueError("Invalid Laya embedding matrix")
    encoder = depth - head_layers
    frequencies = -torch.arange(0, head_width, 2, dtype=torch.float32) / head_width
    rope_freq = float(_metadata(reader, f"{_ARCH}.rope.freq_base"))
    local_freq = float(_metadata(reader, f"{_ARCH}.rope.freq_base_swa"))
    scalar_scorer = _Projection(
        weights.tensor("cls.output.weight", (hidden,)).unsqueeze(0),
        weights.tensor("cls.output.bias", (1,)),
    )
    return _Network(
        embedding,
        weights.norm("token_embd_norm"),
        tuple(weights.block(i, ffn[i], head=False) for i in range(encoder)),
        weights.norm("output_norm"),
        tuple(weights.block(i, ffn[i], head=True) for i in range(encoder, depth)),
        weights.tensor("token_types.weight", (3, hidden)),
        weights.norm("cls.norm", bias=True),
        weights.linear("cls", hidden, hidden, bias=True),
        scalar_scorer,
        rope_freq**frequencies,
        local_freq**frequencies,
        _integer(reader, f"{_ARCH}.attention.sliding_window"),
        _integer(reader, f"{_ARCH}.attention.sliding_window_pattern"),
    )


def _read_prompt(reader: GGUFReader) -> _BinaryPrompt:
    vocab = _metadata(reader, f"{_VOCAB}.tokens")
    types = _metadata(reader, f"{_VOCAB}.token_type")
    merges = _metadata(reader, f"{_VOCAB}.merges")
    unknown = _integer(reader, f"{_VOCAB}.unknown_token_id")
    tokenizer = _MmBertTokenizer.build(vocab, types, merges, unknown)
    special_ids = {
        "<bos>": _integer(reader, f"{_VOCAB}.bos_token_id"),
        "<eos>": _integer(reader, f"{_VOCAB}.seperator_token_id"),
        _MARKER_TEXT: _integer(reader, f"{_VOCAB}.mask_token_id"),
    }
    if any(tokenizer.special_ids.get(text) != index for text, index in special_ids.items()):
        raise ValueError("Laya GGUF has unsupported systemone special tokens")
    return _BinaryPrompt(
        tokenizer.encode,
        special_ids["<bos>"],
        special_ids["<eos>"],
        special_ids[_MARKER_TEXT],
        _integer(reader, f"{_DECISION}.max_head_tokens"),
        min(_integer(reader, f"{_ARCH}.context_length"), _CARD_CONTEXT_TOKENS),
    )


def _temperature(reader: GGUFReader) -> float:
    for key in (f"{_DECISION}.temperature.noul.2", f"{_DECISION}.temperature.noul"):
        if reader.get_field(key) is not None:
            temperature = float(_metadata(reader, key))
            if not math.isfinite(temperature) or temperature <= 0:
                raise ValueError(f"Invalid Laya temperature: {key}")
            return temperature
    return 1.0


def load(folder: Path, *, threads: int) -> Laya:
    if type(threads) is not int or threads <= 0:
        raise ValueError("Laya requires a positive CPU thread count")
    reader = GGUFReader(folder / _FILENAME)
    expected = {
        "general.architecture": _ARCH,
        f"{_DECISION}.type": "laya",
        f"{_ARCH}.attention.causal": False,
        f"{_ARCH}.hidden_activation": "gelu",
        f"{_ARCH}.rope.scaling.type": "none",
        f"{_VOCAB}.model": "gpt2",
        f"{_VOCAB}.pre": "mmbert",
        f"{_VOCAB}.token_type_count": 3,
    }
    for key, value in expected.items():
        if _metadata(reader, key) != value:
            raise ValueError(f"Unsupported Laya GGUF metadata: {key}")
    template = _metadata(reader, "tokenizer.chat_template.systemone")
    if sha256(template.encode()).hexdigest() != _SYSTEMONE_SHA256:
        raise ValueError("Unsupported Laya systemone template")
    temperature = _temperature(reader)
    prompt = _read_prompt(reader)
    # G6 runs one measured model in its own worker, so this setting belongs to that process.
    torch.set_num_threads(threads)
    return Laya(prompt, _weights(reader).logits, temperature)
