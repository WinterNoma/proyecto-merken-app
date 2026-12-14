from datetime import UTC, datetime, timedelta

import pytest

from experiments.g6 import bank

from . import dialogue, vulkan_dialogue, vulkan_dialogue_score


def _record(name, key, spec):
    return {
        "id": key,
        "input_sha256": bank.digest(f"{name}/{key}".encode()),
        "spec_sha256": dialogue._spec_digest(spec),
        "output": '{"hechos":[],"intencion":[]}',
        "error": None,
        "finish": "eog",
        "input_tokens": 600,
        "output_tokens": 21,
        "first_sample_ms": 5,
        "last_sample_ms": 10,
        "ttft_ms": 5,
        "last_token_ms": 10,
        "elapsed_ms": 12,
        "wall_ms": 13,
        "peak_rss_bytes": 1234,
        "peak_rss_reason": None,
    }


def _trial(name, raw):
    prefix = "selected Vulkan0: " if name == "aion" else "G6 Vulkan0 "
    spec = vulkan_dialogue.specification(name)
    start = datetime(2026, 12, 14, 12, 0, tzinfo=UTC)
    header = {
        "spec": spec,
        "start": {
            "ready": True,
            "grammar_sha256": spec["grammar"],
            "load_ms": 20,
            "verify_ms": 40,
            "process_ready_ms": 65,
        },
        "execution": {
            "pid": 23,
            "layers": 4,
            "log": (
                f"{prefix}{vulkan_dialogue.TARGET}\n"
                "offloaded 4/4 layers to GPU\nVulkan0 model buffer size = 7.0 MiB\n"
            ),
            "started_utc": start.isoformat(),
        },
    }
    rows = []
    events = ["utc,event", f"{start.isoformat()},{name} ready"]
    for i, case in enumerate(dialogue._episodes(), 1):
        rows.extend(_record(name, key, spec) for key in dialogue._turn_ids([case]))
        stamp = (start + timedelta(seconds=i)).isoformat()
        events.append(f"{stamp},{name} {i} / 104 episodes {len(rows)} calls")
    events.extend(["end,digest", "end,exit 0"])
    raw.with_suffix(".cpu.csv").write_text("\n".join(events) + "\n", encoding="utf8")
    return [header, *rows, {"closed": True, "count": len(rows)}]


def _save(path, records):
    data = "".join(bank.encoded(r) + "\n" for r in records).encode()
    path.write_bytes(data)
    return bank.digest(data)


@pytest.mark.parametrize("name", ["aion", "bolt"])
def test_links_complete_dialogue_to_final_receipt_and_exports_portable_calls(
    name, tmp_path, monkeypatch
):
    raw = tmp_path / "fixture.jsonl"
    records = _trial(name, raw)
    sha = _save(raw, records)

    def verify(candidate, digest, evidence, events, monitor, *, expected_items):
        assert expected_items == 104 and candidate == name and digest == sha
        assert evidence["pid"] == 23 and evidence["finished_utc"] == "2026-12-14T12:01:44+00:00"
        assert monitor == tmp_path
        return {
            "events_sha256": bank.file_digest(events),
            "recorded_dialogue_calls": 142,
            "final_progress_utc": evidence["finished_utc"],
        }

    monkeypatch.setattr(vulkan_dialogue_score.vulkan_activity, "verify", verify)
    header, rows, activity = vulkan_dialogue_score.checked(name, raw, sha, tmp_path)
    assert activity["finish_source"] == "last_episode_receipt_upper_bound"
    assert "execution" not in header
    copy = tmp_path / "copy.jsonl"
    portable = vulkan_dialogue_score._write(copy, [header, *rows, records[-1]])
    assert vulkan_dialogue_score.read_portable(name, copy, portable) == (header, rows)


@pytest.mark.parametrize("field", ["output", "error", "peak_rss_reason"])
def test_local_paths_are_rejected_before_creating_portable_files(tmp_path, field):
    path = tmp_path / "portable.jsonl"
    record = _record("aion", "S01.1", vulkan_dialogue.specification("aion"))
    record[field] = r"synthetic local log at Z:\synthetic\example.bin"
    with pytest.raises(ValueError, match="local path"):
        vulkan_dialogue_score._write(path, [record])
    assert not path.exists()


def test_scoring_does_not_insert_raw_predictions_into_the_exported_decisions(tmp_path, monkeypatch):
    records = [{"id": "S01.1", "schema": True}]
    monkeypatch.setattr(vulkan_dialogue_score, "checked", lambda *_: ({}, [], {}))
    monkeypatch.setattr(dialogue, "replay_records", lambda *_: iter(records))

    def populate_raw(_name, _engine, _rows, index):
        index["S01.1"]["raw"] = {"hechos": []}
        return {}

    monkeypatch.setattr(vulkan_dialogue_score.dialogue_score, "_metrics", populate_raw)
    vulkan_dialogue_score.evaluate("bolt", tmp_path, "0" * 64, tmp_path, tmp_path)
    exported = list(bank.read_lines(tmp_path / "decisions/vulkan-bolt.jsonl"))
    assert exported == [{"id": "S01.1", "schema": True}]


def test_bad_sampling_and_wrong_layer_receipts_fail_before_host(tmp_path):
    raw = tmp_path / "fixture.jsonl"
    records = _trial("bolt", raw)

    def reject(reason):
        digest = _save(raw, records)
        with pytest.raises(ValueError, match=reason):
            vulkan_dialogue_score.checked("bolt", raw, digest, tmp_path)

    records[1]["last_sample_ms"] = 14
    reject("sample times")
    records[1]["last_sample_ms"] = 10
    records[0]["execution"]["layers"] = 1
    reject("layer count")
    records[0]["execution"]["layers"] = 4
    records[3].pop("first_sample_ms")
    reject("sampling fields")


def test_wrong_intermediate_call_count_or_impossible_elapsed_time_stops_replay(tmp_path):
    raw = tmp_path / "fixture.jsonl"
    records = _trial("aion", raw)
    records[1]["wall_ms"] = 1500
    with pytest.raises(ValueError, match="progress differs"):
        vulkan_dialogue_score.checked("aion", raw, _save(raw, records), tmp_path)

    records[1]["wall_ms"] = 13
    events = raw.with_suffix(".cpu.csv")
    lines = events.read_text(encoding="utf8").splitlines()
    lines[2] = lines[2].split("episodes")[0] + "episodes 0 calls"
    events.write_text("\n".join(lines) + "\n", encoding="utf8")
    with pytest.raises(ValueError, match="progress differs"):
        vulkan_dialogue_score.checked("aion", raw, _save(raw, records), tmp_path)
