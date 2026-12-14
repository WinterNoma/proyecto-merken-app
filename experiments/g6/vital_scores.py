from __future__ import annotations

import json
import math
import re
from collections import defaultdict
from dataclasses import dataclass, field

type Numeric = int | float
type Key = tuple[str, str, Numeric]
type Span = tuple[int, int]

_REASONS = ("negation", "third_party", "ambiguous")
_NUMBER = re.compile(r"[+-]?\d+(?:[.,]\d+)?")
_CLOCK = r"\d{1,2}(?::\d{2})?(?!\d|[.,:]\d)(?:[ \t]*[ap]\.?[ \t]*m\.?(?!\w))?"
_SLEEP_INTERVAL = re.compile(
    rf"\b(?:de|desde|from|entre|between)\s+(?:las?\s+)?"
    rf"(?P<endpoints>{_CLOCK}\s+(?:a|hasta|to|until|till|y|and)\s+"
    rf"(?:las?\s+)?{_CLOCK})(?!\w)",
    re.IGNORECASE,
)
_NUMBER_WORD = re.compile(
    r"(?i)\b(?:cero|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|"
    r"once|doce|trece|catorce|quince|dieci\w*|veinte|veinti\w*|treinta|cuarenta|"
    r"cincuenta|sesenta|setenta|ochenta|noventa|cien(?:to)?|\w+cientos?|"
    r"mil|medio|media|zero|one|two|three|four|five|six|seven|eight|nine|ten|"
    r"eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|"
    r"twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|half)\b"
)


@dataclass(frozen=True)
class Claim:
    key: Key
    spans: tuple[Span, ...]
    record_spans: tuple[Span, ...]


@dataclass(frozen=True)
class Annotation:
    key: Key
    spans: tuple[Span, ...]
    reason: str | None


@dataclass(frozen=True)
class ProposalStage:
    claims: list[Claim]
    schema_valid: bool
    validated: bool
    failed: bool


@dataclass
class Counts:
    tp: int = 0
    fp: int = 0
    fn: int = 0
    literal: int = 0
    citado: int = 0
    negation: int = 0
    third_party: int = 0
    ambiguous: int = 0
    indeterminate_attribution: int = 0

    def add(self, other: Counts) -> None:
        for name, count in vars(other).items():
            setattr(self, name, getattr(self, name) + count)

    def report(self) -> dict:
        predicted = self.tp + self.fp
        expected = self.tp + self.fn
        combined = predicted + expected
        return {
            **vars(self),
            "precision": self.tp / predicted if predicted else 0.0,
            "recall": self.tp / expected if expected else 0.0,
            "f1": 2 * self.tp / combined if combined else 0.0,
        }


@dataclass
class Summary:
    by_field: dict[str, Counts] = field(default_factory=lambda: defaultdict(Counts))
    turns: int = 0
    exact: int = 0
    numeric_exact: int = 0
    schema_valid: int = 0
    validated: int = 0
    failed: int = 0

    def add(self, other: Summary) -> None:
        self.turns += other.turns
        self.exact += other.exact
        self.numeric_exact += other.numeric_exact
        self.schema_valid += other.schema_valid
        self.validated += other.validated
        self.failed += other.failed
        for name, counts in other.by_field.items():
            self.by_field[name].add(counts)

    def for_key(self, key: Key) -> Counts:
        return self.by_field[f"{key[0]}.{key[1]}"]

    def report(self) -> dict:
        totals = Counts()
        for counts in self.by_field.values():
            totals.add(counts)
        return {
            **totals.report(),
            "turns": self.turns,
            "exact": self.exact,
            "numeric_exact": self.numeric_exact,
            "schema_valid": self.schema_valid,
            "validated": self.validated,
            "failed": self.failed,
            "by_field": {name: counts.report() for name, counts in sorted(self.by_field.items())},
        }


def _key(indicator: object, name: object, value: object) -> Key | None:
    if not isinstance(indicator, str) or not indicator.strip():
        return None
    if not isinstance(name, str) or not name.strip():
        return None
    if type(value) is int or (type(value) is float and math.isfinite(value)):
        return indicator, name, value
    return None


def _spans(text: str, quote: object) -> tuple[Span, ...]:
    if not isinstance(quote, str) or not quote.strip():
        return ()
    pattern = re.compile(f"(?=({re.escape(quote)}))")
    return tuple(match.span(1) for match in pattern.finditer(text))


def _field_spans(text: str, quote: object, records: tuple[Span, ...]) -> tuple[Span, ...]:
    return tuple(
        (left, right)
        for left, right in _spans(text, quote)
        if any(start <= left and right <= stop for start, stop in records)
    )


