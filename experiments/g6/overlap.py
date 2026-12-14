"""Audit G6 user inputs against the local historical corpora."""

import hashlib
import json
import re
import subprocess
import sys
import unicodedata
from collections import Counter
from dataclasses import dataclass
from difflib import SequenceMatcher
from itertools import combinations, product
from pathlib import Path

from experiments.g6.bank import SETS, SIZES, read_lines

ROOT = Path(__file__).resolve().parents[2]
INPUTS = "experiments/g6/bank/inputs"
PILOT = "experiments/asistente-piloto"
TRAINING = "experiments/entrenamiento"
V2_RECIPE = f"{TRAINING}/v2/familias.py"
V2_ROWS = {"train": 844, "val": 182}
CASE_COUNTS = {"N": 18, "S": 18, "I": 18, "A": 22, "C": 12, "E": 16, "V": 32}
V2_READER = """
import json
import sys

sys.path.insert(0, sys.argv[1])
from familias import historias

print(json.dumps([(case.id, [turn.texto for turn in case.turnos]) for case in historias(sys.argv[2])]))
"""
CORE_TESTS = "crates/core/src/interpret/tests.rs"
GRANITE_FIXTURE = "crates/slm/examples/data/granite_eval.jsonl"
BANKS = (
    f"{PILOT}/casos.json",
    f"{PILOT}/bancos/pre-ensayo-05/casos.json",
    f"{TRAINING}/v1/banco/casos.json",
    f"{TRAINING}/v2/banco/casos.json",
)
PILOT_COPIES = {
    **{f"{PILOT}/resultados/ensayo-0{n}/entradas/casos.json": BANKS[1] for n in (2, 3, 4)},
    f"{PILOT}/resultados/ensayo-05/entradas/casos.json": BANKS[0],
    **{
        f"{TRAINING}/v0/resultados/{run}/entradas/casos.json": BANKS[1]
        for run in ("q4-base", "lora-v0")
    },
}
MIN_SIMILARITY = 0.90
MIN_NEAR_CHARS = 15
MIN_NEAR_WORDS = 3
RUST_LITERAL = r'"(?:[^"\\\n]|\\.)*"'
RUST_DIRECT = re.compile(rf"(?m)^\s*let [^=\n]+?=\s*assert_valid\(\s*({RUST_LITERAL})\s*\)")
RUST_FLAT_LIST = re.compile(
    rf"(?:for (?:txt|text) in|let sweep =) \[((?:\s*{RUST_LITERAL}\s*,?)+\s*)\]"
)
RUST_TUPLE_LIST = re.compile(r"(?ms)^    for \(text, indicator, expected\) in \[(.*?)^    \] \{")
RUST_TUPLE_FIRST = re.compile(rf"\(\s*({RUST_LITERAL}),\s*Indicator::")
RUST_LIST_MARKERS = re.compile(r"(?m)^    (?:for (?:txt|text) in|let sweep =) \[")
RUST_BORROWED_INPUT = re.compile(r"(?m)^    let \w+ = assert_valid\(&\w+\);")


@dataclass(frozen=True)
class Document:
    source: str
    id: str
    turns: tuple[str, ...]
    group: str | None = None


@dataclass(frozen=True)
class Unit:
    document: Document
    turn: int | None
    normal: tuple[str, ...]
    plain: tuple[str, ...]

    def reference(self) -> dict[str, str | int]:
        ref: dict[str, str | int] = {"source": self.document.source, "id": self.document.id}
        if self.document.group is not None:
            ref["group"] = self.document.group
        if self.turn is not None:
            ref["turn"] = self.turn
        return ref


def normalize(text: str) -> str:
    return " ".join(unicodedata.normalize("NFC", text.casefold()).split())


def without_marks(text: str) -> str:
    return unicodedata.normalize(
        "NFC",
        "".join(
            char for char in unicodedata.normalize("NFD", text) if not unicodedata.combining(char)
        ),
    )


def fingerprint(values) -> str:
    payload = json.dumps(values, ensure_ascii=True, separators=(",", ":")).encode("ascii")
    return hashlib.sha256(payload).hexdigest()


def json_lines(path: Path):
    with path.open(encoding="utf-8") as stream:
        for line_number, line in enumerate(stream, 1):
            if line.strip():
                yield line_number, json.loads(line)


