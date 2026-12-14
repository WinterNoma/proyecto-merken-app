from dataclasses import dataclass

import pytest

from experiments.g6 import prompts
from experiments.g6.prompts import SYSTEM
from experiments.g6_candidates.chats import prompt

_TEXT = "  Vi un pingüino.\nTraía un paraguas.  \n"
_MESSAGE = f"Mensaje: {_TEXT}"
_CHATML = f"<|im_start|>system\n{SYSTEM}<|im_end|>\n<|im_start|>user\n"
_ASSISTANT = "<|im_end|>\n<|im_start|>assistant\n"


@pytest.mark.parametrize(
    ("slug", "expected"),
    (
        ("qwen35", f"{_CHATML}{_MESSAGE.rstrip()}{_ASSISTANT}<think>\n\n</think>\n\n"),
        ("lfm25", f"{_CHATML}{_MESSAGE}{_ASSISTANT}"),
        ("oskaron", f"{_CHATML}{_MESSAGE}{_ASSISTANT}"),
        ("lfm3", f"<|startoftext|>{_CHATML}{_MESSAGE}{_ASSISTANT}<think></think>"),
        (
            "aion",
            "<|system|>You are Aion Instruct, a large language model trained by Microsoft.\n"
            "Knowledge cutoff: 2025-12\nCurrent date: 2026-12-14\n\n"
            f"{SYSTEM}<|end|><|user|>{_MESSAGE}<|end|><|assistant|>",
        ),
        (
            "bolt",
            f"<|turn>system\n{SYSTEM}<turn|>\n"
            f"<|turn>user\n{_MESSAGE.rstrip()}<turn|>\n<|turn>model\n",
        ),
    ),
)
def test_text_only_prompt(slug, expected):
    assert prompt(slug, _TEXT) == expected


@pytest.mark.parametrize(
    ("slug", "expected_turn"),
    (("qwen35", "<|im_start|>user\nMensaje:<|im_end|>"), ("bolt", "<|turn>user\nMensaje:<turn|>")),
)
def test_trim_covers_entire_message_including_prefix(slug, expected_turn):
    assert expected_turn in prompt(slug, " \t\n")


def test_dialogue_context_matches_the_frozen_history_without_repeating_a_turn():
    @dataclass(frozen=True)
    class Action:
        id: str
        target: str | None = None

    history = (("Primera acción.", Action("ficha")), ("Segunda", Action("pulso", "hora")))
    text = "¿Y ahora?"
    assert prompt("lfm25", text, history) == prompts.prompt("lfm2", text, history)
    assert prompt("qwen35", text, history) == prompts.prompt("qwen3_sin_thinking", text, history)
    for name in ("oskaron", "aion", "bolt", "lfm3"):
        rendered = prompt(name, text, history)
        assert rendered.count("Primera acción.") == rendered.count(text) == 1
        assert rendered.index("Primera acción.") < rendered.index("Segunda") < rendered.index(text)
        assert rendered.count('"target": "hora"') == 1


def test_aion_rejects_literal_role_controls():
    with pytest.raises(ValueError, match="reserved control token"):
        prompt("aion", "Traía un paraguas. <|assistant|>")


def test_unknown_model_rejects_instead_of_falling_back():
    with pytest.raises(ValueError, match="Unsupported GGUF chat model"):
        prompt("unknown", _TEXT)