def _annotations(text: str, items: list, *, excluded: bool) -> list[Annotation]:
    annotations = []
    for item in items:
        key = _key(item["indicator"], item["key"], item["value"])
        spans = _spans(text, item["quote"])
        reason = item["reason"] if excluded else None
        if key is None or not spans or (excluded and reason not in _REASONS):
            raise ValueError("Invalid vital-sign annotation")
        annotations.append(Annotation(key, spans, reason))
    return annotations


def _claims(text: str, proposal: dict | None) -> list[Claim]:
    if proposal is None or not isinstance(records := proposal.get("records"), list):
        return []
    claims = []
    for record in records:
        if not isinstance(record, dict) or not isinstance(fields := record.get("fields"), list):
            continue
        record_spans = _spans(text, record.get("quote"))
        for candidate in fields:
            if not isinstance(candidate, dict):
                continue
            key = _key(record.get("indicator"), candidate.get("key"), candidate.get("value"))
            if key is not None:
                spans = _field_spans(text, candidate.get("quote"), record_spans)
                claims.append(Claim(key, spans, record_spans))
    return claims


def _object(pairs: list[tuple[str, object]]) -> dict:
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("Duplicate JSON object key")
        result[key] = value
    return result


def _invalid_json_number(value: str) -> None:
    raise ValueError(f"Invalid JSON number: {value}")


def _raw_model_proposal(response: dict) -> dict | None:
    if response.get("finish") not in ("eog", "limit") or not isinstance(
        output := response.get("output"), str
    ):
        return None
    try:
        proposal = json.loads(
            output, object_pairs_hook=_object, parse_constant=_invalid_json_number
        )
    except (ValueError, RecursionError):
        return None
    return proposal if isinstance(proposal, dict) else None


def _proposal(value: object) -> dict | None:
    return value if isinstance(value, dict) else None


def _stage(
    text: str, proposal: dict | None, issues: object, *, failed: bool, require_valid: bool
) -> ProposalStage:
    # The Rust runner reports an issue list only after deserializing a Proposal.
    schema_valid = (
        proposal is not None
        and proposal.get("schema_version") == 1
        and type(proposal.get("schema_version")) is int
        and isinstance(proposal.get("records"), list)
        and isinstance(issues, list)
        and all(issue["error"]["code"] != "invalid_schema" for issue in issues)
    )
    validated = schema_valid and issues == []
    if require_valid and (failed or not validated):
        return ProposalStage([], schema_valid, validated, True)
    return ProposalStage(
        _claims(text, proposal), schema_valid, validated, failed or not schema_valid
    )


def _stages(text: str, response: dict, mode: str) -> tuple[ProposalStage, ProposalStage]:
    proposal = _proposal(response.get("proposal"))
    issues = response.get("issues")
    failed = response.get("error") is not None
    if mode == "vitals":
        raw = _raw_model_proposal(response)
        raw_issues = response.get("raw_issues")
        failed = failed or response.get("finish") not in ("eog", "limit")
    else:
        raw = proposal
        raw_issues = issues
    return (
        _stage(text, raw, raw_issues, failed=failed, require_valid=False),
        _stage(text, proposal, issues, failed=failed, require_valid=True),
    )


def _contains(outer: Span, inner: Span) -> bool:
    return outer[0] <= inner[0] and inner[1] <= outer[1]


def _overlaps(first: Span, second: Span) -> bool:
    return first[0] < second[1] and second[0] < first[1]


def _has_whole_tokens(span: Span, tokens: list[Span]) -> bool:
    return all(not _overlaps(span, token) or _contains(span, token) for token in tokens)


def _anchors(text: str, annotation: Annotation, numerals: list[tuple[Span, str]]) -> list[Span]:
    anchors = [
        span for span, number in numerals if float(number.replace(",", ".")) == annotation.key[2]
    ]
    if annotation.key[:2] == ("sleep", "hours"):
        intervals = [
            (hit.start("endpoints"), hit.start("endpoints") + len(hit["endpoints"].rstrip(".")))
            for hit in _SLEEP_INTERVAL.finditer(text)
        ]
        # An endpoint can equal the duration by coincidence, so both endpoints are evidence.
        return [
            next((interval for interval in intervals if _contains(interval, span)), span)
            for span in anchors
        ]
    return anchors


def _backs(text: str, spans: tuple[Span, ...], annotation: Annotation) -> bool:
    if not spans:
        return False
    numeral_spans = [(hit.span(), hit[0]) for hit in _NUMBER.finditer(text)]
    word_spans = [hit.span() for hit in _NUMBER_WORD.finditer(text)]
    tokens = [span for span, _ in numeral_spans] + word_spans
    complete_spans = [span for span in spans if _has_whole_tokens(span, tokens)]
    for evidence in annotation.spans:
        if not _has_whole_tokens(evidence, tokens):
            continue
        numerals = [(span, number) for span, number in numeral_spans if _contains(evidence, span)]
        anchors = _anchors(text, annotation, numerals)
        if anchors:
            if any(_contains(span, anchor) for span in complete_spans for anchor in anchors):
                return True
            continue
        number_parts = [span for span, _ in numerals]
        number_parts.extend(span for span in word_spans if _contains(evidence, span))
        if any(_contains(span, evidence) for span in complete_spans):
            return True
        if number_parts and any(
            all(_contains(span, part) for part in number_parts) for span in complete_spans
        ):
            return True
    return False


