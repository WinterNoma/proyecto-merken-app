"""Score the frozen external Spanish pairs after prediction capture."""

import re
import unicodedata
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

from experiments.g6.bank import decode, digest, index

INPUTS = "pares.es.inputs.jsonl"
LABELS = "pares.es.labels.jsonl"
FROZEN_SHA256 = {
    INPUTS: "acc8246da2744518cda49b91f9d71f76fe32656308f0e9e2cf1547f4fae59e8c",
    LABELS: "47d055290836feabde264ee1668676265221d8f089cdc87b71f1a48eb09ad5ea",
}
CASE_ID = re.compile(r"HF-[0-9a-f]{12}")
WORD = re.compile(r"\w")
ARMS = ("rules", "raw", "admitted")
SUBJECTS = ("yo", "otra_persona")
POLARITIES = ("afirma", "niega", "incierto")
PATTERNS = (
    (("yo", "afirma"),),
    (("otra_persona", "afirma"),),
    (("yo", "niega"),),
    (("otra_persona", "niega"),),
    (("yo", "incierto"),),
    (("otra_persona", "incierto"),),
    (("yo", "afirma"), ("otra_persona", "niega")),
    (("yo", "niega"), ("otra_persona", "afirma")),
    (("otra_persona", "afirma"), ("yo", "niega")),
    (("otra_persona", "niega"), ("yo", "afirma")),
)
REVERSALS = ((7, 10), (8, 9))

type FactKey = tuple[str, str, str]
type Proposal = tuple[FactKey, str]
type Clash = tuple[str, str]


@dataclass(frozen=True)
class Reference:
    key: FactKey
    start: int
    end: int


@dataclass(frozen=True)
class Case:
    text: str
    facts: tuple[Reference, ...]

    @property
    def expected(self) -> Counter[FactKey]:
        return Counter(fact.key for fact in self.facts)

    def clauses(self) -> list[str]:
        return [self.text[fact.start : fact.end].casefold() for fact in self.facts]

    def pair_frame(self) -> tuple[str, str, str]:
        first, second = self.facts
        return (
            self.text[: first.start],
            self.text[first.end : second.start],
            self.text[second.end :],
        )


@dataclass(frozen=True)
class Result:
    expected: Counter[FactKey]
    observed: Counter[FactKey]
    failed: bool

    @property
    def exact(self) -> bool:
        return not self.failed and self.observed == self.expected


def _index(rows: list[dict]) -> dict[str, dict]:
    if any(
        not isinstance(row, dict)
        or not isinstance(row.get("id"), str)
        or CASE_ID.fullmatch(row["id"]) is None
        for row in rows
    ):
        raise ValueError("invalid pair ID")
    return index(rows)


def _read(bank: Path, filename: str) -> dict[str, dict]:
    payload = (bank / filename).read_bytes()
    if digest(payload) != FROZEN_SHA256[filename]:
        raise ValueError(f"SHA-256 mismatch: {filename}")
    return _index([decode(line) for line in payload.decode("utf-8").split("\n") if line])


def _fact_key(field: object, subject: object, polarity: object) -> FactKey:
    if (
        not isinstance(field, str)
        or not field.strip()
        or not isinstance(subject, str)
        or subject not in SUBJECTS
        or not isinstance(polarity, str)
        or polarity not in POLARITIES
    ):
        raise ValueError("invalid field, subject or polarity")
    return field, subject, polarity


def _whole_span(text: str, start: int, end: int) -> bool:
    for offset in (start, end):
        if not 0 < offset < len(text):
            continue
        left, right = text[offset - 1], text[offset]
        if unicodedata.category(right).startswith("M"):
            return False
        if WORD.fullmatch(right) and (
            WORD.fullmatch(left) or unicodedata.category(left).startswith("M")
        ):
            return False
    return True


def _reference(item: dict, text: str) -> Reference:
    if not isinstance(item, dict) or item.keys() != {
        "field",
        "subject",
        "polarity",
        "evidence",
        "start",
        "end",
    }:
        raise ValueError("invalid reference fact")
    start, end, evidence = item["start"], item["end"], item["evidence"]
    if (
        type(start) is not int
        or type(end) is not int
        or not 0 <= start < end <= len(text)
        or not isinstance(evidence, str)
        or not evidence.strip()
        or text[start:end] != evidence
        or not _whole_span(text, start, end)
    ):
        raise ValueError("invalid reference evidence or character offsets")
    return Reference(_fact_key(item["field"], item["subject"], item["polarity"]), start, end)


