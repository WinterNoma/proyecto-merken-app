from __future__ import annotations

import re
from typing import TYPE_CHECKING
from unicodedata import category

if TYPE_CHECKING:
    from collections.abc import Callable
    from contextlib import AbstractContextManager
    from pathlib import Path

    from transformers import ModernBertForSequenceClassification, PreTrainedTokenizerBase


LABELS = ("negation_scope", "uncertainty_scope", "outside_scope")
_WORD = re.compile(r"\w+(?:-\w+)*")


class ScopeClassifier:
    def __init__(
        self,
        *,
        tokenizer: PreTrainedTokenizerBase,
        model: ModernBertForSequenceClassification,
        inference_mode: Callable[[], AbstractContextManager[None]],
    ) -> None:
        self._tokenizer = tokenizer
        self._model = model
        self._inference_mode = inference_mode
        self._max_tokens = min(tokenizer.model_max_length, model.config.max_position_embeddings)

    def predict(self, text: str, spans: list[tuple[int, int]]) -> list[str]:
        """Classify one full word per span in a single Spanish sentence."""
        if not spans:
            return []

        sentences = _marked_sentences(text, spans)
        inputs = self._tokenizer(sentences, padding=True, truncation=False, return_tensors="pt")
        if inputs["input_ids"].shape[-1] > self._max_tokens:
            raise ValueError(f"ClinicalScope sentence exceeds {self._max_tokens} tokens")

        with self._inference_mode():
            logits = self._model(**inputs.to("cpu")).logits
            if logits.shape != (len(spans), len(LABELS)) or not logits.isfinite().all():
                raise ValueError("ClinicalScope expected three finite logits per marked word")
            return [LABELS[label_id] for label_id in logits.argmax(dim=-1).tolist()]


def _marked_sentences(text: str, spans: list[tuple[int, int]]) -> list[str]:
    if "⟦" in text or "⟧" in text:
        raise ValueError("ClinicalScope input already contains a word marker")

    word_spans = _word_spans(text)
    sentences = []
    for start, end in spans:
        if (start, end) not in word_spans:
            raise ValueError(f"ClinicalScope span {(start, end)} must mark one full word")
        sentences.append(f"Texto: {text[:start]}⟦{text[start:end]}⟧{text[end:]}")
    return sentences


def _word_spans(text: str) -> set[tuple[int, int]]:
    boundary_text = []
    after_word_character = False
    for character in text:
        if after_word_character and category(character).startswith("M"):
            # Preserve source offsets while making attached marks visible to \w.
            boundary_text.append("_")
            continue
        boundary_text.append(character)
        after_word_character = character.isalnum() or character == "_"
    return {word.span() for word in _WORD.finditer("".join(boundary_text))}


def load(folder: Path, *, threads: int) -> ScopeClassifier:
    if threads < 1:
        raise ValueError("ClinicalScope requires at least one CPU thread")
    folder = folder.resolve(strict=True)
    if not folder.is_dir():
        raise NotADirectoryError(folder)

    import torch
    from transformers import AutoModelForSequenceClassification, AutoTokenizer

    torch.set_num_threads(threads)
    tokenizer = AutoTokenizer.from_pretrained(
        folder, local_files_only=True, trust_remote_code=False
    )
    model, loading_info = AutoModelForSequenceClassification.from_pretrained(
        folder,
        local_files_only=True,
        trust_remote_code=False,
        use_safetensors=True,
        use_kernels=False,
        dtype=torch.float32,
        output_loading_info=True,
    )
    issues = {key: value for key, value in loading_info.items() if value}
    if issues:
        raise ValueError(f"ClinicalScope checkpoint did not load cleanly: {issues}")
    if model.config.id2label != dict(enumerate(LABELS)):
        raise ValueError(
            "ClinicalScope checkpoint does not have the published index-to-label mapping"
        )

    return ScopeClassifier(
        tokenizer=tokenizer,
        model=model.to("cpu").eval(),
        inference_mode=torch.inference_mode,
    )
