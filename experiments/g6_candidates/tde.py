"""Offline NLI head of jul879n/tde-es-en-lite-v2 at 949207d162d7828fa164ef6e903fd056f163347a."""

from __future__ import annotations

import math
from dataclasses import dataclass
from pathlib import Path
from struct import Struct
from typing import TYPE_CHECKING

import numpy as np
from numpy.typing import NDArray

if TYPE_CHECKING:
    from onnxruntime import InferenceSession
    from tokenizers import Tokenizer

_HEAD_HEADER = Struct("<4sIII")
_MATRIX_HEADER = Struct("<II")
_WIDTH = 384
_MAX_TOKENS = 512
_LOW_CONFIDENCE = 0.35
_HIGH_CONFIDENCE = 0.65
_INVERSE_SQRT_TWO = math.sqrt(0.5)


@dataclass(frozen=True)
class _ClaimHead:
    hidden_weights: NDArray[np.float32]
    hidden_bias: NDArray[np.float32]
    output_weights: NDArray[np.float32]
    output_bias: float

    def probability(self, state: NDArray[np.float32], claim: NDArray[np.float32]) -> float:
        pair = np.concatenate((state, claim, state * claim, np.abs(state - claim)))
        hidden = np.einsum("ij,j->i", self.hidden_weights, pair) + self.hidden_bias
        activated = np.fromiter(
            (
                0.5 * value * (1.0 + math.erf(value * _INVERSE_SQRT_TWO))
                for value in map(float, hidden)
            ),
            dtype=np.float32,
            count=hidden.size,
        )
        logit = float(np.sum(self.output_weights * activated)) + self.output_bias
        if not math.isfinite(logit):
            raise ValueError("TDE claim head produced a non-finite logit")
        tail = math.exp(-abs(logit))
        return 1.0 / (1.0 + tail) if logit >= 0.0 else tail / (1.0 + tail)


def _read_head(path: Path) -> _ClaimHead:
    raw = path.read_bytes()
    if len(raw) < _HEAD_HEADER.size:
        raise ValueError("universal.bin header is truncated")
    magic, version, width, hidden_units = _HEAD_HEADER.unpack_from(raw)
    if (magic, version, width) != (b"TDEU", 3, _WIDTH) or hidden_units < 1:
        raise ValueError("universal.bin has an incompatible TDEU header")
    offset = _HEAD_HEADER.size

    def read_matrix(rows: int, cols: int) -> NDArray[np.float32]:
        nonlocal offset
        start = offset + _MATRIX_HEADER.size
        offset = start + rows * cols * np.dtype("<f4").itemsize
        if len(raw) < offset:
            raise ValueError("universal.bin matrix is truncated")
        if _MATRIX_HEADER.unpack_from(raw, start - _MATRIX_HEADER.size) != (rows, cols):
            raise ValueError("universal.bin matrix shape is invalid")
        matrix = np.frombuffer(raw, dtype="<f4", count=rows * cols, offset=start)
        if not np.all(np.isfinite(matrix)):
            raise ValueError("universal.bin matrix contains non-finite values")
        return matrix.reshape(rows, cols)

    hidden_weights = read_matrix(hidden_units, 4 * width)
    hidden_bias = read_matrix(hidden_units, 1)[:, 0]
    output_weights = read_matrix(1, hidden_units)[0]
    output_bias = float(read_matrix(1, 1).item())
    if offset != len(raw):
        raise ValueError("universal.bin has trailing data")
    return _ClaimHead(hidden_weights, hidden_bias, output_weights, output_bias)


def _unsupported_state(text: str) -> bool:
    letters = [char for char in text if char.isalpha()]
    if not letters:
        return not any(char.isalnum() for char in text)
    latin = sum(ord(char) <= 0x24F or 0x1E00 <= ord(char) <= 0x1EFF for char in letters)
    return 2 * latin < len(letters)


def _proposition(question: str) -> str:
    claim = question.strip().removeprefix("¿").removesuffix("?").strip()
    if not claim:
        raise ValueError("TDE requires a non-empty binary question")
    return claim


def _verdict(probability: float) -> bool | None:
    if _LOW_CONFIDENCE < probability < _HIGH_CONFIDENCE:
        return None
    return probability >= 0.5


@dataclass(frozen=True)
class _Tde:
    session: InferenceSession
    tokenizer: Tokenizer
    head: _ClaimHead

    def _embed(self, text: str) -> NDArray[np.float32]:
        tokens = self.tokenizer.encode(f"query: {text}", add_special_tokens=True)
        feed = {
            "input_ids": np.array([tokens.ids], dtype=np.int64),
            "attention_mask": np.array([tokens.attention_mask], dtype=np.int64),
        }
        (embedding,) = self.session.run(["embedding"], feed)
        if embedding.shape != (1, _WIDTH) or not np.all(np.isfinite(embedding)):
            raise ValueError("TDE encoder returned an invalid embedding")
        return embedding[0]

    def predict(self, text: str, questions: tuple[str, ...]) -> list[bool | None]:
        claims = [_proposition(question) for question in questions]
        if not claims:
            return []
        if _unsupported_state(text):
            return [None] * len(claims)
        state = self._embed(text)
        return [_verdict(self.head.probability(state, self._embed(claim))) for claim in claims]


def load(folder: Path, *, threads: int) -> _Tde:
    if threads < 1:
        raise ValueError("TDE threads must be positive")

    from onnxruntime import InferenceSession, SessionOptions
    from tokenizers import Tokenizer

    head = _read_head(folder / "universal.bin")
    tokenizer = Tokenizer.from_file(str(folder / "tokenizer.json"))
    tokenizer.no_padding()
    tokenizer.enable_truncation(max_length=_MAX_TOKENS)

    options = SessionOptions()
    options.intra_op_num_threads = threads
    options.inter_op_num_threads = 1
    options.add_session_config_entry("session.intra_op.allow_spinning", "0")
    options.add_session_config_entry("session.inter_op.allow_spinning", "0")
    session = InferenceSession(
        str(folder / "encoder_int8.onnx"), sess_options=options, providers=["CPUExecutionProvider"]
    )
    return _Tde(session, tokenizer, head)
