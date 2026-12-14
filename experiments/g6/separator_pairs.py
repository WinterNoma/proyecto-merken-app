"""Describe paired responses for the post hoc separator trial."""

from json import JSONDecoder

from .bank import index
from .score import align

JSON_WHITESPACE = " \t\n\r"
TOKEN_LIMIT = 384
MIN_CUT_WHITESPACE = 100
MAX_SEPARATOR_WHITESPACE = 1

type Pairs = dict[str, tuple[dict, dict]]


def _reject_constant(value: str) -> None:
    raise ValueError(f"invalid JSON constant: {value}")


DECODER = JSONDecoder(parse_constant=_reject_constant)


def _facts_prefix(output: str) -> tuple[list, str] | None:
    root = output.lstrip(JSON_WHITESPACE)
    if not root.startswith("{"):
        return None
    member = root[1:].lstrip(JSON_WHITESPACE)
    try:
        key, end = DECODER.raw_decode(member)
        colon = member[end:].lstrip(JSON_WHITESPACE)
        if key != "hechos" or not colon.startswith(":"):
            return None
        value = colon[1:].lstrip(JSON_WHITESPACE)
        facts, end = DECODER.raw_decode(value)
    except (ValueError, RecursionError):
        return None
    if not isinstance(facts, list):
        return None
    return facts, value[end:]


def _separator_cut(row: dict) -> list | None:
    if row["finish"] != "limit" or row["output_tokens"] != TOKEN_LIMIT:
        return None
    prefix = _facts_prefix(row["output"])
    if prefix is None:
        return None
    facts, suffix = prefix
    if len(suffix) >= MIN_CUT_WHITESPACE and not suffix.strip(JSON_WHITESPACE):
        return facts
    return None


def _separator_start(output: str) -> tuple[int, str] | None:
    prefix = _facts_prefix(output)
    if prefix is None:
        return None
    suffix = prefix[1]
    following = suffix.lstrip(JSON_WHITESPACE)
    return len(suffix) - len(following), following


def _compatible_separator(output: str) -> bool:
    separator = _separator_start(output)
    if separator is None:
        return False
    whitespace, following = separator
    return following.startswith(",") and whitespace <= MAX_SEPARATOR_WHITESPACE


def _validate_trial_spacing(rows: list[dict]) -> None:
    for row in rows:
        separator = _separator_start(row["output"])
        if separator is not None and separator[0] > MAX_SEPARATOR_WHITESPACE:
            raise ValueError(f"invalid trial separator spacing: {row['id']}")


def _usable(row: dict) -> bool:
    return not row.get("error") and row["finish"] in ("eog", "limit")


def _counted(groups: dict[str, list[str]]) -> dict:
    return {group: {"count": len(ids), "ids": ids} for group, ids in groups.items()}


def _pair(
    reference: dict[str, dict], trial: dict[str, dict], turn_ids: list[str], *, arm: str
) -> tuple[Pairs, dict[str, list[str]]]:
    pairs = {}
    groups = {
        "neither_called": [],
        "reference_only_called": [],
        "trial_only_called": [],
        "divergent_prompt": [],
        "native_failure": [],
        "identical_output": [],
        "altered_output": [],
    }
    for key in turn_ids:
        before = reference.get(key)
        after = trial.get(key)
        if before is None:
            group = "neither_called" if after is None else "trial_only_called"
        elif after is None:
            group = "reference_only_called"
        elif before["input_sha256"] != after["input_sha256"]:
            if arm == "fixed":
                raise ValueError(f"changed fixed prompt: {key}")
            group = "divergent_prompt"
        elif not (_usable(before) and _usable(after)):
            group = "native_failure"
        else:
            pairs[key] = before, after
            group = "identical_output" if before["output"] == after["output"] else "altered_output"
        groups[group].append(key)
    return pairs, groups


def _fixed_schema(pairs: Pairs, cuts: dict[str, list], reference: dict, trial: dict) -> dict:
    groups = {
        "lost": [],
        "unavailable": [],
        "unavailable_after_valid_reference": [],
        "recovered_after_reference_cut": [],
        "comparable_without_schema_after_reference_cut": [],
        "noncomparable_after_reference_cut": [],
    }
    cut_facts = {"identical": [], "changed": [], "unavailable": []}
    control = {"eligible": [], "altered_output": [], "lost_schema": [], "unavailable_schema": []}
    for key, (before, after) in pairs.items():
        was_valid = _usable(before) and reference[key]["schema"]
        is_valid = trial[key]["schema"] if _usable(after) else None
        if is_valid is None:
            groups["unavailable"].append(key)
            if was_valid:
                groups["unavailable_after_valid_reference"].append(key)
        elif was_valid and not is_valid:
            groups["lost"].append(key)
        if key in cuts:
            if is_valid is None:
                groups["noncomparable_after_reference_cut"].append(key)
            elif is_valid:
                groups["recovered_after_reference_cut"].append(key)
            else:
                groups["comparable_without_schema_after_reference_cut"].append(key)
            prefix = _facts_prefix(after["output"]) if is_valid is not None else None
            if prefix is None:
                cut_facts["unavailable"].append(key)
            else:
                group = "identical" if cuts[key] == prefix[0] else "changed"
                cut_facts[group].append(key)
        if was_valid and _compatible_separator(before["output"]):
            control["eligible"].append(key)
            if is_valid is None:
                control["unavailable_schema"].append(key)
                continue
            if before["output"] != after["output"]:
                control["altered_output"].append(key)
            if not is_valid:
                control["lost_schema"].append(key)
    return {
        **_counted(groups),
        "facts_after_reference_cut": _counted(cut_facts),
        "compatible_control": _counted(control),
    }


def compare(
    reference_rows: list[dict],
    reference_decisions: dict[str, dict],
    trial_rows: list[dict],
    trial_decisions: dict[str, dict],
    targets: dict[str, dict],
) -> dict:
    """Compare physical outputs only when both arms queried the same prompt."""
    reference = align(
        reference_rows, {k: v.copy() for k, v in reference_decisions.items()}, targets
    )
    trial = align(trial_rows, {k: v.copy() for k, v in trial_decisions.items()}, targets)
    _validate_trial_spacing(trial_rows)
    turn_ids = sorted(targets)
    trajectories = {}
    report = {"by_trajectory": trajectories}
    for arm, rows in reference.items():
        reference_by_id = index(rows)
        trial_by_id = index(trial[arm])
        cuts = {
            key: facts
            for key, before in sorted(reference_by_id.items())
            if _usable(before) and (facts := _separator_cut(before)) is not None
        }
        pairs, groups = _pair(reference_by_id, trial_by_id, turn_ids, arm=arm)
        noncomparable_cuts = [key for key in cuts if key not in pairs]
        by_reason = {
            reason: [key for key in groups[reason] if key in cuts]
            for reason in ("reference_only_called", "divergent_prompt", "native_failure")
        }
        trajectories[arm] = {
            "turns": len(turn_ids),
            "matching_prompts": len(pairs) + len(groups["native_failure"]),
            "comparable_outputs": len(pairs),
            **_counted({**groups, "reference_separator_cut": list(cuts)}),
            "noncomparable_reference_separator_cut": {
                "count": len(noncomparable_cuts),
                "ids": noncomparable_cuts,
                "by_reason": _counted(by_reason),
            },
        }
        if arm == "fixed":
            fixed_pairs = {key: (reference_by_id[key], trial_by_id[key]) for key in turn_ids}
            report["fixed_schema"] = _fixed_schema(
                fixed_pairs, cuts, reference_decisions, trial_decisions
            )
    return report