def read_new(root: Path) -> list[Document]:
    present = {path.stem for path in (root / INPUTS).glob("*.jsonl")}
    required = set(SETS)
    if present != required:
        raise ValueError(
            f"G6 batches differ: missing={sorted(required - present)}, extra={sorted(present - required)}"
        )
    docs = []
    for batch in sorted(SETS):
        source = f"{INPUTS}/{batch}.jsonl"
        rows = read_lines(root / source)
        expected_ids = [f"{batch}{number:02}" for number in range(1, CASE_COUNTS[batch] + 1)]
        if [row["id"] for row in rows] != expected_ids:
            raise ValueError(f"Unaligned G6 episode IDs in {source}")
        if sum(len(row["turns"]) for row in rows) != SIZES[batch]:
            raise ValueError(f"Expected {SIZES[batch]} G6 turns in {source}")
        docs.extend(
            Document(source, row["id"], tuple(turn["text"] for turn in row["turns"]), row["group"])
            for row in rows
        )
    for document in docs:
        if not document.turns or any(not normalize(text) for text in document.turns):
            raise ValueError(f"Empty G6 input in {document.source} ({document.id})")
    return docs


def read_bank(root: Path, source: str) -> list[Document]:
    rows = json.loads((root / source).read_text(encoding="utf-8"))
    return [
        Document(
            source,
            row["id"],
            tuple(turn["texto"] for turn in (*row.get("prefijo", ()), *row["turnos"])),
        )
        for row in rows
    ]


def user_literal(row: dict, prefix: str, location: str) -> str:
    prompt_line = row["entrada"].partition("\n")[0]
    if not prompt_line.startswith(prefix):
        raise ValueError(f"Unexpected user literal prefix in {location}")
    text = json.loads(prompt_line.removeprefix(prefix))
    if not isinstance(text, str):
        raise ValueError(f"Unexpected user literal type in {location}")
    return text


def read_training(root: Path, source: str) -> tuple[list[Document], Counter]:
    selected = []
    excluded = Counter()
    for line, row in json_lines(root / source):
        user_text = user_literal(row, "Mensaje del usuario: ", f"{source}:{line}")
        if not user_text.strip():
            excluded["empty_user_literal"] += 1
        else:
            selected.append(Document(source, f"line:{line}", (user_text,)))
    return selected, excluded


def legacy_v2_originals(root: Path, split: str) -> dict[str, list[str]]:
    directory = (root / V2_RECIPE).resolve().parent
    # The legacy recipe imports sibling modules by short names.
    payload = subprocess.check_output(
        [sys.executable, "-I", "-B", "-S", "-c", V2_READER, str(directory), split]
    )
    rows = json.loads(payload)
    index = dict(rows)
    if len(index) != len(rows):
        raise ValueError(f"Repeated v2 original episode ID in {split}")
    return index


def is_v2_clip(original: str, literal: str) -> bool:
    copied = len(literal) - 1
    if not 0 < copied < len(original):
        return False
    tail_chars = copied // 3
    tail = original[-tail_chars:] if tail_chars else ""
    return literal == f"{original[: copied - tail_chars]}…{tail}"


def read_v2_training(
    root: Path, source: str, originals: dict[str, list[str]]
) -> tuple[list[Document], dict[str, int]]:
    selected = []
    resolved = set()
    truncated = 0
    for line, row in json_lines(root / source):
        location = f"{source}:{line}"
        case, turn = row.get("caso"), row.get("turno")
        episode = originals.get(case, [])
        if type(turn) is not int or not 1 <= turn <= len(episode):
            raise ValueError(f"No v2 original for {location}")
        if (case, turn) in resolved:
            raise ValueError(f"Repeated v2 original reference in {location}")
        original = episode[turn - 1]
        literal = user_literal(row, "Usuario: ", location)
        if not original.strip() or (literal != original and not is_v2_clip(original, literal)):
            raise ValueError(f"V2 user literal differs from its original in {location}")
        truncated += literal != original
        selected.append(Document(source, f"line:{line} ({case}/T{turn})", (original,)))
        resolved.add((case, turn))
    return selected, {
        "resolved_originals": len(selected),
        "exact_prompt_literals": len(selected) - truncated,
        "verified_truncated_prompt_literals": truncated,
        "orphan_rows": 0,
        "unexpected_prompt_drift": 0,
    }


def rust_inputs(content: str) -> list[tuple[int, str]]:
    flat_lists = list(RUST_FLAT_LIST.finditer(content))
    if len(flat_lists) != len(RUST_LIST_MARKERS.findall(content)):
        raise ValueError("Unrecognized static input list in the core tests")
    positioned = [(match.start(1), match[1]) for match in RUST_DIRECT.finditer(content)]
    for block in flat_lists:
        positioned.extend(
            (block.start(1) + match.start(), match[0])
            for match in re.finditer(RUST_LITERAL, block[1])
        )
    for block in RUST_TUPLE_LIST.finditer(content):
        positioned.extend(
            (block.start(1) + match.start(1), match[1])
            for match in RUST_TUPLE_FIRST.finditer(block[1])
        )
    return [
        (content.count("\n", 0, offset) + 1, json.loads(text))
        for offset, text in sorted(positioned)
    ]


