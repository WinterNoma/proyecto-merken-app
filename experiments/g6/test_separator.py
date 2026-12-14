from pathlib import Path

import pytest

from experiments.g6.bank import ROOT, decode, encoded, read_lines, verify_files
from experiments.g6.separator import (
    BASE,
    CONTRACT,
    MANIFEST,
    NAME,
    PROBE,
    _inputs,
    _verify_replay,
    binary_record,
    prepare,
    report,
)


def test_only_fact_list_separator_is_bounded_in_external_project(tmp_path):
    project = tmp_path / "isolated"
    prepare(project)
    work = project / "experiments/g6"
    assert verify_files(work / MANIFEST, work) == PROBE
    assert verify_files(ROOT / MANIFEST, ROOT) == BASE
    before = (ROOT / CONTRACT).read_bytes().splitlines()
    after = (work / CONTRACT).read_bytes().splitlines()
    assert after[0] == before[0].replace(b"hechos coma ", rb'hechos [ \t\n\r]? "," ws ')
    assert before[1] == after[1] + b" ws"
    assert before[2:] == after[2:]
    assert not (work / "results").exists()
    with pytest.raises(FileExistsError):
        prepare(project)
    with pytest.raises(ValueError, match="outside"):
        prepare(ROOT / "runner")


def test_unchanged_grammar_cannot_attest_the_external_runner(tmp_path):
    executable = tmp_path / "fake.exe"
    executable.write_bytes(b"MZ" + (ROOT / CONTRACT).read_bytes())
    with pytest.raises(ValueError, match="embedded grammar"):
        binary_record(executable)


def _use_original_binary(results: Path, name: str) -> None:
    header, *rows = read_lines(ROOT / "results/raw" / f"{name}.jsonl")
    header["setup"] = PROBE
    path = results / "raw" / f"{name}.jsonl"
    path.write_text("".join(encoded(row) + "\n" for row in [header, *rows]), encoding="utf-8")


def test_consistent_but_old_binary_in_both_arms_is_rejected(tmp_path):
    prepare(tmp_path / "candidate")
    grammar = tmp_path / "candidate/experiments/g6" / CONTRACT
    image = tmp_path / "probe.exe"
    image.write_bytes(b"MZ" + grammar.read_bytes())
    identity = binary_record(image)
    (tmp_path / "binary.json").write_text(encoded(identity), encoding="utf-8")
    (tmp_path / "raw").mkdir()
    _use_original_binary(tmp_path, "rules")
    _use_original_binary(tmp_path, NAME)
    (tmp_path / "decisions").mkdir()
    decisions = Path("decisions") / f"{NAME}.jsonl"
    (tmp_path / decisions).write_bytes((ROOT / "results" / decisions).read_bytes())
    with pytest.raises(ValueError, match="unexpected executable for rules"):
        report(tmp_path)
    identity["binary"] = decode((ROOT / "windows.sha256.json").read_text(encoding="utf-8"))[
        "g6-runner"
    ]
    (tmp_path / "binary.json").write_text(encoded(identity), encoding="utf-8")
    with pytest.raises(ValueError, match="derived executable"):
        report(tmp_path)


def test_changed_schema_flag_invalidates_the_replay(tmp_path):
    paths = [Path(folder) / f"{NAME}.jsonl" for folder in ("raw", "decisions")]
    for path in paths:
        (tmp_path / path.parent).mkdir()
        (tmp_path / path).write_bytes((ROOT / "results" / path).read_bytes())
    saved = _inputs(tmp_path)
    (tmp_path / "replay.json").write_text(encoded(saved), encoding="utf-8")
    _verify_replay(tmp_path)
    decisions = tmp_path / paths[1]
    rows = read_lines(decisions)
    first = rows[0]
    first["schema"] = not first["schema"]
    decisions.write_text(
        "".join(encoded(row) + "\n" for row in rows), encoding="utf-8", newline="\n"
    )
    with pytest.raises(ValueError, match="records differ from verified replay"):
        _verify_replay(tmp_path)
