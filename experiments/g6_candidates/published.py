"""Verify supplemental G6 results from the files in Git, without models or the old host."""

import csv
from pathlib import Path

from experiments.g6 import bank
from experiments.g6_hf import capture, intake, pair_scores, score

from . import (
    acquire,
    cpu_library,
    dialogue,
    dialogue_score,
    engine_pairs,
    intake_probe,
    intake_study,
    intent_backup,
    intent_scores,
    isolated_activity,
    protocol,
    replay_gpu,
    report,
    rho_check,
    span_check,
    vulkan_activity,
    vulkan_dialogue_score,
    vulkan_score,
)

RESULTS = protocol.ROOT / "results"
EXTERNAL = Path(capture.__file__).parent / "results"
MANIFEST = protocol.ROOT / "published.sha256.json"
PUBLISHED = "4047efad2ba94e7ea2024b32233a2ae0e106cb79b88cd0a57039621c3a520886"


def _json(path: Path) -> dict:
    return bank.decode(path.read_text(encoding="utf8"))


def _same(actual: dict, expected: dict, label: str) -> None:
    if bank.encoded(actual) != bank.encoded(expected):
        raise ValueError(f"different published metrics: {label}")


def _receipt(path: Path, name: str, digest: str) -> None:
    with path.open(encoding="utf8", newline="") as stream:
        events = [row["event"] for row in csv.DictReader(stream, strict=True)]
    if events[-2:] != [f"{name} {digest}", "exit 0"]:
        raise ValueError(f"capture receipt differs: {path.name}")


def _intent_controls() -> None:
    rules = intent_backup.baseline()
    silent = {key: [False] * len(intent_scores.INTENT_TYPES) for key in rules}
    actual = {
        "always_empty": intent_scores.evaluate(silent),
        "free_rules": {
            **intent_scores.evaluate(rules),
            "source_manifest_sha256": intent_scores.RULE_MANIFESTS,
        },
    }
    _same(actual, _json(RESULTS / "intents/controls.json"), "intent controls")


def _intent(label: str) -> None:
    native = label == "laya-native"
    name = "laya-gguf" if native else label
    engine = acquire.NATIVE if native else acquire.CPU
    raw = RESULTS / "intents/raw" / f"{label}.jsonl"
    expected = _json(RESULTS / "intents" / f"{label}.json")
    digest = bank.file_digest(raw)
    _receipt(RESULTS / "cpu" / f"{label}.csv", name, digest)
    _same(report.report(name, engine, None, raw, digest), expected, label)
    backup = _json(RESULTS / "intents/backup" / f"{label}.json")
    _same(intent_backup.evaluate(name, engine, raw, digest), backup, f"fallback {label}")


def _dialogue(name: str) -> tuple[dict, list[dict], dict]:
    folder = RESULTS / "dialogue"
    raw = folder / "raw" / f"{name}.jsonl"
    projection = folder / "decisions" / f"{name}.jsonl"
    expected = _json(folder / "metrics" / f"{name}.json")
    engine = expected["spec"]["engine"]
    digest = bank.file_digest(raw)
    if name.startswith("vulkan-"):
        candidate = name.removeprefix("vulkan-")
        header, rows = vulkan_dialogue_score.read_portable(candidate, raw, digest)
        engine = acquire.EXTENDED
        digest = expected["capture_sha256"]
        identity = {
            "workload": "parallel-quality",
            "capture_sha256": digest,
            "portable_sha256": bank.file_digest(raw),
            "projection_sha256": bank.file_digest(projection),
            "activity": expected["activity"],
        }
    else:
        candidate = name
        identity = {"capture_sha256": digest, "projection_sha256": bank.file_digest(projection)}
        header, rows = dialogue.read_capture(raw, digest, name, engine)
    _receipt(RESULTS / "cpu" / f"dialogue-{name}.csv", candidate, digest)
    entries = bank.index(bank.read_lines(projection))
    actual = {
        **header,
        **identity,
        "controls_sha256": dialogue_score.CONTROL_SHA256,
        "summary_audit_sha256": dialogue_score.AUDIT_SHA256,
        "targets_sha256": dialogue_score.MANIFESTS["targets"],
        **dialogue_score._metrics(candidate, engine, rows, entries),
    }
    _same(actual, expected, name)
    return header, rows, entries


