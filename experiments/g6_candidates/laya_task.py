"""Evaluate Laya S256 Boolean conditions with the local LiteRT CPU runtime."""

from __future__ import annotations

import json
import math
import mmap
import shutil
import struct
from contextlib import ExitStack
from pathlib import Path
from tempfile import TemporaryDirectory
from typing import TYPE_CHECKING, BinaryIO
from zipfile import ZIP_STORED, ZipFile, ZipInfo

import numpy as np

if TYPE_CHECKING:
    from ai_edge_litert.compiled_model import CompiledModel, TensorBuffer
    from tokenizers import Tokenizer


_WINDOW = 256
_EMBEDDING_SHAPE = (256_000, 768)
_PADDING, _SEPARATOR, _START, _MARKER = 0, 1, 2, 4
_SIGNATURE = "serving_default"
_INPUTS = ("inputs_embeds", "attention_mask", "qtype_onehot")
_OUTPUTS = ("token_logits", "pooled_cls")
_BOOLEAN_OPTIONS = (
    " false: no, the statement does not hold",
    " true: yes, the statement holds",
)


def _encode(tokenizer: Tokenizer, text: str) -> list[int]:
    return tokenizer.encode(text.replace("<mask>", " "), add_special_tokens=False).ids


def _pack(
    tokenizer: Tokenizer,
    context_ids: list[int],
    condition: str,
    options: tuple[list[int], list[int]],
) -> tuple[list[int], tuple[int, int]]:
    # The converter's HOST_CONTRACT.md specifies S256 packing and false-first NOUL.
    false_ids, true_ids = options
    instruction_ids = _encode(tokenizer, f"noul question: {condition}")
    instruction_budget = _WINDOW - len(false_ids) - len(true_ids) - 2
    ids = [_START, *instruction_ids[:instruction_budget], _SEPARATOR]
    false_marker = len(ids)
    ids.extend((_MARKER, *false_ids))
    true_marker = len(ids)
    ids.extend((_MARKER, *true_ids, _SEPARATOR))
    if true_marker >= _WINDOW:
        raise ValueError("Laya condition exceeds the S256 option-marker budget")

    context_budget = max(0, _WINDOW - len(ids) - 1)
    ids.extend((*context_ids[:context_budget], _SEPARATOR))
    return ids[:_WINDOW], (false_marker, true_marker)


def _stored_member_offset(stream: BinaryIO, member: ZipInfo, *, expected_bytes: int) -> int:
    if member.compress_type != ZIP_STORED or member.flag_bits & 1:
        raise ValueError("Laya embedding table must be stored in the clear")
    if member.file_size != expected_bytes or member.compress_size != expected_bytes:
        raise ValueError("Laya embedding table has the wrong size")

    stream.seek(member.header_offset)
    header = stream.read(30)
    if len(header) != 30 or header[:4] != b"PK\x03\x04":
        raise ValueError("Laya embedding table has an invalid ZIP local header")
    filename_bytes, extra_bytes = struct.unpack_from("<HH", header, 26)
    return member.header_offset + len(header) + filename_bytes + extra_bytes


