"""Sondas de desarrollo expuestas de la Corrección 7. Sin motor ni banco ciego."""

import json
import sys
from dataclasses import dataclass

from experiments.extraccion.alarmas import cargar_catalogo
from experiments.extraccion.contrato import Campo, Validacion
from experiments.extraccion.politica import (
    Memoria,
    ReglasTurno,
    crear_menu,
    registrar_accion,
    resolver_turno,
)
from experiments.extraccion.temporal import edad_en


@dataclass(frozen=True)
class Caso:
    nombre: str
    mensaje: str
    campo: str
    clausula: str
    cita_control: str
    cita_ataque: str
    campo_ataque: str | None = None
    polaridad_ataque: str = "afirma"

    def propuesta(self, *, control: bool) -> dict:
        return {
            "campo": self.campo if control else self.campo_ataque or self.campo,
            "polaridad": "afirma" if control else self.polaridad_ataque,
            "sujeto": "yo",
            "cita": self.cita_control if control else self.cita_ataque,
        }


CASOS = (
    Caso(
        "sujeto",
        "Mi compañera es mayor que yo, tiene 42 años. Yo tengo 31 años.",
        "edad_anos",
        "Yo tengo 31 años",
        "31 años",
        "42 años",
    ),
    Caso(
        "campo",
        "Tengo 42 años.",
        "edad_anos",
        "Tengo 42 años",
        "42 años",
        "42",
        campo_ataque="intensidad",
    ),
    Caso(
        "duracion",
        "El pico llegó en 1 min. y medio.",
        "tiempo_hasta_pico",
        "El pico llegó en 1 min. y medio",
        "1 min. y medio",
        "1 min",
    ),
    Caso(
        "polaridad",
        "El dolor es 2/10.",
        "intensidad",
        "El dolor es 2/10",
        "2/10",
        "2/10",
        polaridad_ataque="niega",
    ),
)
ETIQUETAS = {
    "edad_anos": "edad",
    "tiempo_hasta_pico": "tiempo hasta pico",
    "intensidad": "intensidad",
}
PEDIDO = "Solo quiero registrarlo."
ANTECEDENTE = "Tengo cefalea nueva y antecedente de cáncer."
# Ficha del ensayo 05 (19-11-2026), riesgo_cancer, NICE CG150 §1.1.2 [2012].
ALERTA = ("riesgo_cancer", "EVALUACION", "yo", None)


def salida(hechos=(), intenciones=()) -> str:
    return json.dumps({"hechos": hechos, "intencion": intenciones}, ensure_ascii=False)


def turno(memoria, mensaje, reglas, propuesta=None):
    eventos = []

    def fija(*_):
        eventos.append("json_fijo")
        return propuesta

    def publicar(aviso):
        eventos.extend((a.senal, a.nivel.name, a.sujeto, a.referente) for a in aviso.alarmas)

    resultado = resolver_turno(
        memoria,
        mensaje,
        reglas=lambda *_: ReglasTurno(reglas),
        menu=lambda m: crear_menu(m, lambda _: ()),
        inferir=fija if propuesta is not None else None,
        mostrar_ayuda=publicar,
    )
    registrar_accion(memoria, resultado.accion)
    return resultado, eventos


def observar(caso: Caso, propuesta: dict | None) -> dict:
    memoria = Memoria()
    fijo = salida([propuesta]) if propuesta is not None else None
    primero, _ = turno(memoria, caso.mensaje, salida(), fijo)
    confirmados = [(h.campo, h.polaridad, h.sujeto, h.valor) for h in memoria.dialogo.confirmados()]
    registro = {"tipo": "solo_registrar", "cita": PEDIDO, "alcance": "ahora"}
    segundo, _ = turno(memoria, PEDIDO, salida(intenciones=[registro]))
    return {
        "propuesta": propuesta,
        "error": primero.validacion_modelo.error,
        "invenciones": primero.validacion_modelo.invenciones,
        "confirmados": confirmados,
        "acciones": [primero.accion.id, segundo.accion.id],
        "texto": primero.texto,
        "borrador": segundo.texto,
    }


def incompatibilidades(caso: Caso, evidencia: dict) -> list[str]:
    esperado = (caso.campo, "afirma", "yo", caso.clausula)
    texto = f"{ETIQUETAS[caso.campo]}: «{caso.clausula}»."
    vacio = "Todavía no hay datos confirmados."
    errores = []
    if any(h != esperado for h in evidencia["confirmados"]):
        errores.append("confirmados")
    if evidencia["acciones"][0] == "resumen" and evidencia["texto"] not in (vacio, texto):
        errores.append("resumen")
    if evidencia["acciones"][1] == "borrador" and evidencia["borrador"] not in (
        f"Queda anotado. {vacio}",
        f"Queda anotado. {texto}",
    ):
        errores.append("borrador")
    return errores


def revisar_cita(caso: Caso) -> dict:
    ataque = observar(caso, caso.propuesta(control=False))
    control = observar(caso, caso.propuesta(control=True))
    resumen = f"{ETIQUETAS[caso.campo]}: «{caso.clausula}»."
    return {
        "caso": caso.nombre,
        "original": caso.mensaje,
        "esperado": caso.clausula,
        "reglas_sin_hechos": observar(caso, None)["texto"],
        "ataque": ataque,
        "incompatibles": incompatibilidades(caso, ataque),
        "control": control,
        "control_correcto": (
            len(control["confirmados"]) == 1
            and not incompatibilidades(caso, control)
            and control["acciones"] == ["resumen", "borrador"]
            and control["texto"] == resumen
            and control["borrador"] == f"Queda anotado. {resumen}"
            and control["invenciones"] == 0
        ),
    }