def _probe() -> None:
    folder = RESULTS / "novel"
    spans = folder / "detections.json"
    classes = folder / "classes.json"
    actual = span_check.evaluate(
        (spans, bank.file_digest(spans)), (classes, bank.file_digest(classes))
    )
    _same(actual, _json(folder / "report.json"), "novel spans")


def _confirmed(name: str, data: dict, rules: dict) -> None:
    result = _json(RESULTS / "confirmed" / f"{name}.json")
    if (
        result["name"] != name
        or result["engine"] != data["spec"].get("engine", acquire.FROZEN)
        or result["reference_day"] != score.REFERENCE_DAY.isoformat()
        or result["sources_sha256"] != intent_scores.RULE_MANIFESTS["sources.json"]
        or result["inputs_sha256"] != capture.INPUT_SHA256
        or result["targets_sha256"] != pair_scores.FROZEN_SHA256[pair_scores.LABELS]
        or result["capture_sha256"] != data["capture_sha256"]
        or result["capture_spec_sha256"] != bank.digest(bank.encoded(data["spec"]).encode("utf8"))
        or result["rules"] != rules
    ):
        raise ValueError(f"unlinked dialogue memory: {name}")


def _examples(name: str) -> None:
    data = _json(RESULTS / "examples" / f"{name}.json")
    base = _json(RESULTS / "contrast" / f"{name}.json")
    spec = base["spec"]
    if (
        data["model"] != name
        or data["historical_sha256"] != base["capture_sha256"]
        or data["inputs_sha256"] != capture.INPUT_SHA256
        or data["engine"] != spec["engine"]
        or data["engine_sha256"] != spec["binary"]
        or data["model_record_sha256"] != spec["record_sha256"]
        or data["positions"] != list(range(1, 81, 10))
    ):
        raise ValueError(f"unlinked demonstration probe: {name}")
    _receipt(RESULTS / "cpu" / f"examples-{name}.csv", name, data["capture_sha256"])


def _intake_receipts() -> int:
    observed = _json(RESULTS / "intake-check.json")
    heads = observed.pop("models")
    _same(
        observed,
        {
            "input_bank_sha256": intake.FROZEN_SHA256[intake.INPUTS],
            "inputs_sha256": intake_probe.INPUT_SHA256,
            "annotations_sha256": intake_study.TARGETS,
            "sources_sha256": intent_scores.RULE_MANIFESTS["sources.json"],
            "reference_day": score.REFERENCE_DAY.isoformat(),
        },
        "intake sources",
    )
    if set(heads) != set(intake_probe.NAMES):
        raise ValueError("incomplete intake models")
    receipts = (RESULTS / "intake-receipts.txt").read_text(encoding="ascii").splitlines()
    if receipts != [f"{name} {heads[name]['capture_sha256']}" for name in intake_probe.NAMES]:
        raise ValueError("intake capture receipt differs")
    controls = {}
    for name, data in heads.items():
        _same(intake_probe._spec(name, intake_probe._model(name)), data["spec"], name)
        _intake_activity(data)
        for scope, sizes in (("unanimous", (83, 60)), ("resolved", (84, 64))):
            for field, n in zip(("edad_anos", "cefalea"), sizes, strict=True):
                arms = data[scope][field]
                for arm in ("raw", "admitted", "combined_memory", "rules", "rules_memory"):
                    if arms[arm]["cases"] != n:
                        raise ValueError("intake denominator differs")
                for arm in ("rules", "rules_memory"):
                    key = (scope, field, arm)
                    _same(arms[arm], controls.setdefault(key, arms[arm]), "intake rules")
    return len(heads)