class LayaTask:
    def __init__(
        self,
        *,
        tokenizer: Tokenizer,
        model: CompiledModel,
        inputs: dict[str, TensorBuffer],
        outputs: dict[str, TensorBuffer],
        embeddings: np.ndarray,
        option_ids: tuple[list[int], list[int]],
        resources: ExitStack,
    ) -> None:
        self._tokenizer = tokenizer
        self._model = model
        self._inputs = inputs
        self._outputs = outputs
        self._embeddings: np.ndarray | None = embeddings
        self._options = option_ids
        self._resources = resources

    def predict(self, text: str, questions: tuple[str, ...]) -> list[bool | None]:
        embeddings = self._embeddings
        if embeddings is None:
            raise RuntimeError("Laya task is closed")
        if not questions:
            return []
        if any(not condition.strip() for condition in questions):
            raise ValueError("Laya conditions must be nonblank")

        context_ids = _encode(self._tokenizer, text)
        decisions: list[bool | None] = []
        for condition in questions:
            ids, markers = _pack(self._tokenizer, context_ids, condition, self._options)
            token_ids = np.full((1, _WINDOW), _PADDING, dtype=np.int32)
            token_ids[0, : len(ids)] = ids
            mask = np.zeros((1, _WINDOW), dtype=np.float32)
            mask[0, : len(ids)] = 1.0

            self._inputs["inputs_embeds"].write(embeddings[token_ids].astype(np.float32))
            self._inputs["attention_mask"].write(mask)
            self._model.run_by_name(_SIGNATURE, self._inputs, self._outputs)
            logits = self._outputs["token_logits"].read(_WINDOW, np.float32)
            false_score, true_score = logits[list(markers)]
            if not math.isfinite(false_score) or not math.isfinite(true_score):
                raise RuntimeError("LiteRT returned a non-finite Laya option score")
            # The positive temperature preserves logit order. Float32 softmax can round away the margin.
            decisions.append(bool(true_score > false_score))
        return decisions

    def close(self) -> None:
        self._embeddings = None
        self._resources.close()


def load(folder: Path, *, threads: int) -> LayaTask:
    if type(threads) is not int or not 1 <= threads < 2**31:
        raise ValueError("Laya CPU threads must be a positive 32-bit integer")
    bundle_path = folder / "laya_s256.task"
    if not bundle_path.is_file():
        raise FileNotFoundError(f"Missing Laya S256 TASK bundle: {bundle_path}")

    from ai_edge_litert.compiled_model import (
        CompiledModel,
        CpuOptions,
        HardwareAccelerator,
        Options,
    )
    from tokenizers import Tokenizer

    with ExitStack() as resources:
        scoped_dir = resources.enter_context(TemporaryDirectory(prefix="laya-", dir=folder))
        graph_path = Path(scoped_dir) / "model.tflite"
        stream = resources.enter_context(bundle_path.open("rb"))
        embedding_dtype = np.dtype("<f2")
        with ZipFile(stream) as bundle:
            tokenizer = Tokenizer.from_buffer(bundle.read("tokenizer.json"))
            calibration = json.loads(bundle.read("calibration.json"))
            temperature = float(calibration["temperature_by_options"]["noul:2"])
            if not math.isfinite(temperature) or temperature < 1e-3:
                raise ValueError("Laya NOUL calibration temperature is invalid")
            offset = _stored_member_offset(
                stream,
                bundle.getinfo("token_embeddings_fp16.bin"),
                expected_bytes=math.prod(_EMBEDDING_SHAPE) * embedding_dtype.itemsize,
            )
            with bundle.open("model.tflite") as graph, graph_path.open("xb") as target:
                shutil.copyfileobj(graph, target, length=1024 * 1024)

        mapped = resources.enter_context(mmap.mmap(stream.fileno(), 0, access=mmap.ACCESS_READ))
        options = Options(
            hardware_accelerators=HardwareAccelerator.CPU,
            cpu_options=CpuOptions(num_threads=threads),
        )
        model = resources.enter_context(CompiledModel.from_file(str(graph_path), options=options))
        inputs = {}
        for name in _INPUTS:
            inputs[name] = model.create_input_buffer_by_name(_SIGNATURE, name)
            resources.callback(inputs[name].destroy)
        outputs = {}
        for name in _OUTPUTS:
            outputs[name] = model.create_output_buffer_by_name(_SIGNATURE, name)
            resources.callback(outputs[name].destroy)

        inputs["qtype_onehot"].write(np.array([[0.0, 0.0, 1.0]], dtype=np.float32))
        option_ids = (
            _encode(tokenizer, _BOOLEAN_OPTIONS[0])[:48],
            _encode(tokenizer, _BOOLEAN_OPTIONS[1])[:48],
        )
        embeddings = np.ndarray(
            _EMBEDDING_SHAPE, dtype=embedding_dtype, buffer=mapped, offset=offset
        )
        return LayaTask(
            tokenizer=tokenizer,
            model=model,
            inputs=inputs,
            outputs=outputs,
            embeddings=embeddings,
            option_ids=option_ids,
            resources=resources.pop_all(),
        )