def _match(options: list[list[int]], *, order: list[int]) -> dict[int, int]:
    owners: dict[int, int] = {}

    def assign(candidate: int, seen: set[int]) -> bool:
        for expected in options[candidate]:
            if expected in seen:
                continue
            seen.add(expected)
            if expected not in owners or assign(owners[expected], seen):
                owners[expected] = candidate
                return True
        return False

    for candidate in order:
        assign(candidate, set())
    return {candidate: expected for expected, candidate in owners.items()}


def _measure(
    text: str, stage: ProposalStage, positive: list[Annotation], excluded: list[Annotation]
) -> Summary:
    summary = Summary(
        turns=1,
        schema_valid=int(stage.schema_valid),
        validated=int(stage.validated),
        failed=int(stage.failed),
    )
    possible = []
    supported = []
    exclusions = []
    indeterminate = set()
    for claim_index, claim in enumerate(stage.claims):
        own = [index for index, item in enumerate(positive) if item.key == claim.key]
        other = [index for index, item in enumerate(excluded) if item.key == claim.key]
        cited_own = [index for index in own if _backs(text, claim.spans, positive[index])]
        cited_other = [index for index in other if _backs(text, claim.spans, excluded[index])]
        scoped_own, scoped_other = cited_own, cited_other
        if other and not cited_own and not cited_other:
            scoped_own = [
                index for index in own if _backs(text, claim.record_spans, positive[index])
            ]
            scoped_other = [
                index for index in other if _backs(text, claim.record_spans, excluded[index])
            ]
        if own and other and bool(scoped_own) == bool(scoped_other):
            # A shared value cannot identify its source when both citations remain possible.
            indeterminate.add(claim_index)
            supported.append([])
            possible.append([])
            exclusions.append([])
            continue
        supported.append(cited_own)
        possible.append(scoped_own or ([] if scoped_other else own))
        exclusions.append(scoped_other or (other if not own else []))

    order = sorted(range(len(stage.claims)), key=lambda index: not supported[index])
    matches = _match(possible, order=order)
    unmatched = [index for index in order if index not in matches]
    definite = [
        index for index in unmatched if len({excluded[i].reason for i in exclusions[index]}) == 1
    ]
    blocked = _match(exclusions, order=definite)
    for index, claim in enumerate(stage.claims):
        counts = summary.for_key(claim.key)
        counts.literal += bool(claim.spans)
        if index in matches:
            counts.tp += 1
            counts.citado += matches[index] in supported[index]
        else:
            counts.fp += 1
            counts.indeterminate_attribution += index in indeterminate
            if index in blocked:
                reason = excluded[blocked[index]].reason
                setattr(counts, reason, getattr(counts, reason) + 1)

    matched = set(matches.values())
    for index, annotation in enumerate(positive):
        if index not in matched:
            summary.for_key(annotation.key).fn += 1

    summary.numeric_exact = int(
        not stage.failed and len(matched) == len(positive) == len(stage.claims)
    )
    summary.exact = int(stage.validated and summary.numeric_exact)
    return summary


def score_vitals(
    texts: dict[str, str], gold: dict[str, dict], responses: dict[str, dict], *, mode: str
) -> dict:
    """Score numeric claims and literal, attributable citations in runner responses."""
    if mode not in ("rules", "vitals"):
        raise ValueError("Unknown vital-sign scoring mode")
    if not texts or texts.keys() != gold.keys() or texts.keys() != responses.keys():
        raise ValueError("Texts, annotations, and responses must have the same nonempty IDs")

    totals = {"raw": Summary(), "accepted": Summary()}
    cases = {}
    for turn_id, text in texts.items():
        annotation = gold[turn_id]
        response = responses[turn_id]
        if annotation["id"] != turn_id or response.get("id") != turn_id:
            raise ValueError(f"Mismatched vital-sign turn ID: {turn_id}")
        positive = _annotations(text, annotation["values"], excluded=False)
        excluded = _annotations(text, annotation["excluded"], excluded=True)
        raw, accepted = _stages(text, response, mode)
        case = {}
        for stage_name, stage in (("raw", raw), ("accepted", accepted)):
            summary = _measure(text, stage, positive, excluded)
            totals[stage_name].add(summary)
            case[stage_name] = summary.report()
        cases[turn_id] = case
    return {"raw": totals["raw"].report(), "accepted": totals["accepted"].report(), "cases": cases}
