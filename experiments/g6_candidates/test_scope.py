import sys
from contextlib import nullcontext
from pathlib import Path
from types import SimpleNamespace

import numpy as np
import pytest

from experiments.g6_candidates import scope


class FakeBatch(dict):
    def to(self, device: str):
        assert device == "cpu"
        return self


class FakeLogits:
    def __init__(self, rows: list[list[float]]) -> None:
        self._scores = np.asarray(rows)
        self.shape = self._scores.shape

    def isfinite(self) -> np.ndarray:
        return np.isfinite(self._scores)

    def argmax(self, *, dim: int) -> np.ndarray:
        return self._scores.argmax(axis=dim)


class FakeTokenizer:
    model_max_length = 14

    def __init__(self, *, tokens: int = 12) -> None:
        self.sentences: list[str] = []
        self._tokens = tokens

    def __call__(
        self, sentences: list[str], *, padding: bool, truncation: bool, return_tensors: str
    ) -> FakeBatch:
        assert padding and not truncation and return_tensors == "pt"
        self.sentences.extend(sentences)
        return FakeBatch(input_ids=SimpleNamespace(shape=(len(sentences), self._tokens)))


class FakeModel:
    def __init__(self, rows: list[list[float]], *, labels: tuple[str, ...] = scope.LABELS) -> None:
        self.config = SimpleNamespace(max_position_embeddings=16, id2label=dict(enumerate(labels)))
        self._logits = FakeLogits(rows)
        self.calls = 0
        self.device: str | None = None
        self.evaluating = False

    def __call__(self, **inputs) -> SimpleNamespace:
        assert "input_ids" in inputs
        self.calls += 1
        return SimpleNamespace(logits=self._logits)

    def to(self, device: str):
        self.device = device
        return self

    def eval(self):
        self.evaluating = True
        return self


def test_marks_full_words_with_python_offsets_and_preserves_order() -> None:
    text = "🟣 No veo manchas aquí; quizá manchas después."
    first = text.index("manchas")
    second = text.rindex("manchas")
    other = text.index("aquí")
    tokenizer = FakeTokenizer()
    model = FakeModel([[-4, -3, -5], [4, 4, 1], [0, 0, 1]])
    classifier = scope.ScopeClassifier(tokenizer=tokenizer, model=model, inference_mode=nullcontext)

    assert classifier.predict(
        text, [(second, second + 7), (first, first + 7), (other, other + 4)]
    ) == [
        "uncertainty_scope",
        "negation_scope",
        "outside_scope",
    ]
    assert tokenizer.sentences == [
        "Texto: 🟣 No veo manchas aquí; quizá ⟦manchas⟧ después.",
        "Texto: 🟣 No veo ⟦manchas⟧ aquí; quizá manchas después.",
        "Texto: 🟣 No veo manchas ⟦aquí⟧; quizá manchas después.",
    ]
    assert model.calls == 1


@pytest.mark.parametrize(
    ("word", "word_end", "next_start"),
    [("náusea", 15, 25), ("na\u0301usea", 16, 26)],
    ids=["NFC", "NFD"],
)
def test_preserves_accent_encoding_and_later_offsets(
    word: str, word_end: int, next_start: int
) -> None:
    text = f"No tengo {word}; hoy veo manchas."
    tokenizer = FakeTokenizer()
    model = FakeModel([[3, 2, 1], [1, 2, 3]])
    classifier = scope.ScopeClassifier(tokenizer=tokenizer, model=model, inference_mode=nullcontext)

    assert classifier.predict(text, [(9, word_end), (next_start, next_start + 7)]) == [
        "negation_scope",
        "outside_scope",
    ]
    assert tokenizer.sentences == [
        f"Texto: No tengo ⟦{word}⟧; hoy veo manchas.",
        f"Texto: No tengo {word}; hoy veo ⟦manchas⟧.",
    ]


@pytest.mark.parametrize("invalid", [(-1, 4), (0, 0), (0, 3), (0, 8), (0, 9)])
def test_rejects_spans_without_one_whole_word(invalid: tuple[int, int]) -> None:
    tokenizer = FakeTokenizer()
    classifier = scope.ScopeClassifier(
        tokenizer=tokenizer, model=FakeModel([]), inference_mode=nullcontext
    )

    with pytest.raises(ValueError, match="one full word"):
        classifier.predict("hola soy", [invalid])
    assert tokenizer.sentences == []


