from __future__ import annotations

import json
from math import exp, isfinite
from typing import TYPE_CHECKING

import numpy as np

if TYPE_CHECKING:
    from pathlib import Path

    from onnxruntime import InferenceSession
    from tokenizers import Tokenizer


_MAX_SEQUENCE_TOKENS = 512


class UnoDecision:
    def __init__(
        self, *, session: InferenceSession, tokenizer: Tokenizer, temperature: float
    ) -> None:
        self._session = session
        self._tokenizer = tokenizer
        self._temperature = temperature
        self._bos_id = self._special_token_id("<bos>")
        self._separator_id = self._special_token_id("<eos>")
        mask_id = self._special_token_id("<mask>")
        self._no_option = [mask_id, *self._tokenize(" false: No")]
        self._yes_option = [mask_id, *self._tokenize(" true: Yes")]

    def predict(self, text: str, questions: tuple[str, ...]) -> list[bool | None]:
        if not questions:
            return []
        state_ids = self._tokenize(text)
        return [self._decide(state_ids, question) for question in questions]

    def _special_token_id(self, token: str) -> int:
        token_id = self._tokenizer.token_to_id(token)
        if token_id is None:
            raise ValueError(f"UNO tokenizer is missing {token}")
        return token_id

    def _tokenize(self, text: str) -> list[int]:
        return self._tokenizer.encode(text, add_special_tokens=False).ids

    def _decide(self, state_ids: list[int], question: str) -> bool:
        question_ids = self._tokenize(f"noul question: {question}")
        prefix = [
            self._bos_id,
            *question_ids,
            self._separator_id,
            *self._no_option,
            *self._yes_option,
            self._separator_id,
        ]
        state_budget = _MAX_SEQUENCE_TOKENS - len(prefix) - 1
        if state_budget < 0:
            raise ValueError("UNO question and option markers exceed the sequence limit")

        ids = [*prefix, *state_ids[:state_budget], self._separator_id]
        no_marker = len(question_ids) + 2
        yes_marker = no_marker + len(self._no_option)
        (logits,) = self._session.run(
            ["logits"],
            {
                "input_ids": np.array([ids], dtype=np.int64),
                "attention_mask": np.ones((1, len(ids)), dtype=np.int64),
                "marker_pos": np.array([[no_marker, yes_marker]], dtype=np.int64),
                "marker_mask": np.ones((1, 2), dtype=np.bool_),
                "qtype": np.zeros(1, dtype=np.int64),
            },
        )
        # The reference argmax keeps the first option (false) when both logits tie.
        return _probability_yes(logits, self._temperature) > 0.5


def _probability_yes(logits: np.ndarray, temperature: float) -> float:
    if logits.shape != (1, 2) or not np.isfinite(logits).all():
        raise ValueError("UNO expected two finite binary logits")
    no_logit, yes_logit = map(float, logits[0])
    max_logit = max(no_logit, yes_logit)
    no_score = exp((no_logit - max_logit) / temperature)
    yes_score = exp((yes_logit - max_logit) / temperature)
    return yes_score / (no_score + yes_score)


def load(folder: Path, *, threads: int) -> UnoDecision:
    if threads < 1:
        raise ValueError("UNO requires at least one CPU thread")
    calibration = json.loads((folder / "calibration.json").read_text(encoding="utf-8"))
    temperature = calibration["temperatures"]["noul"]
    if isinstance(temperature, bool) or not isinstance(temperature, (int, float)):
        raise ValueError("UNO calibration temperature must be numeric")
    if not isfinite(temperature) or temperature <= 0:
        raise ValueError("UNO calibration temperature must be finite and positive")

    import onnxruntime as ort
    from tokenizers import Tokenizer

    tokenizer = Tokenizer.from_file(str(folder / "tokenizer.json"))
    tokenizer.no_padding()
    tokenizer.no_truncation()
    options = ort.SessionOptions()
    options.intra_op_num_threads = threads
    options.inter_op_num_threads = 1
    session = ort.InferenceSession(
        str(folder / "model_int8.onnx"), sess_options=options, providers=["CPUExecutionProvider"]
    )
    return UnoDecision(session=session, tokenizer=tokenizer, temperature=temperature)
