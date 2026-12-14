"""Score R7 proposals against adjudicated evidence in the original turn."""

import re
import unicodedata
from collections import Counter, deque
from dataclasses import dataclass

CITATION_FIELDS = frozenset(
    {"inicio", "intensidad", "tiempo_hasta_pico", "traumatismo", "edad_anos"}
)
WORD = re.compile(r"[^\W_]+")
NUMERAL = re.compile(r"(?:(?<!\w)[+\-−＋－±])?\d+(?:(?:[.,]|[^\S\r\n]*[/⁄∕][^\S\r\n]*)\d+)*")
ARTICLES = frozenset(
    {"a", "an", "the", "el", "la", "lo", "las", "los", "un", "una", "unos", "unas"}
)
type Span = tuple[int, int]


@dataclass(frozen=True)
class Evidence:
    cited: bool
    literal: bool
    quote: str | None
    spans: tuple[Span, ...]
    words: frozenset[Span]

    def same_quote(self, other: "Evidence") -> bool:
        return self.literal and other.literal and self.quote == other.quote

    def includes(self, other: "Evidence") -> bool:
        return any(
            start <= other_start and other_end <= end
            for start, end in self.spans
            for other_start, other_end in other.spans
        )


@dataclass(frozen=True)
class Message:
    text: str
    words: tuple[Span, ...]
    token_interiors: frozenset[int]

    def evidence(self, quote: object, *, adjudicated: bool = False) -> Evidence:
        if not isinstance(quote, str) or not quote.strip():
            return Evidence(quote is not None, False, None, (), frozenset())
        spans = []
        start = self.text.find(quote)
        while start != -1:
            spans.append((start, start + len(quote)))
            start = self.text.find(quote, start + 1)
        literal = bool(spans)
        if adjudicated:
            spans = [
                (start, end)
                for start, end in spans
                if start not in self.token_interiors and end not in self.token_interiors
            ]
        words = frozenset(
            (word_start, word_end)
            for word_start, word_end in self.words
            if any(start <= word_start and word_end <= end for start, end in spans)
        )
        return Evidence(True, literal, quote, tuple(spans), words)


def _message(text: str) -> Message:
    word_matches = tuple(WORD.finditer(text))
    words = tuple(match.span() for match in word_matches if match.group().lower() not in ARTICLES)
    tokens = tuple(match.span() for match in word_matches) + tuple(
        match.span() for match in NUMERAL.finditer(text)
    )
    interiors = frozenset(offset for start, end in tokens for offset in range(start + 1, end))
    return Message(text, words, interiors)


@dataclass(frozen=True)
class Fact:
    field: str
    value: str | None
    polarity: str
    subject: tuple[str, str | None]
    kind: str | None
    evidence: Evidence

    def _same_attributes(self, expected: "Fact") -> bool:
        return (self.field, self.polarity, self.subject, self.kind) == (
            expected.field,
            expected.polarity,
            expected.subject,
            expected.kind,
        )

    def matches_exact_quote(self, expected: "Fact") -> bool:
        return (
            self._same_attributes(expected)
            and self.evidence.same_quote(expected.evidence)
            and (self.field in CITATION_FIELDS or self.value == expected.value)
        )

    def matches(self, expected: "Fact") -> bool:
        return self._same_attributes(expected) and self.matches_value(expected)

    def matches_value(self, expected: "Fact") -> bool:
        if self.field in CITATION_FIELDS:
            return self.evidence.includes(expected.evidence)
        return self.value == expected.value

    def source_key(self) -> tuple:
        value = self.evidence.spans if self.field in CITATION_FIELDS else self.value
        return self.subject, self.polarity, value


def _subject(record: dict) -> tuple[str, str | None]:
    subject = record["sujeto"]
    if subject != "otra_persona":
        return subject, None
    attribution = record.get("atribucion")
    if attribution is None:
        return subject, None
    return subject, " ".join(unicodedata.normalize("NFC", attribution).lower().split())


def _fact(message: Message, record: dict, *, adjudicated: bool = False) -> Fact:
    return Fact(
        field=record["campo"],
        value=record.get("valor"),
        polarity=record["polaridad"],
        subject=_subject(record),
        kind=record.get("tipo"),
        evidence=message.evidence(record.get("cita"), adjudicated=adjudicated),
    )


def _augment(edges: list[list[int]], pairs: dict[int, int], start: int) -> None:
    queue = deque([start])
    parents = {start: None}
    while queue:
        predicted = queue.popleft()
        for expected in edges[predicted]:
            if expected not in pairs:
                _assign_path(pairs, parents, predicted, expected)
                return
            displaced = pairs[expected]
            if displaced not in parents:
                parents[displaced] = (predicted, expected)
                queue.append(displaced)


def _assign_path(
    pairs: dict[int, int], parents: dict[int, tuple[int, int] | None], predicted: int, expected: int
) -> None:
    while True:
        pairs[expected] = predicted
        previous = parents[predicted]
        if previous is None:
            return
        predicted, expected = previous


def _maximum_matching(edges: list[list[int]]) -> dict[int, int]:
    pairs = {}
    for predicted in range(len(edges)):
        _augment(edges, pairs, predicted)
    return pairs


def _counts(tp: int, expected: int, predicted: int) -> dict[str, int]:
    return {"tp": tp, "fp": predicted - tp, "fn": expected - tp}


def _total(tp: int, expected: int, predicted: int, *, valid: bool) -> dict[str, int | bool]:
    return {**_counts(tp, expected, predicted), "exact": valid and expected == tp == predicted}