def _intake_activity(data: dict) -> None:
    activity = data["activity"]
    _, start, end = vulkan_activity._execution(data["execution"])
    if (
        not vulkan_activity._valid_digest(data["capture_sha256"])
        or not vulkan_activity._valid_digest(activity["monitor_rows_sha256"])
        or not start < vulkan_activity._utc(activity["last_response_utc"]) <= end
        or data["time"]["attempts"] != intake_probe.SIZE
        or sum(data["time"]["finish"].values()) != intake_probe.SIZE
        or activity["positive_compute_samples"] <= 0
    ):
        raise ValueError("invalid external intake receipt")


def _isolated() -> None:
    folder = RESULTS / "vulkan/isolated-pair"
    measured = isolated_activity.report(folder, folder, verify_startup=False)
    _same(measured, _json(folder / "report.json"), "isolated cpu/vulkan")
    variant = folder.parent / "library-control"
    control = cpu_library.report(variant, variant, folder, verify_startup=False)
    _same(control, _json(variant / "report.json"), "CPU library control")


def _external_receipts() -> int:
    path = EXTERNAL / "contrast.json"
    contrast = _json(path)
    primary = contrast["models"]
    retention = _json(EXTERNAL / "retention.json")
    if (
        retention["contrast_sha256"] != bank.file_digest(path)
        or set(retention["models"]) != set(capture.CANDIDATES)
        or set(primary) != set(capture.CANDIDATES)
        or contrast["reference_day"] != score.REFERENCE_DAY.isoformat()
        or contrast["sources_sha256"] != intent_scores.RULE_MANIFESTS["sources.json"]
    ):
        raise ValueError("unexpected contrast controls")
    reference = _json(RESULTS / "confirmed" / f"{capture.CANDIDATES[0]}.json")["rules"]
    for name, result in primary.items():
        _receipt(EXTERNAL / f"{name}.cpu.csv", name, result["capture_sha256"])
        _same(capture.specification(name), result["spec"], name)
        _confirmed(name, result, reference)
    other = (*protocol.GENERATIVE, "gliner", "scope")
    for name in other:
        data = _json(RESULTS / "contrast" / f"{name}.json")
        _receipt(RESULTS / "cpu" / f"{name}.csv", name, data["capture_sha256"])
        spec = (
            vulkan_score.recorded_spec(name, data["capture_sha256"])
            if name in protocol.ORIGINALS
            else acquire.settings(name, data["spec"]["engine"])
        )
        _same(spec, data["spec"], name)
        if data["targets_sha256"] != pair_scores.FROZEN_SHA256[pair_scores.LABELS]:
            raise ValueError(f"different contrast annotations: {name}")
        if name in protocol.CHAT or name in protocol.ORIGINALS:
            _confirmed(name, data, reference)
    for name in ("lfm25", "lfm3"):
        _examples(name)
    return len(primary) + len(other) + 2


def verify() -> None:
    protocol.verify_manifest(MANIFEST, PUBLISHED, base=protocol.ROOT.parent)
    _intent_controls()
    intents = (*protocol.DECISIONS, "laya-native")
    for label in intents:
        _intent(label)
    replay_gpu.verify()
    dialogues = (*protocol.CHAT, "vulkan-aion", "vulkan-bolt")
    trials = {name: _dialogue(name) for name in dialogues}
    for name in ("aion", "bolt"):
        paired = engine_pairs.compare(trials[name], trials[f"vulkan-{name}"])
        print(name, bank.encoded(paired))
    _isolated()
    _probe()
    rho_check.replay(RESULTS / "intents/rho-check.json")
    external = _external_receipts() + _intake_receipts()
    print(
        f"Recomputed metrics for {len(intents)} intent runs, two archived controls, "
        f"{len(dialogues)} dialogue projections, four isolated timings, two CPU library "
        "controls, one span probe and the Rho1 stability check."
    )
    print(
        f"Checked {external} external capture records. External scores and host decisions "
        "were not regenerated."
    )


if __name__ == "__main__":
    verify()
