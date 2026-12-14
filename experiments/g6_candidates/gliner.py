"""CPU entity extraction for the GLiNER2.5 multi-v1 INT4 ONNX export."""

from __future__ import annotations

import re
import unicodedata
from typing import TYPE_CHECKING

import numpy as np
from tokenizers import Tokenizer

if TYPE_CHECKING:
    from pathlib import Path

    from onnxruntime import InferenceSession

_SCHEMA = ("(", "[P]", "entities", "(", "[E]", "síntoma", ")", ")", "[SEP_TEXT]")
_QUERY_SLOT = _SCHEMA.index("[E]")
_MAX_INPUT_TOKENS = 4096
_BOUNDARY_OUTPUTS = ["pair_logits", "candidate_indices", "candidate_valid"]


def _split_words(text: str) -> list[tuple[str, int, int]]:
    model_text = text if text.endswith((".", "!", "?")) else text + "."
    marks = "".join(sorted({char for char in text if unicodedata.category(char).startswith("M")}))
    word = rf"[\w\u200c\u200d{re.escape(marks)}]"
    pattern = (
        r"(?:https?://|www\.)\S+|[\w.+-]+@[a-z0-9.-]+\.[a-z]{2,}|@[a-z0-9_]+"
        rf"|{word}+(?:-{word}+)*|\S"
    )
    return [
        (match.group().lower(), match.start(), min(match.end(), len(text)))
        for match in re.finditer(pattern, model_text, re.IGNORECASE)
    ]


def _decode_spans(
    words: list[tuple[str, int, int]],
    logits: np.ndarray,
    indices: np.ndarray,
    valid: np.ndarray,
) -> list[tuple[int, int]]:
    if (
        logits.ndim != 3
        or logits.shape[:2] != (1, 1)
        or indices.shape != (*logits.shape, 2)
        or valid.shape != logits.shape
    ):
        raise ValueError("Unexpected GLiNER boundary output shapes")

    ranked = []
    for logit, (first, past_end), is_valid in zip(
        logits[0, 0], indices[0, 0], valid[0, 0], strict=True
    ):
        if not is_valid:
            continue
        if not (0 <= first < past_end <= len(words)) or not np.isfinite(logit):
            raise ValueError("Invalid GLiNER boundary candidate")
        if logit >= 0:  # GLiNER extract_entities threshold 0.5 after sigmoid.
            start, end = words[first][1], words[past_end - 1][2]
            if start < end:
                ranked.append((-float(logit), start, end))

    selected: list[tuple[int, int]] = []
    for _, start, end in sorted(ranked):
        if all(end <= prior_start or prior_end <= start for prior_start, prior_end in selected):
            selected.append((start, end))
    return sorted(selected)


class GlinerSymptoms:
    def __init__(self, tokenizer: Tokenizer, encoder: InferenceSession, boundary: InferenceSession):
        self._tokenizer = tokenizer
        self._encoder = encoder
        self._boundary = boundary
        unk_id = tokenizer.token_to_id("[UNK]")
        if unk_id is None:
            raise ValueError("GLiNER tokenizer has no [UNK] token")
        self._unknown = [unk_id]
        schema_ids = [tokenizer.encode(word, add_special_tokens=False).ids for word in _SCHEMA]
        for marker_index in (1, _QUERY_SLOT, len(_SCHEMA) - 1):
            marker_id = tokenizer.token_to_id(_SCHEMA[marker_index])
            if marker_id is None or schema_ids[marker_index] != [marker_id]:
                raise ValueError(f"Invalid GLiNER schema marker at position {marker_index}")
        self._query_position = sum(len(ids) for ids in schema_ids[:_QUERY_SLOT])
        self._prefix_ids = [token_id for piece in schema_ids for token_id in piece]

    def predict(self, text: str) -> list[tuple[int, int]]:
        if not text.strip():
            return []
        words = _split_words(text)
        input_ids = self._prefix_ids.copy()
        first_subwords = []
        for word, _, _ in words:
            token = self._tokenizer.encode(word, add_special_tokens=False)
            first_subwords.append(len(input_ids))
            input_ids.extend(token.ids or self._unknown)
            if len(input_ids) > _MAX_INPUT_TOKENS:
                raise ValueError(f"GLiNER input exceeds {_MAX_INPUT_TOKENS} encoder tokens")

        ids = np.asarray([input_ids], dtype=np.int64)
        (hidden,) = self._encoder.run(
            ["hidden_states"], {"input_ids": ids, "attention_mask": np.ones_like(ids)}
        )
        logits, indices, valid = self._boundary.run(
            _BOUNDARY_OUTPUTS,
            {
                "token_states": hidden[:, first_subwords, :],
                "text_mask": np.ones((1, len(words)), dtype=np.bool_),
                "query_states": hidden[:, [self._query_position], :],
                "query_mask": np.ones((1, 1), dtype=np.bool_),
            },
        )
        return _decode_spans(words, logits, indices, valid)


def load(folder: Path, *, threads: int) -> GlinerSymptoms:
    import onnxruntime as ort

    if threads < 1:
        raise ValueError("GLiNER requires at least one CPU thread")
    tokenizer_path = folder / "tokenizer.json"
    encoder_path = folder / "onnx" / "encoder_int4.onnx"
    boundary_path = folder / "onnx" / "boundary.onnx"
    classifier_path = folder / "onnx" / "classifier.onnx"
    for path in (tokenizer_path, encoder_path, boundary_path, classifier_path):
        if not path.is_file():
            raise FileNotFoundError(path)

    tokenizer = Tokenizer.from_file(str(tokenizer_path))
    tokenizer.no_truncation()
    tokenizer.no_padding()
    options = ort.SessionOptions()
    options.intra_op_num_threads = threads
    options.inter_op_num_threads = 1
    options.execution_mode = ort.ExecutionMode.ORT_SEQUENTIAL

    # The export routes entity spans through the boundary head. The classifier scores classification queries.
    encoder = ort.InferenceSession(str(encoder_path), options, providers=["CPUExecutionProvider"])
    boundary = ort.InferenceSession(str(boundary_path), options, providers=["CPUExecutionProvider"])
    return GlinerSymptoms(tokenizer, encoder, boundary)
