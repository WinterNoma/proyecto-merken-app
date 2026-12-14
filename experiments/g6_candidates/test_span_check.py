from contextlib import contextmanager

import pytest

from experiments.g6 import bank

from . import span_check


def test_detected_spans_alone_select_scope_words_before_annotations(tmp_path, monkeypatch):
    opened = []
    frozen = span_check._frozen

    def observed(name, checksum):
        opened.append(name)
        return frozen(name, checksum)

    @contextmanager
    def classifier(config, storage):
        assert config["terms"] is None
        assert storage == tmp_path

        def predict(request):
            if config["name"] == "gliner":
                assert "spans" not in request
                intervals = {
                    "Z01": [(0, 8)],
                    "Z07": [(13, 17)],
                    "Z08": [(0, 2), (28, 44), (44, 45)],
                    "Z09": [(22, 34)],
                }
                return {"answers": intervals.get(request["id"], [])}
            first_words = {"Z01": [(0, 2)], "Z08": [(28, 36)]}
            assert request["spans"] == first_words.get(request["id"], [])
            return {"answers": ["outside_scope"] * len(request["spans"])}

        yield {}, predict

    def capture(name, result):
        path = tmp_path / name
        path.write_bytes(bank.encoded(result).encode("utf8"))
        return path, bank.file_digest(path)

    monkeypatch.setattr(span_check, "_frozen", observed)
    monkeypatch.setattr(span_check.acquire, "_classifier", classifier)
    detections = capture("spans", span_check.infer(tmp_path))
    predictions = span_check.infer(tmp_path, detections)
    valid = capture("scope", predictions)
    predictions["spec"]["upstream_sha256"] = "0" * 64
    with pytest.raises(ValueError, match="configuration"):
        span_check.evaluate(detections, capture("wrong", predictions))
    with pytest.raises(ValueError, match="hash mismatch"):
        span_check.evaluate((detections[0], "0" * 64), valid)
    assert set(opened) == {"inputs.jsonl"}
    report = span_check.evaluate(detections, valid)
    assert opened[-1] == "targets.jsonl"
    assert report["spans_and_scope"]["exact"] == 5
    for task in ("spans", "spans_and_scope"):
        assert report[task]["fn"] == 29 and report[task]["fp"] == 5
    assert report["scope_on_exact_spans"] == {"correct": 1, "detected": 1}
    assert report["unclassifiable"] == 4
    assert report["confusion"]["outside_scope"]["missing"] == 9


def test_exact_boundary_and_scope_are_both_required_even_at_the_same_start():
    targets = {
        "x": {
            "mentions": [
                {"start": 0, "end": 8, "scope": "outside_scope"},
                {"start": 11, "end": 19, "scope": "negation_scope"},
                {"start": 22, "end": 30, "scope": "uncertainty_scope"},
            ]
        }
    }
    positions = {"x": [[0, 4], [11, 19], [22, 30]]}
    labels = {"x": ["outside_scope", "outside_scope", "uncertainty_scope"]}
    result = span_check._summarize(positions, labels, targets)
    assert result["spans"]["tp"] == 2
    assert result["scope_on_exact_spans"] == {"correct": 1, "detected": 2}
    assert result["spans_and_scope"]["fp"] == result["spans_and_scope"]["fn"] == 2
    assert result["confusion"]["outside_scope"]["missing"] == 1
    assert result["confusion"]["negation_scope"]["outside_scope"] == 1
    with pytest.raises(ValueError, match="overlapping"):
        span_check._check("gliner", {"x": {"text": "a b c"}}, {"x": [[0, 3], [2, 5]]})