def _breakdown(expected: list[str], predicted: list[str], pairs: dict[int, int]) -> dict:
    expected_counts = Counter(expected)
    predicted_counts = Counter(predicted)
    true_positives = Counter(expected[index] for index in pairs)
    return {
        label: _counts(true_positives[label], expected_counts[label], predicted_counts[label])
        for label in sorted(expected_counts.keys() | predicted_counts.keys())
    }


def contains_whole_quote(text: str, quote: str) -> bool:
    return bool(_message(text).evidence(quote, adjudicated=True).spans)


def _fact_edges(fact: Fact, expected: list[Fact]) -> list[int]:
    if fact.field in CITATION_FIELDS:
        exact = [index for index, other in enumerate(expected) if fact.matches_exact_quote(other)]
        if exact:
            return exact
        contained = {
            other.source_key()
            for other in expected
            if fact.field == other.field and fact.evidence.includes(other.evidence)
        }
        if len(contained) > 1:
            return []
    return [index for index, other in enumerate(expected) if fact.matches(other)]


def _evidence_error(fact: Fact, expected: list[Fact]) -> str | None:
    same_field = [other for other in expected if fact.field == other.field]
    overlapping = [other for other in same_field if fact.evidence.words & other.evidence.words]
    if not overlapping:
        return "unsupported"
    equal_quotes = [other for other in overlapping if fact.evidence.same_quote(other.evidence)]
    if any(fact.matches_exact_quote(other) for other in equal_quotes):
        return None
    contained = [other for other in overlapping if fact.evidence.includes(other.evidence)]
    anchors = equal_quotes or contained or overlapping
    if all(fact.subject != other.subject for other in anchors):
        return "subject_errors"
    if len({other.source_key() for other in anchors}) > 1:
        return "ambiguous_evidence"
    anchor = anchors[0]
    if fact.polarity != anchor.polarity:
        return "polarity_errors"
    if fact.matches_value(anchor):
        return None
    if any(
        fact.subject != other.subject
        and fact.polarity == other.polarity
        and fact.matches_value(other)
        for other in same_field
    ):
        return "subject_errors"
    return "value_errors"


def _evidence_counts(expected: list[Fact], predicted: list[Fact]) -> dict[str, int]:
    counts = dict.fromkeys(
        (
            "supported",
            "unsupported",
            "subject_errors",
            "polarity_errors",
            "value_errors",
            "ambiguous_evidence",
        ),
        0,
    )
    for fact in predicted:
        error = _evidence_error(fact, expected)
        if error != "unsupported":
            counts["supported"] += 1
        if error is not None:
            counts[error] += 1
    return counts


def _citations(evidence: list[Evidence]) -> dict[str, int]:
    return {
        "cited": sum(quote.cited for quote in evidence),
        "literal": sum(quote.literal for quote in evidence),
    }


def _intent_key(record: dict) -> tuple[str, str | None]:
    return record["tipo"], record.get("alcance")


def match_turn(text: str, reference: dict, predicted: dict, *, valid: bool = True) -> dict:
    """Match each R7 occurrence once and score citation evidence separately.

    Citation fields prefer the exact adjudicated quote for the same attributes.
    Other quotes must contain that evidence without a competing adjudicated source.
    Other fields compare structured data. Support counts positional overlap on a
    complete word other than an article. It can miss legitimate evidence outside
    the adjudication and can overlap the wrong context. Evidence diagnostics prefer
    the exact quote to containment or partial overlap and are disjoint. A transfer
    by value requires a mismatch with the anchored subject and that another
    adjudicated subject has the proposed value with the same polarity.
    """
    message = _message(text)
    expected_facts = [_fact(message, fact, adjudicated=True) for fact in reference["hechos"]]
    predicted_facts = [_fact(message, fact) for fact in predicted["hechos"]] if valid else []
    expected_intents = reference["intencion"]
    predicted_intents = predicted["intencion"] if valid else []
    fact_pairs = _maximum_matching([_fact_edges(fact, expected_facts) for fact in predicted_facts])
    expected_keys = [_intent_key(intent) for intent in expected_intents]
    intent_pairs = _maximum_matching(
        [
            [index for index, other in enumerate(expected_keys) if key == other]
            for key in map(_intent_key, predicted_intents)
        ]
    )
    fact_citations = _citations([fact.evidence for fact in predicted_facts])
    intent_citations = _citations(
        [message.evidence(intent.get("cita")) for intent in predicted_intents]
    )
    return {
        "facts": _total(len(fact_pairs), len(expected_facts), len(predicted_facts), valid=valid),
        "intents": _total(
            len(intent_pairs), len(expected_keys), len(predicted_intents), valid=valid
        ),
        "fields": _breakdown(
            [fact.field for fact in expected_facts],
            [fact.field for fact in predicted_facts],
            fact_pairs,
        ),
        "kinds": _breakdown(
            [intent["tipo"] for intent in expected_intents],
            [intent["tipo"] for intent in predicted_intents],
            intent_pairs,
        ),
        "polarities": _breakdown(
            [fact.polarity for fact in expected_facts],
            [fact.polarity for fact in predicted_facts],
            fact_pairs,
        ),
        **_evidence_counts(expected_facts, predicted_facts),
        "cited": fact_citations["cited"] + intent_citations["cited"],
        "literal": fact_citations["literal"] + intent_citations["literal"],
        "fact_citations": fact_citations,
        "intent_citations": intent_citations,
    }
