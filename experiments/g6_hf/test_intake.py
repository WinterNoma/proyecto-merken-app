import json

import pytest

from experiments.g6.bank import file_digest
from experiments.g6_hf import intake


def _turn(speaker="CLIENT"):
    return {"time": "00:01", "speaker": speaker, "text": "Synthetic utterance."}


def _field(name, mode="THIRD_PARTY", *, agreed=True):
    return {"field": name, "agreed": agreed, "mode": mode, "value": [], "acceptable": [""]}


def _write_bank(folder, inputs, labels):
    for name, rows in ((intake.INPUTS, inputs), (intake.LABELS, labels)):
        (folder / name).write_text(
            "".join(json.dumps(row) + "\n" for row in rows), encoding="utf-8"
        )


def test_counts_field_entries_and_sessions_independently(tmp_path):
    _write_bank(
        tmp_path,
        [
            {"id": "a", "group": "g1", "transcript": [_turn()]},
            {"id": "b", "group": "g2", "transcript": [_turn(), _turn("WORKER"), _turn()]},
        ],
        [
            {"id": "b", "labels": [_field("topic", "CORRECTED"), _field("date", "HYPOTHETICAL")]},
            {
                "id": "a",
                "labels": [_field("topic"), _field("date"), _field("name", "CORRECTED")],
            },
        ],
    )

    assert intake.report(tmp_path) == {
        "groups": 2,
        "sessions": 2,
        "transcript_turns": 4,
        "turns_per_session": {"min": 1, "median": 2, "max": 3, "histogram": {"1": 1, "3": 1}},
        "agreed_field_entries": 5,
        "session_label_coverage": {
            "third_party": {"fields": 2, "sessions": 1},
            "corrected": {"fields": 2, "sessions": 2},
            "hypothetical": {"fields": 1, "sessions": 1},
        },
    }


@pytest.mark.parametrize(
    ("sessions", "label_ids", "error"),
    [
        ([], [], "empty bank"),
        ([("a", "g1")], ["b"], "unaligned session IDs"),
        ([("a", "g1"), ("a", "g2")], ["a"], "duplicate id"),
        ([("a", "g1")], ["a", "a"], "duplicate id"),
        ([("a", "g1"), ("b", "g1")], ["a", "b"], "repeated session group"),
        ([("a", " ")], ["a"], "invalid or repeated session group"),
        ([(" ", "g1")], [" "], "invalid session record"),
    ],
)
def test_rejects_unverifiable_sessions_and_groups(tmp_path, sessions, label_ids, error):
    _write_bank(
        tmp_path,
        [{"id": key, "group": group, "transcript": [_turn()]} for key, group in sessions],
        [{"id": key, "labels": []} for key in label_ids],
    )

    with pytest.raises(ValueError, match=error):
        intake.report(tmp_path)


@pytest.mark.parametrize(
    ("fields", "error"),
    [
        ([_field("topic", agreed=False)], "invalid agreed field label"),
        ([_field("topic", agreed=1)], "invalid agreed field label"),
        ([_field("topic", "UNKNOWN")], "invalid agreed field label"),
        ([{**_field("topic"), "acceptable": "one string"}], "invalid agreed field label"),
        ([{**_field("topic"), "value": [None]}], "invalid agreed field label"),
        ([_field("topic"), _field("topic", "CORRECTED")], "duplicate agreed field"),
    ],
)
def test_rejects_invalid_agreed_field_lists(tmp_path, fields, error):
    _write_bank(
        tmp_path,
        [{"id": "a", "group": "g1", "transcript": [_turn()]}],
        [{"id": "a", "labels": fields}],
    )

    with pytest.raises(ValueError, match=error):
        intake.report(tmp_path)


@pytest.mark.parametrize(
    ("transcript", "error"),
    [
        ([], "missing transcript turns"),
        ([{**_turn(), "time": "00:61"}], "invalid transcript turn"),
        ([_turn("OTHER")], "invalid transcript turn"),
    ],
)
def test_rejects_malformed_transcripts(tmp_path, transcript, error):
    _write_bank(
        tmp_path,
        [{"id": "a", "group": "g1", "transcript": transcript}],
        [{"id": "a", "labels": []}],
    )

    with pytest.raises(ValueError, match=error):
        intake.report(tmp_path)


@pytest.fixture
def cli_bank(tmp_path, monkeypatch):
    _write_bank(
        tmp_path,
        [{"id": "a", "group": "g1", "transcript": [_turn()]}],
        [{"id": "a", "labels": []}],
    )
    files = (intake.INPUTS, intake.LABELS)
    monkeypatch.setattr(
        intake, "FROZEN_SHA256", {name: file_digest(tmp_path / name) for name in files}
    )
    monkeypatch.setattr(intake, "SESSION_COUNT", 1)
    output = tmp_path / "result.json"
    return ["--bank", str(tmp_path), "--out", str(output)]


def test_cli_repeats_output_with_frozen_inputs(cli_bank, tmp_path):
    intake.main(cli_bank)
    result = tmp_path / "result.json"
    first = result.read_bytes()

    intake.main(cli_bank)

    assert result.read_bytes() == first
    assert json.loads(first) == intake.report(tmp_path)


@pytest.mark.parametrize("changed", [intake.INPUTS, intake.LABELS])
def test_cli_refuses_changed_bytes_even_if_the_report_matches(cli_bank, tmp_path, capsys, changed):
    path = tmp_path / changed
    path.write_bytes(path.read_bytes() + b"\n")

    with pytest.raises(SystemExit) as failure:
        intake.main(cli_bank)

    assert failure.value.code == 2
    assert f"SHA-256 mismatch: {changed}" in capsys.readouterr().err
    assert not (tmp_path / "result.json").exists()
