from pathlib import Path

import pytest

from experiments.g6.bank import digest, encoded
from experiments.g6_hf import capture, pair_scores, score
from experiments.g6_hf.score import _read_capture, project

TEMPLATE = "qwen3_sin_thinking"
EMPTY = encoded({"hechos": [], "intencion": []})


def _turns():
    return [
        {"id": "unseen-A", "text": "Tengo fiebre."},
        {"id": "unseen-B", "text": "No tengo fiebre."},
    ]


def _responses(samples):
    return [
        {
            "id": message["id"],
            "input_sha256": digest(message["prompt"].encode("utf-8")),
            "output": EMPTY,
            "output_tokens": 10,
            "finish": "eog",
        }
        for message in capture.requests(samples, TEMPLATE)
    ]


def test_requests_keep_annotations_ids_and_previous_messages_out(tmp_path, monkeypatch):
    samples = _turns()
    path = tmp_path / capture.INPUTS
    path.write_text("".join(encoded(row) + "\n" for row in samples), encoding="utf-8")
    monkeypatch.setattr(capture, "INPUT_SHA256", digest(path.read_bytes()))
    monkeypatch.setattr(capture, "SIZE", len(samples))
    first, second = capture.requests(capture.inputs(path), TEMPLATE)
    assert first["id"] != second["id"]
    assert "unseen" not in encoded([first, second])
    assert samples[1]["text"] in second["prompt"]
    assert samples[0]["text"] not in second["prompt"]
    samples[1]["annotations"] = []
    path.write_text("".join(encoded(row) + "\n" for row in samples), encoding="utf-8")
    with pytest.raises(ValueError, match="digest mismatch"):
        capture.inputs(path)
    monkeypatch.setattr(capture, "INPUT_SHA256", digest(path.read_bytes()))
    with pytest.raises(ValueError, match="input schema"):
        capture.inputs(path)


def test_capture_cannot_run_against_labels_or_publish_raw_outputs(tmp_path):
    with pytest.raises(ValueError, match="contrast input file"):
        capture.inputs(tmp_path / "other.jsonl")
    with pytest.raises(ValueError, match="outside the checkout"):
        capture.run(
            tmp_path / "absent.exe",
            tmp_path / capture.INPUTS,
            Path(__file__).parent / "must-not-open.jsonl",
            capture.CANDIDATES[0],
            weights_root=None,
        )


def test_replay_distinguishes_truncation_from_a_valid_empty_response():
    samples = _turns()
    rows = _responses(samples)
    rows[1].update(output=EMPTY[:-2], output_tokens=384, finish="limit")
    (first, second), effects = project(samples, rows, TEMPLATE)
    assert first["raw"] == first["admitted"] == []
    assert second["raw"] is None and second["admitted"] is None
    assert [p["rules"][0]["polaridad"] for p in (first, second)] == ["afirma", "niega"]
    assert effects["validation_errors"] == {"json_truncado": 1}


def test_replay_rejects_reordering_missing_rows_and_a_substituted_prompt():
    samples = _turns()
    rows = _responses(samples)
    with pytest.raises(ValueError, match="order"):
        project(samples, rows[::-1], TEMPLATE)
    with pytest.raises(ValueError, match="shorter"):
        project(samples, rows[:1], TEMPLATE)
    rows[0]["input_sha256"] = rows[1]["input_sha256"]
    with pytest.raises(ValueError, match="wrong input"):
        project(samples, rows, TEMPLATE)


def test_capture_hash_and_model_are_verified_before_replay(tmp_path):
    name, other = capture.CANDIDATES
    path = tmp_path / "example.jsonl"
    header = _header(name)
    data = (encoded(header) + "\n" + encoded({"closed": True, "count": 0})).encode("utf-8")
    path.write_bytes(data)
    with pytest.raises(ValueError, match="different engine or model"):
        _read_capture(path, digest(data), other)
    path.write_bytes(data + b"\n")
    with pytest.raises(ValueError, match="capture hash mismatch"):
        _read_capture(path, digest(data), name)


def test_no_scoring_until_both_captures_match_the_complete_input(tmp_path, monkeypatch):
    samples = _turns()
    first, second = capture.CANDIDATES
    seen = []
    monkeypatch.setattr(score, "inputs", lambda _: samples)
    monkeypatch.setattr(score, "_timings", lambda rows: {})
    monkeypatch.setattr(pair_scores, "evaluate", lambda _, p: seen.append(p) or {"rules": {}})

    def save(name, rows):
        header = _header(name)
        data = "".join(
            encoded(r) + "\n" for r in [header, *rows, {"closed": True, "count": len(rows)}]
        ).encode("utf-8")
        (tmp_path / f"{name}.jsonl").write_bytes(data)
        return digest(data)

    rows = _responses(samples)
    checksums = {first: save(first, rows), second: "missing"}
    with pytest.raises(FileNotFoundError):
        score.report(tmp_path, tmp_path, checksums)
    checksums[second] = save(second, rows[:1])
    with pytest.raises(ValueError, match="shorter"):
        score.report(tmp_path, tmp_path, checksums)
    checksums[second] = save(second, rows[::-1])
    with pytest.raises(ValueError, match="order"):
        score.report(tmp_path, tmp_path, checksums)
    assert seen == []
    checksums[second] = save(second, rows)
    score.report(tmp_path, tmp_path, checksums)
    assert len(seen) == 2


def _header(name):
    return {
        "spec": capture.specification(name),
        "start": {"ready": True, "load_ms": 4, "verify_ms": 3, "process_ready_ms": 10},
    }


def test_complete_rows_without_successful_shutdown_are_not_published(tmp_path):
    name = capture.CANDIDATES[0]
    header = _header(name)
    path = tmp_path / "incomplete.jsonl"
    row = {"output": "a\u2028b"}
    data = (encoded(header) + "\n" + encoded(row) + "\n").encode()
    path.write_bytes(data)
    with pytest.raises(ValueError, match="close"):
        _read_capture(path, digest(data), name)
    data += b'{"closed":true,"count":1}\n'
    path.write_bytes(data)
    assert _read_capture(path, digest(data), name)[1] == [row]
    header["start"]["debug"] = "unpublished"
    data = encoded(header).encode() + b"\n" + data.split(b"\n", 1)[1]
    path.write_bytes(data)
    with pytest.raises(ValueError, match="header"):
        _read_capture(path, digest(data), name)


def test_full_object_at_token_limit_is_valid_but_impossible_counts_are_not():
    samples = _turns()
    rows = _responses(samples)
    rows[0].update(finish="limit", output_tokens=384)
    assert project(samples, rows, TEMPLATE)[0][0]["raw"] == []
    rows[0].update(output_tokens=2)
    with pytest.raises(ValueError, match="token limit"):
        project(samples, rows, TEMPLATE)
    for tokens in (0, 385):
        rows[0].update(finish="eog", output_tokens=tokens)
        with pytest.raises(ValueError, match="token count"):
            project(samples, rows, TEMPLATE)
