"""Render text-only messages for the supplementary GGUF runs."""

import json
from dataclasses import asdict
from typing import TYPE_CHECKING

from experiments.g6 import prompts

if TYPE_CHECKING:
    from experiments.g6.session import Transcript

_AION_CONTROL_TOKENS = (
    "<|system|>",
    "<|user|>",
    "<|assistant|>",
    "<|end|>",
    "<|endofprompt|>",
    "<|tool|>",
    "<|/tool|>",
    "<|tool_call|>",
    "<|/tool_call|>",
    "<|tool_response|>",
)


def prompt(slug: str, text: str, history: "Transcript" = ()) -> str:
    message = f"Mensaje: {text}"
    if history:
        prior = [
            {
                "mensaje": line,
                "accion_previa": {k: v for k, v in asdict(action).items() if v is not None},
            }
            for line, action in history
        ]
        message = f"Historial: {json.dumps(prior, ensure_ascii=False)}\n{message}"
    match slug:
        case "qwen35":
            return prompts.wrap("qwen3_sin_thinking", prompts.SYSTEM, message.rstrip())
        case "lfm25" | "oskaron":
            return prompts.wrap("lfm2", prompts.SYSTEM, message)
        case "lfm3":
            # The LFM3 template emits BOS even though this GGUF disables automatic BOS.
            return f"<|startoftext|>{prompts.wrap('lfm2', prompts.SYSTEM, message)}<think></think>"
        case "aion":
            return _aion(message)
        case "bolt":
            return (
                f"<|turn>system\n{prompts.SYSTEM}<turn|>\n"
                f"<|turn>user\n{message.rstrip()}<turn|>\n"
                "<|turn>model\n"
            )
        case _:
            raise ValueError(f"Unsupported GGUF chat model {slug!r}")


def _aion(message: str) -> str:
    for token in _AION_CONTROL_TOKENS:
        if token in prompts.SYSTEM or token in message:
            raise ValueError(f"Aion message contains reserved control token {token!r}")
    return (
        "<|system|>You are Aion Instruct, a large language model trained by Microsoft.\n"
        "Knowledge cutoff: 2025-12\n"
        # Keep the template's date deterministic at the date of the G6 contrast set.
        "Current date: 2026-12-14\n\n"
        f"{prompts.SYSTEM}<|end|><|user|>{message}<|end|><|assistant|>"
    )
