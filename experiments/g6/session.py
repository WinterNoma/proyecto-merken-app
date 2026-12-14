"""Unmodified R7 host. The recorded action can differ from the one replayed next."""

from collections.abc import Callable
from copy import deepcopy
from dataclasses import dataclass, field, replace
from datetime import date
from time import perf_counter_ns

from experiments.extraccion.alarmas import Alarma, cargar_catalogo
from experiments.extraccion.contrato import FalloExtraccion
from experiments.extraccion.politica import (
    Accion,
    AvisoAyuda,
    ContextoReglas,
    ErrorInferencia,
    Memoria,
    ReglasTurno,
    Resultado,
    SalidaModelo,
    crear_menu,
    registrar_accion,
    resolver_turno,
)

from .bank import encoded
from .free_rules import extract_rules

type Transcript = tuple[tuple[str, Accion], ...]
type Predictor = Callable[[str, str, Transcript], dict]
type Detector = Callable[[str, ContextoReglas], ReglasTurno]


def _empty_profile(memory: Memoria):
    return crear_menu(memory, lambda _: ())


def _memory() -> Memoria:
    return Memoria(fecha_referencia=date(2026, 11, 19))


def labelled(entry: dict) -> Detector:
    payload = encoded({name: entry[name] for name in ("hechos", "intencion")})
    return lambda *_: ReglasTurno(payload)


def as_native_output(response: dict, limit: int) -> SalidaModelo:
    reason = response.get("error")
    finish = response["finish"]
    if reason == "incomplete_output_utf8":
        raise ErrorInferencia(reason, tipo=FalloExtraccion.CODIFICACION)
    if finish == "timeout":
        raise ErrorInferencia("timeout", tipo=FalloExtraccion.TIEMPO)
    if reason or finish not in {"eog", "limit"}:
        raise ErrorInferencia(reason or finish)
    tokens = response["output_tokens"]
    if type(tokens) is not int or not 0 <= tokens <= limit:
        raise ErrorInferencia("invalid token count", tipo=FalloExtraccion.PRESUPUESTO)
    if finish == "limit" and tokens != limit:
        raise ErrorInferencia("inconsistent token limit")
    return SalidaModelo(response["output"], tokens, limite_alcanzado=finish == "limit")


@dataclass
class Trace:
    key: str
    history: Transcript
    detector: Detector
    predict: Predictor | None
    rules: ReglasTurno | None = None
    response: dict | None = None
    before: list[AvisoAyuda] = field(default_factory=list)
    after: list[AvisoAyuda] = field(default_factory=list)
    inference_ns: int = 0
    host_failure: Exception | None = None

    def detect(self, text, context):
        self.rules = self.detector(text, context)
        return self.rules

    def alert(self, notice: AvisoAyuda) -> None:
        target = self.after if self.response is not None else self.before
        target.append(notice)

    def generate(self, text: str, _context, limit: int) -> SalidaModelo | None:
        # R7 catches model exceptions. A broken harness or a missing replay must abort the run.
        try:
            if self.predict is None:
                return None
            start = perf_counter_ns()
            self.response = self.predict(self.key, text, self.history)
            self.inference_ns = perf_counter_ns() - start
            return as_native_output(self.response, limit)
        except ErrorInferencia:
            raise
        except Exception as error:
            self.host_failure = error
            raise


@dataclass(frozen=True)
class Turn:
    result: Resultado
    trace: Trace
    alerts: tuple[Alarma, ...]
    confirmed: tuple
    host_us: float


@dataclass
class Episode:
    memory: Memoria = field(default_factory=_memory)
    history: Transcript = ()

    def step(
        self,
        key: str,
        text: str,
        *,
        detector: Detector = extract_rules,
        predict: Predictor | None = None,
        conditional: bool = False,
        fixed: Accion | None = None,
    ) -> Turn:
        if conditional:
            if fixed is not None or predict is None:
                raise ValueError("conditional use requires its own trajectory and a predictor")
            return self._backup(key, text, detector, predict)
        trace = Trace(key, self.history, detector, predict)
        catalog = cargar_catalogo()
        started = perf_counter_ns()
        result = resolver_turno(
            self.memory,
            text,
            reglas=trace.detect,
            menu=_empty_profile,
            inferir=trace.generate if predict else None,
            mostrar_ayuda=trace.alert,
            catalogo=catalog,
        )
        if trace.host_failure is not None:
            raise trace.host_failure
        recorded = result.accion if fixed is None else fixed
        registrar_accion(self.memory, recorded)
        self.history += ((text, recorded),)
        host_us = (perf_counter_ns() - started - trace.inference_ns) / 1000
        return Turn(
            result,
            trace,
            self.memory.alarmas_del_episodio(),
            self.memory.dialogo.confirmados(),
            host_us,
        )

    def _backup(self, key: str, text: str, detector: Detector, predict: Predictor) -> Turn:
        # Ask the real host which facts survived attribution before requesting more evidence.
        start = perf_counter_ns()
        preview = Episode(deepcopy(self.memory), self.history)
        first = preview.step(key, text, detector=detector)
        evidence = first.result.validacion_reglas.extraccion
        if first.trace.before or first.alerts or evidence.hechos or evidence.intencion:
            self.memory, self.history = preview.memory, preview.history
            return replace(first, host_us=(perf_counter_ns() - start) / 1000)
        detected = first.trace.rules
        if detected is None:
            raise RuntimeError("host skipped rule evaluation")
        extra_us = (perf_counter_ns() - start) / 1000
        turn = self.step(key, text, detector=lambda *_: detected, predict=predict)
        return replace(turn, host_us=turn.host_us + extra_us)


def compare(case: dict, predict: Predictor) -> list[dict[str, Turn]]:
    rules, fixed, own, backup = (Episode() for _ in range(4))
    turns = []
    for number, item in enumerate(case["turns"], 1):
        key = f"{case['id']}.{number}"
        text = item["text"]
        baseline = rules.step(key, text)
        history = baseline.result.accion
        fixed_turn = fixed.step(key, text, predict=predict, fixed=history)
        own_turn = own.step(key, text, predict=predict)
        backup_turn = backup.step(key, text, predict=predict, conditional=True)
        turns.append(
            {"rules": baseline, "fixed": fixed_turn, "own": own_turn, "backup": backup_turn}
        )
    return turns