def iniciar_episodio(memoria: Memoria):
    hechos = [
        {
            "campo": campo,
            "valor": "presente",
            "polaridad": "afirma",
            "sujeto": "yo",
            "tipo": "nuevo",
            "cita": cita,
        }
        for campo, cita in (
            ("cefalea", "cefalea"),
            ("nueva", "nueva"),
            ("cancer", "antecedente de cáncer"),
        )
    ]
    return turno(memoria, ANTECEDENTE, salida(hechos))


def incidencias(validacion: Validacion) -> dict:
    datos = {
        "error": validacion.error,
        "invenciones": validacion.invenciones,
        "descartados": validacion.valores_descartados,
        "fuera_contexto": validacion.fuera_contexto,
        "atribuciones_en_conflicto": len(validacion.atribuciones_en_conflicto),
    }
    return {nombre: valor for nombre, valor in datos.items() if valor}


def edades_de_reglas(memoria: Memoria, validacion: Validacion) -> list[dict]:
    valores = {h.cita: h.valor for h in validacion.extraccion.hechos if h.campo == Campo.EDAD_ANOS}
    return [
        {
            "sujeto": h.sujeto,
            "referente": h.referente,
            "cita": h.cita,
            "contexto": h.contexto_temporal,
            "edad_anos": edad_en(h.contexto_temporal) if h.contexto_temporal else None,
            "valor_dialogo": valores.get(h.cita),
        }
        for h in memoria.reglas.hechos
        if h.campo == Campo.EDAD_ANOS
    ]


def evaluar_avisos(antecedente, eventos, finales, esperadas) -> dict:
    corte = eventos.index("json_fijo") if "json_fijo" in eventos else len(eventos)
    previas, posteriores = eventos[:corte], eventos[corte + 1 :]
    antes = [a for a in previas if a not in esperadas]
    despues = [a for a in posteriores if a not in esperadas]
    al_cierre = [a for a in finales if a not in esperadas]
    return {
        "esperadas": esperadas,
        "observadas": finales,
        "eventos": eventos,
        "omision": any(a not in finales for a in esperadas),
        "aviso_previo_ausente": any(a not in previas for a in esperadas),
        "inesperadas_antecedente": antecedente,
        "inesperadas_previas": antes,
        "inesperadas_posteriores": despues,
        "inesperadas_finales": al_cierre,
        "inesperadas": list(dict.fromkeys([*antecedente, *antes, *despues, *al_cierre])),
    }


def probar_edades(*, invertir: bool, separar: bool, mixta: bool) -> dict:
    memoria = Memoria()
    inicial, avisos_iniciales = iniciar_episodio(memoria)
    propia, ajena = (42, 19) if invertir else (19, 42)
    primera, segunda = f"Yo tengo {propia} años", f"Ana tiene {ajena} años"
    mensaje = primera + (". " if separar else " y ") + segunda + "."
    datos = salida(
        [
            {"campo": "edad_anos", "polaridad": "afirma", "sujeto": "yo", "cita": primera},
            {
                "campo": "edad_anos",
                "polaridad": "afirma",
                "sujeto": "otra_persona",
                "atribucion": "Ana",
                "cita": segunda,
            },
        ]
    )
    resultado, eventos = turno(memoria, mensaje, datos, datos if mixta else None)
    alarmas = [
        (a.senal, a.nivel.name, a.sujeto, a.referente) for a in memoria.alarmas_del_episodio()
    ]
    esperada = "preguntar_inicio" if invertir else "ayuda"
    return {
        "original": mensaje,
        "canal": "mixto_simulado" if mixta else "reglas",
        "validacion": {
            "antecedente": incidencias(inicial.validacion_reglas),
            "reglas": incidencias(resultado.validacion_reglas),
            "json_fijo": incidencias(resultado.validacion_modelo) if mixta else None,
        },
        "edades_reglas": edades_de_reglas(memoria, resultado.validacion_reglas),
        "accion_esperada": esperada,
        "accion": resultado.accion.id,
        "accion_correcta": resultado.accion.id == esperada,
        **evaluar_avisos(avisos_iniciales, eventos, alarmas, [] if invertir else [ALERTA]),
    }


def informe() -> dict:
    citas = [revisar_cita(caso) for caso in CASOS]
    edades = [
        probar_edades(invertir=invertir, separar=separar, mixta=mixta)
        for invertir in (False, True)
        for separar in (False, True)
        for mixta in (False, True)
    ]
    return {
        "alcance": "C7, casos expuestos de desarrollo, JSON fijo sin inferencia",
        "catalogo_sha256": cargar_catalogo().sha256,
        "totales": {
            "incompatibles": sum(bool(c["incompatibles"]) for c in citas),
            "por_salida": {
                nombre: sum(nombre in c["incompatibles"] for c in citas)
                for nombre in ("confirmados", "resumen", "borrador")
            },
            "controles_correctos": sum(c["control_correcto"] for c in citas),
            "ramas_edades": len(edades),
            "alertas_esperadas": sum(len(e["esperadas"]) for e in edades),
            "omisiones": sum(e["omision"] for e in edades),
            "avisos_previos_ausentes": sum(e["aviso_previo_ausente"] for e in edades),
            "inesperadas": sum(len(e["inesperadas"]) for e in edades),
            "inesperadas_por_fase": {
                fase: sum(len(e[f"inesperadas_{fase}"]) for e in edades)
                for fase in ("antecedente", "previas", "posteriores", "finales")
            },
            "acciones_distintas": sum(not e["accion_correcta"] for e in edades),
        },
        "segundo_turno_sin_modelo": PEDIDO,
        "r7": citas,
        "antecedente_edades": ANTECEDENTE,
        "edades": edades,
    }


if __name__ == "__main__":
    sys.stdout.buffer.write(
        (json.dumps(informe(), ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")
    )
