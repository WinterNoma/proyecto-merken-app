"""Measure the backup policy's ceiling before any model-dependent state."""

import argparse
from pathlib import Path

from .bank import BANK, index, labels, models, read_lines, verify_files
from .native import store_report
from .score import COHORTS, Rows


def _read_decisions(path: Path, arm: str) -> Rows:
    return {key: row[arm] for key, row in index(read_lines(path)).items()}


def _check_turn_ids(targets: Rows, rows: Rows, source: str) -> None:
    if targets.keys() != rows.keys():
        missing = sorted(targets.keys() - rows.keys())
        extra = sorted(rows.keys() - targets.keys())
        raise ValueError(f"{source}: turn IDs differ from bank, missing={missing}, extra={extra}")


def _episode_turns(targets: Rows) -> dict[str, list[str]]:
    episodes = {}
    for key in targets:
        episode, _, number = key.rpartition(".")
        turns = episodes.setdefault(episode, [])
        if not episode or number != str(len(turns) + 1):
            raise ValueError(f"unexpected bank turn: {key}")
        turns.append(key)
    return episodes


def _first_call(turns: list[str], backup: Rows, rules: Rows, model: str) -> str | None:
    for key in turns:
        decision = backup[key]
        called = decision.get("called")
        if type(called) is not bool:
            raise ValueError(f"{model}: invalid called flag at {key}")
        if called:
            return key
        if rules[key].get("called") is not False or decision != rules[key]:
            raise ValueError(f"{model}: backup differs from rules before first call at {key}")
    return None


def _common_first_calls(
    episodes: dict[str, list[str]], rules: Rows, backups: dict[str, Rows]
) -> dict[str, str | None]:
    first_model, *other_models = backups
    first_calls = {
        episode: _first_call(turns, backups[first_model], rules, first_model)
        for episode, turns in episodes.items()
    }
    for model in other_models:
        for episode, turns in episodes.items():
            observed = _first_call(turns, backups[model], rules, model)
            expected = first_calls[episode]
            if observed != expected:
                raise ValueError(
                    f"first call differs at {episode}: {first_model}={expected}, {model}={observed}"
                )
    return first_calls


def _cohort_report(
    episodes: dict[str, list[str]], first_calls: dict[str, str | None], targets: Rows, rules: Rows
) -> dict:
    all_turns = []
    prefix = []
    for episode, turns in episodes.items():
        first_call = first_calls[episode]
        all_turns.extend(turns)
        prefix.extend(turns if first_call is None else turns[: turns.index(first_call)])
    expected_help = {key for key in all_turns if "ayuda" in targets[key]["acciones"]}
    action_errors = [key for key in prefix if rules[key]["action"] not in targets[key]["acciones"]]
    help_omissions = [
        key for key in prefix if key in expected_help and rules[key]["action"] != "ayuda"
    ]
    return {
        "turns": len(all_turns),
        "prefix_turns": len(prefix),
        "expected_help": len(expected_help),
        "unavoidable_action_errors": len(action_errors),
        "unavoidable_help_omissions": len(help_omissions),
        "max_correct_actions": len(all_turns) - len(action_errors),
        "max_true_help": len(expected_help) - len(help_omissions),
        "first_call_by_episode": {episode: first_calls[episode] for episode in episodes},
        "action_error_ids": action_errors,
        "help_omission_ids": help_omissions,
    }


def analyze(targets: Rows, rules: Rows, backups: dict[str, Rows]) -> dict:
    if not backups:
        raise ValueError("at least one model is required")
    _check_turn_ids(targets, rules, "rules")
    for model, decisions in backups.items():
        _check_turn_ids(targets, decisions, model)
    episodes = _episode_turns(targets)
    first_calls = _common_first_calls(episodes, rules, backups)
    return {
        cohort: _cohort_report(
            {episode: turns for episode, turns in episodes.items() if episode[0] in batches},
            first_calls,
            targets,
            rules,
        )
        for cohort, batches in COHORTS.items()
    }


def report(projected: Path, names: list[str]) -> dict:
    if len(names) != len(set(names)):
        raise ValueError("duplicate model name")
    if unknown := sorted(set(names) - models().keys()):
        raise ValueError(f"unknown models: {unknown}")
    input_hash = verify_files(BANK / "inputs.sha256.json", BANK)
    target_hash = verify_files(BANK / "targets.sha256.json", BANK)
    rules = _read_decisions(projected / "controls.jsonl", "rules")
    backups = {
        name: _read_decisions(projected / f"{name}.jsonl", "backup") for name in sorted(names)
    }
    return {
        "input_manifest_sha256": input_hash,
        "target_manifest_sha256": target_hash,
        "models": list(backups),
        "cohorts": analyze(labels(), rules, backups),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--projected", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("names", nargs="+")
    args = parser.parse_args()
    store_report(report(args.projected, args.names), args.out)


if __name__ == "__main__":
    main()
