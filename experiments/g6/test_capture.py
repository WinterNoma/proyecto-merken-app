import pytest

from experiments.extraccion.contrato import FalloExtraccion
from experiments.extraccion.politica import Accion
from experiments.g6.bank import encoded
from experiments.g6.capture import TraceFile
from experiments.g6.prompts import prompt
from experiments.g6.session import Episode, compare


def output(raw, *, finish="eog", tokens=30, error=None):
    return {"finish": finish, "output_tokens": tokens, "output": raw, "error": error}


EMPTY = encoded({"hechos": [], "intencion": []})


def test_fixed_history_reuses_identical_request_without_feeding_labels(tmp_path):
    trace = TraceFile({"mode": "extract"})
    full = "Tengo cefalea y quiero dejarlo aquí."
    nxt = "El dolor fue gradual."
    case = {"id": "dev", "turns": [{"text": full}, {"text": nxt}]}
    seen = []
    closure = encoded(
        {"hechos": [], "intencion": [{"tipo": "cerrar_resumen", "cita": "quiero dejarlo aquí"}]}
    )

    def send(request):
        seen.append(request["prompt"])
        return {"id": request["id"], **output(closure if request["id"] == "dev.1" else EMPTY)}

    def generate(key, text, history):
        return trace.response(key, prompt("granite", text, history))

    trace.send = send
    path = tmp_path / "history.jsonl"
    with path.open("x", encoding="utf-8") as stream:
        trace.sink = stream
        trace.emit(trace.spec)
        trace.emit({"start": {"binary": "mock"}})
        first, second = compare(case, generate)
    assert first["rules"].result.accion.id == "preguntar_forma_inicio"
    assert first["own"].result.accion.id == "resumen"
    assert first["backup"].trace.response is None
    assert second["fixed"].trace.history == ((full, first["rules"].result.accion),)
    assert second["own"].trace.history == ((full, first["own"].result.accion),)
    assert len(seen) == 3
    assert nxt not in seen[0]
    assert seen[1] != seen[2]
    replay = TraceFile(trace.spec)
    replay.load(path)
    assert replay.response("dev.1", seen[0])["output"] == closure
    with pytest.raises(ValueError, match="incomplete"):
        replay.require_complete()
    with pytest.raises(ValueError, match="missing capture"):
        Episode().step("bad", "nunca", predict=lambda key, text, _: replay.response(key, text))


@pytest.mark.parametrize(
    "row,error",
    [
        (output(EMPTY, finish="limit", tokens=384), None),
        (output(EMPTY[:-1], finish="limit", tokens=384), FalloExtraccion.TRUNCADA),
        (output(EMPTY, error="incomplete_output_utf8"), FalloExtraccion.CODIFICACION),
        (output(EMPTY, tokens=385), FalloExtraccion.PRESUPUESTO),
        (output(EMPTY, finish="timeout"), FalloExtraccion.TIEMPO),
    ],
)
def test_measured_turn_keeps_alert_visible_before_inference(row, error):
    turn = Episode().step("synthetic", "Tengo cefalea y no puedo hablar.", predict=lambda *_: row)
    assert turn.result.validacion_modelo.error == error
    assert turn.result.accion.id == "ayuda"
    assert turn.trace.before[0].alarmas[0].senal == "habla"
    assert turn.alerts == turn.trace.before[0].alarmas


def test_backup_needs_a_gap_and_stops_if_help_is_active():
    calls = []

    def generate(key, *_):
        calls.append(key)
        return output(EMPTY)

    session = Episode()
    for key, text in enumerate(("Un dato pendiente.", "Tengo cefalea y no puedo hablar.", "Ya.")):
        session.step(str(key), text, predict=generate, conditional=True)
    assert calls == ["0"]
    for key, text in enumerate(
        ("Ella tiene náuseas.", "Le duele la cabeza.", "Quiero un resumen.")
    ):
        Episode().step(f"q{key}", text, predict=generate, conditional=True)
    assert calls == ["0", "q0", "q1"]
    with pytest.raises(ValueError, match="own trajectory"):
        session.step("mixed", "Ya.", predict=generate, conditional=True, fixed=Accion("resumen"))


def test_ambiguous_replies_keep_the_actual_question_and_person(tmp_path):
    first = "Le molesta la luz y el episodio se instaló imperceptiblemente"
    fact = dict(
        campo="forma_inicio",
        valor=None,
        polaridad="incierto",
        sujeto="otra_persona",
        atribucion="Le",
        tipo="nuevo",
        cita=first,
    )
    case = {"id": "dev", "turns": [{"text": first}, {"text": "Fui yo"}]}
    trace = TraceFile({"mode": "extract"})

    def generate(key, text, history):
        return trace.response(key, prompt("lfm2", text, history))

    def send(request):
        raw = encoded({"hechos": [fact], "intencion": []}) if request["id"] == "dev.1" else EMPTY
        return {"id": request["id"], **output(raw)}

    trace.send = send
    with (tmp_path / "questions.jsonl").open("x", encoding="utf-8") as stream:
        trace.sink = stream
        opening, next_turn = compare(case, generate)
    assert opening["rules"].result.accion.id == opening["own"].result.accion.id == "aclarar"
    assert opening["rules"].result.accion.campo == "luz"
    assert opening["own"].result.accion.campo == "forma_inicio"
    assert len(trace.rows) == 3
    assert (
        next_turn["fixed"].trace.response["input_sha256"]
        != next_turn["own"].trace.response["input_sha256"]
    )


def test_input_and_origin_cannot_drift_between_capture_and_replay(tmp_path):
    store = tmp_path / "capture.jsonl"
    store.write_text('{"mode":"rules"}\n', encoding="utf-8")
    with pytest.raises(ValueError, match="settings"):
        TraceFile({"mode": "extract"}).load(store)
    original = TraceFile({"mode": "rules"})
    row = {"id": "one", "input_sha256": "abc"}
    original.add(row)
    with pytest.raises(ValueError, match="duplicate"):
        original.add(row)
