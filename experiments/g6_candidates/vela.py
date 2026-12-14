"""Offline CPU binary decisions with the split Vela 3.1 pico 150M ONNX export."""

from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path
from typing import TYPE_CHECKING

import numpy as np

if TYPE_CHECKING:
    from onnxruntime import InferenceSession
    from tokenizers import Tokenizer


@dataclass(frozen=True)
class _Config:
    bos: int
    eos: int
    question: int
    option: int
    separator: int
    user: int
    vocab_size: int
    hidden_size: int
    max_tokens: int

    @classmethod
    def read(cls, path: Path) -> _Config:
        config = json.loads(path.read_text(encoding="utf-8"))
        decision = config["decision"]
        if decision["model"] != "vela3.1-pico-150m":
            raise ValueError("Expected the Vela 3.1 pico 150M decision config")
        markers = decision["marker_ids"]
        return cls(
            bos=config["bos_token_id"],
            eos=config["eos_token_id"],
            question=markers["[Q]"],
            option=markers["[O]"],
            separator=markers["[SEP_SCHEMA]"],
            user=markers["[SEG_user]"],
            vocab_size=decision["n_vocab_base"],
            hidden_size=config["hidden_size"],
            max_tokens=decision["max_len"],
        )


class Vela:
    def __init__(
        self,
        config: _Config,
        tokenizer: Tokenizer,
        encoder: InferenceSession,
        head: InferenceSession,
    ) -> None:
        self._config = config
        self._tokenizer = tokenizer
        self._encoder = encoder
        self._head = head
        # Vela's render31 fixes the Noul option names and order even for Spanish questions.
        self._no_ids = self._tokens("no")
        self._yes_ids = self._tokens("yes")

    def _tokens(self, text: str) -> list[int]:
        return self._tokenizer.encode(text, add_special_tokens=False).ids

    def _decide(self, text_ids: list[int], question: str) -> bool:
        cfg = self._config
        ids = [cfg.bos, cfg.question, *self._tokens(question)]
        no_pos = len(ids)
        ids.extend([cfg.option, *self._no_ids])
        yes_pos = len(ids)
        ids.extend([cfg.option, *self._yes_ids, cfg.separator])
        pool_start = len(ids)
        ids.extend([cfg.user, *text_ids])
        pool_end = len(ids)
        ids.append(cfg.eos)
        if len(ids) > cfg.max_tokens:
            raise ValueError(f"Vela input has {len(ids)} tokens, limit is {cfg.max_tokens}")

        input_ids = np.array([ids], dtype=np.int64)
        (hidden,) = self._encoder.run(
            None, {"input_ids": input_ids, "attention_mask": np.ones_like(input_ids)}
        )
        if hidden.shape != (1, len(ids), cfg.hidden_size) or hidden.dtype != np.float32:
            raise ValueError("Vela encoder returned an incompatible hidden tensor")
        (logits,) = self._head.run(
            ["logits"],
            {
                "hidden": hidden,
                "q_pos": np.array([1], dtype=np.int64),
                "opt_pos": np.array([[no_pos, yes_pos]], dtype=np.int64),
                "opt_mask": np.ones((1, 2), dtype=np.bool_),
                "pool_start": np.array([pool_start], dtype=np.int64),
                "pool_end": np.array([pool_end], dtype=np.int64),
            },
        )
        if logits.shape != (1, 2) or not np.isfinite(logits).all():
            raise ValueError("Vela decision head must return two finite logits")
        # For two options, p(yes) >= 0.5 is equivalent to comparing the logits.
        return bool(logits[0, 1] >= logits[0, 0])

    def predict(self, text: str, questions: tuple[str, ...]) -> list[bool | None]:
        if not questions:
            return []
        text_ids = self._tokens(text)
        return [self._decide(text_ids, question) for question in questions]


def load(folder: Path, *, threads: int) -> Vela:
    if threads < 1:
        raise ValueError("Vela threads must be positive")

    from onnxruntime import InferenceSession, SessionOptions
    from tokenizers import Tokenizer

    config = _Config.read(folder / "config.json")
    tokenizer = Tokenizer.from_file(str(folder / "tokenizer.json"))
    if tokenizer.get_vocab_size() != config.vocab_size:
        raise ValueError("Vela tokenizer does not match the base vocabulary in config.json")
    tokenizer.no_truncation()
    tokenizer.no_padding()

    options = SessionOptions()
    options.intra_op_num_threads = threads
    options.inter_op_num_threads = 1
    providers = ["CPUExecutionProvider"]
    encoder = InferenceSession(
        str(folder / "onnx" / "encoder_q8_xdown.onnx"), options, providers=providers
    )
    head = InferenceSession(str(folder / "onnx" / "head.onnx"), options, providers=providers)
    return Vela(config, tokenizer, encoder, head)
