import pytest

from experiments.g6 import bank

from . import published


def test_release_pin_blocks_changed_or_truncated_public_evidence(tmp_path, monkeypatch):
    manifest = tmp_path / "published.json"
    receipt = tmp_path / "counters.csv"
    receipt.write_text("sample,cpu\n1,12\n", encoding="utf8")
    manifest.write_text(bank.encoded({receipt.name: bank.file_digest(receipt)}), encoding="utf8")
    monkeypatch.setattr(published, "MANIFEST", manifest)
    monkeypatch.setattr(published, "PUBLISHED", bank.file_digest(manifest))
    monkeypatch.setattr(published.protocol, "ROOT", tmp_path / "module")
    monkeypatch.setattr(
        published, "_intent_controls", lambda: pytest.fail("read before verification")
    )
    receipt.write_text("sample,cpu\n1,73\n", encoding="utf8")
    with pytest.raises(ValueError, match="file mismatch"):
        published.verify()
    manifest.write_text(bank.encoded({receipt.name: bank.file_digest(receipt)}), encoding="utf8")
    with pytest.raises(ValueError, match="unexpected frozen manifest"):
        published.verify()


def test_process_must_bind_the_expected_model_and_digest_before_normal_exit(tmp_path):
    path = tmp_path / "events.csv"
    digest = "a" * 64
    for row in (f"uno {digest}\nexit 0", "tde incorrect\nexit 0", f"tde {digest}\nexit 1"):
        path.write_text(f"event\n{row}\n", encoding="utf8")
        with pytest.raises(ValueError, match="capture receipt"):
            published._receipt(path, "tde", digest)
    path.write_text(f"event\ntde ready\ntde {digest}\nexit 0\n", encoding="utf8")
    published._receipt(path, "tde", digest)


def test_intake_receipts_link_the_common_turn_counts_and_rule_baselines(monkeypatch):
    receipt = published._json(published.RESULTS / "intake-check.json")
    monkeypatch.setattr(published, "_json", lambda _: {**receipt})
    fields = receipt["models"]["bolt"]["resolved"]["cefalea"]
    assert published._intake_receipts() == 2
    first, second = receipt["models"].values()
    original = first["capture_sha256"], second["capture_sha256"]
    second["capture_sha256"], first["capture_sha256"] = original
    with pytest.raises(ValueError, match="intake capture receipt"):
        published._intake_receipts()
    first["capture_sha256"], second["capture_sha256"] = original
    fields["admitted"]["cases"] -= 1
    with pytest.raises(ValueError, match="denominator"):
        published._intake_receipts()
    fields["admitted"]["cases"] += 1
    fields["rules_memory"]["exact"] -= 1
    with pytest.raises(ValueError, match="intake rules"):
        published._intake_receipts()


def test_external_intake_requires_activity_during_the_measured_window():
    content = published._json(published.RESULTS / "intake-check.json")
    receipt = content["models"]["bolt"]
    receipt["activity"]["last_response_utc"] = receipt["execution"]["started_utc"]
    with pytest.raises(ValueError, match="invalid external intake"):
        published._intake_activity(receipt)