def _bank(bank: Path) -> tuple[dict[str, Case], list[tuple[str, str]]]:
    inputs, labels = _read(bank, INPUTS), _read(bank, LABELS)
    if not inputs or inputs.keys() != labels.keys():
        raise ValueError("unaligned pair IDs or empty bank")
    cases: dict[str, Case] = {}
    terms: dict[str, dict[int, str]] = {}
    for key, row in inputs.items():
        target = labels[key]
        text, term, pattern = row.get("text"), target.get("term"), target.get("pattern")
        if (
            row.keys() != {"id", "text"}
            or target.keys() != {"id", "term", "pattern", "facts"}
            or not isinstance(text, str)
            or not text.strip()
            or not isinstance(term, str)
            or not term.strip()
            or type(pattern) is not int
            or not 1 <= pattern <= len(PATTERNS)
            or not isinstance(target["facts"], list)
        ):
            raise ValueError("invalid pair record")
        facts = tuple(_reference(item, text) for item in target["facts"])
        if tuple(fact.key[1:] for fact in facts) != PATTERNS[pattern - 1] or any(
            left.end > right.start for left, right in zip(facts, facts[1:])
        ):
            raise ValueError("references disagree with the pattern or evidence order")
        groups = terms.setdefault(term, {})
        if pattern in groups:
            raise ValueError("repeated pattern for a term")
        groups[pattern] = key
        cases[key] = Case(text, facts)

    pairs = []
    for group in terms.values():
        if group.keys() != set(range(1, len(PATTERNS) + 1)):
            raise ValueError("incomplete term patterns")
        if len({fact.key[0] for key in group.values() for fact in cases[key].facts}) != 1:
            raise ValueError("term patterns disagree on the field")
        for first, second in REVERSALS:
            left, right = group[first], group[second]
            if cases[left].clauses() != cases[right].clauses()[::-1]:
                raise ValueError("paired clauses differ beyond reversal and casing")
            if cases[left].pair_frame() != cases[right].pair_frame():
                raise ValueError("paired text differs outside the annotated clauses")
            pairs.append((left, right))
    return cases, pairs


def _proposals(value: object, *, can_fail: bool) -> list[Proposal] | None:
    if value is None and can_fail:
        return None
    if not isinstance(value, list):
        raise ValueError("expected a list of facts or a permitted failure")
    facts = []
    for fact in value:
        if not isinstance(fact, dict) or not isinstance(fact.get("cita"), str):
            raise ValueError("invalid prediction fact or citation")
        key = _fact_key(fact.get("campo"), fact.get("sujeto"), fact.get("polaridad"))
        facts.append((key, fact["cita"]))
    return facts


def _evidence_hit(case: Case, key: FactKey, quote: str) -> Reference | None:
    # A complete, isolated clause avoids inferring scope from keywords.
    hits = set()
    for match in re.finditer(f"(?={re.escape(quote)})", case.text):
        start, end = match.start(), match.start() + len(quote)
        overlapping = [fact for fact in case.facts if start < fact.end and fact.start < end]
        if len(overlapping) != 1 or not _whole_span(case.text, start, end):
            return None
        fact = overlapping[0]
        if fact.key != key or start > fact.start or end < fact.end:
            return None
        hits.add(fact)
    return next(iter(hits)) if len(hits) == 1 else None


def _citations(case: Case, proposals: list[Proposal]) -> Counter[str]:
    counts: Counter[str] = Counter()
    credited = set()
    for key, quote in proposals:
        counts["proposals"] += 1
        if not quote.strip():
            counts["missing"] += 1
        elif quote not in case.text:
            counts["absent"] += 1
        else:
            counts["literal"] += 1
            supported = _evidence_hit(case, key, quote)
            if supported is not None:
                counts["supported"] += 1
                credited.add(supported)
    counts["credited_facts"] = len(credited)
    return counts


def _matches(expected: Counter, observed: Counter) -> dict[str, int]:
    tp = (expected & observed).total()
    return {"tp": tp, "fp": observed.total() - tp, "fn": expected.total() - tp}


def _summary(results: list[Result]) -> dict[str, int]:
    totals: Counter[str] = Counter(
        dict.fromkeys(("cases", "tp", "fp", "fn", "exact", "abstentions", "failures"), 0)
    )
    for result in results:
        totals.update(_matches(result.expected, result.observed))
        totals["cases"] += 1
        totals["exact"] += result.exact
        totals["abstentions"] += not result.failed and not result.observed
        totals["failures"] += result.failed
    return dict(totals)