@pytest.mark.parametrize(
    ("text", "invalid"),
    [("na\u0301usea", (0, 2)), ("na\u0301usea", (3, 7)), ("\u0301a", (0, 1))],
)
def test_combining_marks_cannot_split_or_start_a_word(text: str, invalid: tuple[int, int]) -> None:
    classifier = scope.ScopeClassifier(
        tokenizer=FakeTokenizer(), model=FakeModel([]), inference_mode=nullcontext
    )

    with pytest.raises(ValueError, match="one full word"):
        classifier.predict(text, [invalid])


def test_rejects_existing_marker_and_skips_empty_batches() -> None:
    tokenizer = FakeTokenizer()
    model = FakeModel([])
    classifier = scope.ScopeClassifier(tokenizer=tokenizer, model=model, inference_mode=nullcontext)

    with pytest.raises(ValueError, match="already contains a word marker"):
        classifier.predict("⟦hola⟧", [(1, 5)])
    assert classifier.predict("", []) == []
    assert tokenizer.sentences == []
    assert model.calls == 0


def test_rejects_oversize_sequence_before_forward() -> None:
    model = FakeModel([])
    classifier = scope.ScopeClassifier(
        tokenizer=FakeTokenizer(tokens=15), model=model, inference_mode=nullcontext
    )

    with pytest.raises(ValueError, match="exceeds 14 tokens"):
        classifier.predict("hola", [(0, 4)])
    assert model.calls == 0


@pytest.mark.parametrize("rows", [[[1, 2]], [[1, 2, 3], [4, 5, 6]], [[1, float("nan"), 3]]])
def test_rejects_malformed_logits(rows: list[list[float]]) -> None:
    classifier = scope.ScopeClassifier(
        tokenizer=FakeTokenizer(), model=FakeModel(rows), inference_mode=nullcontext
    )

    with pytest.raises(ValueError, match="three finite logits per marked word"):
        classifier.predict("hola", [(0, 4)])


def _mock_runtime(
    monkeypatch: pytest.MonkeyPatch,
    folder: Path,
    model: FakeModel,
    *,
    loading_info: dict,
    threads_set: list[int],
) -> None:
    def load_tokenizer(path: Path, **kwargs) -> FakeTokenizer:
        assert path == folder.resolve(strict=True)
        assert kwargs == {"local_files_only": True, "trust_remote_code": False}
        return FakeTokenizer()

    def load_model(path: Path, **kwargs) -> tuple[FakeModel, dict]:
        assert path == folder.resolve(strict=True)
        assert kwargs == {
            "local_files_only": True,
            "trust_remote_code": False,
            "use_safetensors": True,
            "use_kernels": False,
            "dtype": "float32",
            "output_loading_info": True,
        }
        return model, loading_info

    monkeypatch.setitem(
        sys.modules,
        "torch",
        SimpleNamespace(
            set_num_threads=threads_set.append, float32="float32", inference_mode=nullcontext
        ),
    )
    monkeypatch.setitem(
        sys.modules,
        "transformers",
        SimpleNamespace(
            AutoTokenizer=SimpleNamespace(from_pretrained=load_tokenizer),
            AutoModelForSequenceClassification=SimpleNamespace(from_pretrained=load_model),
        ),
    )


def test_load_is_local_safetensors_only_and_evaluates_on_cpu(tmp_path, monkeypatch) -> None:
    threads_set = []
    model = FakeModel([[4, 3, 2]])
    _mock_runtime(monkeypatch, tmp_path, model, loading_info={}, threads_set=threads_set)

    classifier = scope.load(tmp_path, threads=2)

    assert threads_set == [2]
    assert model.device == "cpu"
    assert model.evaluating
    assert classifier.predict("hola", [(0, 4)]) == ["negation_scope"]


def test_load_rejects_partial_weights(tmp_path, monkeypatch) -> None:
    _mock_runtime(
        monkeypatch,
        tmp_path,
        FakeModel([]),
        loading_info={"missing_keys": {"classifier.weight"}},
        threads_set=[],
    )

    with pytest.raises(ValueError, match=r"checkpoint did not load cleanly.*classifier\.weight"):
        scope.load(tmp_path, threads=1)


def test_load_rejects_incompatible_indices(tmp_path, monkeypatch) -> None:
    model = FakeModel([], labels=tuple(reversed(scope.LABELS)))
    _mock_runtime(monkeypatch, tmp_path, model, loading_info={}, threads_set=[])

    with pytest.raises(ValueError, match="published index-to-label mapping"):
        scope.load(tmp_path, threads=1)