def source_counts(documents: list[Document], excluded: Counter) -> dict:
    nonempty = [
        normalize(text) for document in documents for text in document.turns if text.strip()
    ]
    return {
        "documents": len(documents),
        "complete_multi_turn_dialogues": sum(len(document.turns) > 1 for document in documents),
        "turns": len(nonempty),
        "unique_turns_accent_sensitive": len(set(nonempty)),
        "unique_turns_accent_insensitive": len({without_marks(text) for text in nonempty}),
        "excluded": dict(excluded),
        "selected_sha256": fingerprint(
            [(document.id, document.group, document.turns) for document in documents]
        ),
    }


def read_historical(root: Path) -> tuple[list[Document], dict, dict]:
    documents = []
    inventory = {}
    v2_validation = {}

    def include(source: str, selected: list[Document], excluded: Counter | None = None):
        documents.extend(selected)
        inventory[source] = source_counts(selected, excluded or Counter())

    for source in BANKS:
        include(source, read_bank(root, source))
    for version, split in product(range(2), V2_ROWS):
        source = f"{TRAINING}/v{version}/{split}.jsonl"
        include(source, *read_training(root, source))
    for split, expected in V2_ROWS.items():
        source = f"{TRAINING}/v2/{split}.jsonl"
        selected, validation = read_v2_training(root, source, legacy_v2_originals(root, split))
        if len(selected) != expected:
            raise ValueError(f"Expected {expected} historical v2 rows in {source}")
        include(source, selected)
        v2_validation[source] = validation
    include(
        GRANITE_FIXTURE,
        [
            Document(GRANITE_FIXTURE, f"line:{line}", (row["text"],))
            for line, row in json_lines(root / GRANITE_FIXTURE)
        ],
    )
    core_text = (root / CORE_TESTS).read_text(encoding="utf-8")
    literals = rust_inputs(core_text)
    seen = Counter[int]()
    excluded = Counter(
        blank_input_literal=sum(not value.strip() for _, value in literals),
        nonliteral_borrowed_input=len(RUST_BORROWED_INPUT.findall(core_text)),
    )
    static = []
    for line, value in literals:
        if value.strip():
            seen[line] += 1
            static.append(Document(CORE_TESTS, f"line:{line}:{seen[line]}", (value,)))
    include(CORE_TESTS, static, excluded)
    return documents, inventory, v2_validation


def make_units(documents: list[Document]) -> dict[str, list[Unit]]:
    result = {"turn": [], "dialogue": []}
    for document in documents:
        normal = tuple(normalize(text) for text in document.turns)
        plain = tuple(without_marks(text) for text in normal)
        for turn, (value, plain_value) in enumerate(zip(normal, plain, strict=True), 1):
            if value:
                result["turn"].append(Unit(document, turn, (value,), (plain_value,)))
        if len(normal) > 1 and all(normal):
            result["dialogue"].append(Unit(document, None, normal, plain))
    return result


def close_ratio(left: str, right: str) -> float:
    if left == right:
        return 1.0
    short_length, long_length = sorted((len(left), len(right)))
    if (
        short_length < MIN_NEAR_CHARS
        or 2 * short_length / (short_length + long_length) < MIN_SIMILARITY
    ):
        return 0.0
    if min(len(left.split()), len(right.split())) < MIN_NEAR_WORDS:
        return 0.0
    comparison = SequenceMatcher(None, left, right, autojunk=False)
    if comparison.quick_ratio() < MIN_SIMILARITY:
        return 0.0
    return min(comparison.ratio(), SequenceMatcher(None, right, left, autojunk=False).ratio())


def classify(left: Unit, right: Unit) -> tuple[str, float] | None:
    if len(left.normal) != len(right.normal):
        return None
    if left.normal == right.normal:
        return "exact", 1.0
    if left.plain == right.plain:
        return "exact_without_accents", 1.0
    similarity = min(close_ratio(a, b) for a, b in zip(left.plain, right.plain, strict=True))
    return ("near", similarity) if similarity >= MIN_SIMILARITY else None


def confirmed_c_group(left: Unit, right: Unit) -> bool:
    c_source = f"{INPUTS}/C.jsonl"
    return (
        left.document.source == right.document.source == c_source
        and left.document.group == right.document.group
        and left.document.id != right.document.id
    )


