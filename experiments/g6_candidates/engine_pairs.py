"""Compare verified CPU and Vulkan captures on the same G6 dialogue turns."""

from experiments.g6 import alerts, bank, score

from . import acquire, vulkan_dialogue

CPU_ENGINES = {"aion": acquire.EXTENDED, "bolt": acquire.FROZEN}


def _check_pair(cpu: dict, gpu: dict) -> None:
    cpu_spec, gpu_spec = cpu["spec"], gpu["spec"]
    for field in ("name", "record_sha256", "grammar", "inputs"):
        if cpu_spec[field] != gpu_spec[field]:
            raise ValueError(f"different paired dialogue {field}")
    if cpu_spec["sources"]["chats.py"] != gpu_spec["sources"]["chats.py"]:
        raise ValueError("different paired dialogue prompt source")
    name = cpu_spec["name"]
    if (
        name not in CPU_ENGINES
        or cpu_spec["engine"] != CPU_ENGINES[name]
        or gpu_spec["engine"] != vulkan_dialogue.ENGINES[name][0]
    ):
        raise ValueError("unexpected paired dialogue engines")


def _responses(rows: list[dict], entries: dict, peer: dict) -> dict:
    # Alignment inserts the parsed raw response into each turn entry.
    arms = score.align(rows, {key: entry.copy() for key, entry in entries.items()}, peer)
    return {arm: bank.index(calls) for arm, calls in arms.items()}


def _normal(row: dict) -> bool:
    return row["finish"] == "eog" and row["error"] is None


def _call_counts(turns: set[str], cpu: dict, gpu: dict) -> dict:
    cpu_calls = turns & cpu.keys()
    gpu_calls = turns & gpu.keys()
    common = cpu_calls & gpu_calls
    same_prompt = [key for key in common if cpu[key]["input_sha256"] == gpu[key]["input_sha256"]]
    same_output = [
        key
        for key in same_prompt
        if _normal(cpu[key]) and _normal(gpu[key]) and cpu[key]["output"] == gpu[key]["output"]
    ]
    return {
        "turns": len(turns),
        "cpu_calls": len(cpu_calls),
        "gpu_calls": len(gpu_calls),
        "common_calls": len(common),
        "same_prompt": len(same_prompt),
        "same_normal_output": len(same_output),
        "same_normal_output_and_token_counts": sum(
            all(cpu[key][field] == gpu[key][field] for field in ("input_tokens", "output_tokens"))
            for key in same_output
        ),
    }


def _visible(trace: alerts.Trace) -> alerts.Alarms:
    return frozenset().union(*trace.before, *trace.after)


def _differences(turns: set[str], arm: str, cpu: dict, gpu: dict) -> dict:
    actions = []
    visible = []
    retained = []
    for key in sorted(turns):
        cpu_row, gpu_row = cpu[key][arm], gpu[key][arm]
        if cpu_row["action"] != gpu_row["action"]:
            actions.append(key)
        cpu_trace, gpu_trace = alerts.Trace.from_row(cpu_row), alerts.Trace.from_row(gpu_row)
        if _visible(cpu_trace) != _visible(gpu_trace):
            visible.append(key)
        if cpu_trace.memory != gpu_trace.memory:
            retained.append(key)
    return {
        "action_differences": actions,
        "visible_alert_differences": visible,
        "retained_alert_differences": retained,
    }


def compare(cpu: tuple[dict, list[dict], dict], gpu: tuple[dict, list[dict], dict]) -> dict:
    """Count logical calls and decision differences by language and trajectory."""
    cpu_header, cpu_rows, cpu_entries = cpu
    gpu_header, gpu_rows, gpu_entries = gpu
    _check_pair(cpu_header, gpu_header)
    cpu_arms = _responses(cpu_rows, cpu_entries, gpu_entries)
    gpu_arms = _responses(gpu_rows, gpu_entries, cpu_entries)
    gpu_fixed = gpu_arms["fixed"]
    for key, cpu_call in cpu_arms["fixed"].items():
        if cpu_call["input_sha256"] != gpu_fixed[key]["input_sha256"]:
            raise ValueError(f"changed fixed prompt: {key}")
    result = {}
    for language, batches in score.COHORTS.items():
        turns = {key for key in cpu_entries if key[0] in batches}
        result[language] = {
            arm: {
                **_call_counts(turns, cpu_calls, gpu_arms[arm]),
                **_differences(turns, arm, cpu_entries, gpu_entries),
            }
            for arm, cpu_calls in cpu_arms.items()
        }
    return result
