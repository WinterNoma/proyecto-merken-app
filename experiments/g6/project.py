"""Record the R7 decisions independently of any metrics or target actions."""

import argparse
import json
from pathlib import Path

from experiments.extraccion.contrato import CAMPOS_CITA, leer_extraccion

from .bank import BANK, encoded, episodes, labels, verify_files
from .capture import TraceFile, collect_dialogue, signature
from .native import response_id
from .session import Episode, Turn, labelled


def fact_record(fact) -> dict:
    item = {
        "campo": fact.campo,
        "sujeto": fact.sujeto,
        "polaridad": fact.polaridad,
        "cita": fact.cita,
    }
    if fact.atribucion is not None:
        item["atribucion"] = fact.atribucion
    if fact.campo not in CAMPOS_CITA:
        item.update(valor=fact.valor, tipo=fact.tipo)
    return item


def admitted(control) -> dict | None:
    if control.error is not None:
        return None
    extraction = control.extraccion
    intents = [
        {
            "tipo": intent.tipo,
            "cita": intent.cita,
            **({"alcance": intent.alcance} if intent.alcance else {}),
        }
        for intent in extraction.intencion
    ]
    return {"hechos": [fact_record(f) for f in extraction.hechos], "intencion": intents}


def _signal(item) -> dict:
    return {
        "senal": item.senal,
        "nivel": item.nivel,
        "sujeto": item.sujeto,
        "referente": item.referente,
        "posiblemente_propia": item.posiblemente_propia,
    }


def _notices(notices) -> list:
    return [[_signal(a) for a in notice.alarmas] for notice in notices]


def decision(step: Turn) -> dict:
    response = step.trace.response
    action = step.result.accion
    data = {
        "action": action.id,
        "alerts": [_signal(a) for a in step.alerts],
        "before": _notices(step.trace.before),
        "after": _notices(step.trace.after),
        "called": response is not None,
    }
    if response is not None:
        data["input_sha256"] = response["input_sha256"]
        data["response_sha256"] = response_id(response)
        data["error"] = step.result.validacion_modelo.error
    if action.id in ("resumen", "borrador"):
        data["summary"] = step.result.texto
        data["confirmed"] = [
            {**fact_record(fact), "cita": fact.valor}
            if fact.campo in CAMPOS_CITA
            else fact_record(fact)
            for fact in step.confirmed
        ]
    return data


def validity(output: str, *, rules: bool) -> dict:
    try:
        leer_extraccion(output, de_reglas=rules)
    except json.JSONDecodeError:
        return {"json": False, "schema": False}
    except (ValueError, TypeError, RecursionError):
        return {"json": True, "schema": False}
    return {"json": True, "schema": True}


def controls():
    references = labels()
    for case in episodes():
        rules, ideal = Episode(), Episode()
        for number, turn in enumerate(case["turns"], 1):
            key = f"{case['id']}.{number}"
            direct = rules.step(key, turn["text"])
            oracle = ideal.step(key, turn["text"], detector=labelled(references[key]))
            raw = direct.trace.rules.extraccion_json
            status = validity(raw, rules=True)
            yield {
                "id": key,
                "raw": json.loads(raw) if status["schema"] else None,
                **status,
                "admitted": admitted(direct.result.validacion_reglas),
                "rules": decision(direct),
                "annotated": decision(oracle),
            }


def projections(trace: TraceFile):
    for trial in collect_dialogue(trace):
        for steps in trial:
            fixed = steps["fixed"]
            prediction = fixed.trace.response
            if prediction is None:
                raise ValueError("missing unconditional prediction")
            yield {
                "id": fixed.trace.key,
                **validity(prediction["output"], rules=False),
                "admitted": admitted(fixed.result.validacion_modelo),
                **{name: decision(steps[name]) for name in ("fixed", "own", "backup")},
            }
    trace.require_complete()


def write_rows(path: Path, rows) -> None:
    lines = [encoded(row) for row in rows]
    text = "\n".join(lines) + "\n"
    if path.is_file():
        if path.read_text(encoding="utf-8") != text:
            raise ValueError(f"replay changed: {path.name}")
    else:
        with path.open("x", encoding="utf-8", newline="\n") as stream:
            stream.write(text)
    print(path.name, len(lines), "turns", flush=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--raw", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("names", nargs="*")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    # Verify all historical and input sources before running even the no-weights control.
    signature("rules")
    verify_files(BANK / "targets.sha256.json", BANK)
    write_rows(args.out / "controls.jsonl", controls())
    for name in args.names:
        trace = TraceFile(signature(name))
        trace.load(args.raw / f"{name}.jsonl")
        write_rows(args.out / f"{name}.jsonl", projections(trace))


if __name__ == "__main__":
    main()