def _breakdown(results: list[Result], slot: int, categories: tuple[str, ...]) -> dict:
    # Match full facts per case before pooling counts across cases or categories.
    matched = sum((result.expected & result.observed for result in results), Counter())
    expected = sum((result.expected for result in results), Counter())
    observed = sum((result.observed for result in results), Counter())
    breakdown = {}
    for category in categories:
        tp = sum(count for key, count in matched.items() if key[slot] == category)
        breakdown[category] = {
            "tp": tp,
            "fp": sum(count for key, count in observed.items() if key[slot] == category) - tp,
            "fn": sum(count for key, count in expected.items() if key[slot] == category) - tp,
        }
    return breakdown


def _reversals(results: dict[str, Result], pairs: list[tuple[str, str]]) -> dict[str, int]:
    counts = dict.fromkeys(
        ("pairs", "failed", "both_exact", "same_incorrect", "changed", "one_exact"), 0
    )
    for first, second in pairs:
        left, right = results[first], results[second]
        counts["pairs"] += 1
        if left.failed or right.failed:
            counts["failed"] += 1
        elif left.exact and right.exact:
            counts["both_exact"] += 1
        elif left.observed == right.observed:
            counts["same_incorrect"] += 1
        else:
            counts["changed"] += 1
            counts["one_exact"] += left.exact or right.exact
    return counts


def _other_only(results: list[Result]) -> dict[str, int]:
    counts = dict.fromkeys(("cases", "false_self_affirmation_cases", "false_self_affirmations"), 0)
    for result in results:
        fields = {
            field
            for field, subject, polarity in result.expected
            if subject == "otra_persona"
            and polarity == "afirma"
            and (field, "yo", "afirma") not in result.expected
        }
        if fields:
            false_claims = sum(result.observed[field, "yo", "afirma"] for field in fields)
            counts["cases"] += 1
            counts["false_self_affirmations"] += false_claims
            counts["false_self_affirmation_cases"] += bool(false_claims)
    return counts


def _clashes(facts: Counter[FactKey]) -> set[Clash]:
    return {
        (field, subject)
        for field, subject, polarity in facts
        if polarity == "afirma" and (field, subject, "niega") in facts
    }


def _clash_counts(by_case: dict[str, set[Clash]]) -> dict[str, int]:
    return {
        "turns": sum(bool(clashes) for clashes in by_case.values()),
        "field_subject_pairs": sum(map(len, by_case.values())),
    }


def _arm(
    cases: dict[str, Case], rows: dict[str, dict], pairs: list[tuple[str, str]], arm: str
) -> tuple[dict, dict[str, set[Clash]]]:
    results = {}
    citations = Counter(
        dict.fromkeys(
            ("proposals", "missing", "absent", "literal", "supported", "credited_facts"), 0
        )
    )
    for case_id, case in cases.items():
        proposals = _proposals(rows[case_id][arm], can_fail=arm != "rules")
        observed = Counter(key for key, _ in proposals or ())
        results[case_id] = Result(case.expected, observed, proposals is None)
        citations.update(_citations(case, proposals or []))
    clashes = {case_id: _clashes(result.observed) for case_id, result in results.items()}
    all_results = list(results.values())
    return {
        "overall": _summary(all_results),
        "simple": _summary([result for result in all_results if result.expected.total() == 1]),
        "mixed": _summary([result for result in all_results if result.expected.total() == 2]),
        "by_subject": _breakdown(all_results, 1, SUBJECTS),
        "by_polarity": _breakdown(all_results, 2, POLARITIES),
        "citations": dict(citations),
        "other_only": _other_only(all_results),
        "order_reversal": _reversals(results, pairs),
        "contradictions": _clash_counts(clashes),
    }, clashes


def evaluate(bank: Path, predictions: list[dict]) -> dict:
    """Return aggregate counts only, using one captured prediction per frozen input ID."""
    cases, pairs = _bank(bank)
    rows = _index(predictions)
    if rows.keys() != cases.keys() or any(set(ARMS) - row.keys() for row in rows.values()):
        raise ValueError("incomplete, unexpected or unaligned prediction records")
    report = {
        "cases": len(cases),
        "expected_facts": sum(len(case.facts) for case in cases.values()),
    }
    clashes = {}
    for arm in ARMS:
        report[arm], clashes[arm] = _arm(cases, rows, pairs, arm)
    raw, admitted = clashes["raw"], clashes["admitted"]
    report["contradiction_survival"] = {
        "raw": _clash_counts(raw),
        "surviving": _clash_counts({key: raw[key] & admitted[key] for key in cases}),
        "admitted_only": _clash_counts({key: admitted[key] - raw[key] for key in cases}),
    }
    return report