def matches(left_units: list[Unit], right_units: list[Unit] | None = None) -> dict:
    internal = right_units is None
    pairs = combinations(left_units, 2) if internal else product(left_units, right_units)
    records = []
    counts = Counter[str]()
    affected = set()
    for left, right in pairs:
        match = classify(left, right)
        if match is None:
            continue
        kind, ratio = match
        counts[kind] += 1
        affected.add((left.document.source, left.document.id, left.turn))
        if internal:
            affected.add((right.document.source, right.document.id, right.turn))
        record = {
            "left": left.reference(),
            "right": right.reference(),
            "kind": kind,
            "ratio": round(ratio, 6),
            "left_sha256": fingerprint(left.normal),
            "right_sha256": fingerprint(right.normal),
        }
        if internal and kind != "near":
            record["repetition_in_same_c_group"] = confirmed_c_group(left, right)
        records.append(record)
    return {
        "counts_by_pair": {
            kind: counts[kind] for kind in ("exact", "exact_without_accents", "near")
        },
        "matched_g6_units": len(affected),
        "matches": records,
    }


def verify_duplicate_files(root: Path) -> list[dict]:
    excluded = []
    for copy, original in PILOT_COPIES.items():
        path = root / copy
        if not path.is_file():
            continue
        content = path.read_bytes()
        if content != (root / original).read_bytes():
            raise ValueError(f"Historical input copy diverges from its bank: {copy}")
        excluded.append(
            {
                "source": copy,
                "duplicates": original,
                "sha256": hashlib.sha256(content).hexdigest(),
            }
        )
    return excluded


def audit(root: Path = ROOT) -> dict:
    current = read_new(root)
    historical, historical_inventory, v2_validation = read_historical(root)
    new_units = make_units(current)
    old_units = make_units(historical)
    v2_totals = Counter()
    for counts in v2_validation.values():
        v2_totals.update(counts)
    return {
        "schema_version": 2,
        "method": {
            "exact": "Unicode NFC, casefold and whitespace collapse. Punctuation is retained.",
            "exact_without_accents": "Same comparison after dropping Unicode combining marks.",
            "near": "Candidate wording overlap, using the lower SequenceMatcher ratio of both directions.",
            "near_min_ratio": MIN_SIMILARITY,
            "near_min_characters_each_changed_turn": MIN_NEAR_CHARS,
            "near_min_words_each_changed_turn": MIN_NEAR_WORDS,
            "dialogue": "Complete dialogues with at least two turns compared in order, with equal turn counts.",
            "dialogue_ratio": "Minimum of the corresponding turn ratios.",
            "fingerprint": "SHA-256 of compact JSON escaped as ASCII. Match hashes use accent-sensitive units.",
            "g6_inputs": "Require frozen batches, ordered episode IDs and registered turn counts per batch.",
            "historical_training": "Current user literal only in v0/v1. For v2, full original recovered by case and turn.",
            "v2_prompt_validation": "Each user literal must equal the original or match the legacy head/ellipsis/tail rule.",
            "core": "Direct assert_valid literals, flat input arrays and first fields of test tuples.",
            "numeric_scope": "Core literals and Granite fixture, in addition to historical pilot/bank/training.",
        },
        "input_sources": {
            source: source_counts(
                [document for document in current if document.source == source], Counter()
            )
            for source in sorted({document.source for document in current})
        },
        "historical_sources": historical_inventory,
        "v2_prompt_validation": {
            "original_recipe": V2_RECIPE,
            "total": dict(v2_totals),
            "sources": v2_validation,
        },
        "excluded_duplicate_sources": verify_duplicate_files(root),
        "excluded_scopes": [
            "System prompts, labels, state and memory sections, annotations, tool readings and model outputs.",
            "Earlier v2 reviewer variants referenced outside the local versioned corpora.",
            "Generated core boundary and property cases, proposal-only fixtures and lexicon helper probes.",
            "Text embedded in weights.",
            "Training and validation dialogues, and v2 recipe turns absent from those rows.",
            "Non-matching paraphrases, translations, and short nonidentical turns below the near limits.",
        ],
        "comparison_units": {
            level: {"g6": len(current_level), "historical": len(old_units[level])}
            for level, current_level in new_units.items()
        },
        "historical_overlap": {
            level: matches(current_level, old_units[level])
            for level, current_level in new_units.items()
        },
        "internal_overlap": {level: matches(units) for level, units in new_units.items()},
    }


def main() -> None:
    sys.stdout.buffer.write(
        (json.dumps(audit(), indent=2, ensure_ascii=True) + "\n").encode("ascii")
    )


if __name__ == "__main__":
    main()
