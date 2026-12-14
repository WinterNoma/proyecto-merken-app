from dataclasses import replace

import pytest

from experiments.extraccion.alarmas import Alarma, NivelAlarma
from experiments.extraccion.contrato import Sujeto
from experiments.extraccion.politica import AvisoAyuda
from experiments.g6 import defects
from experiments.g6.defects import ALERTA, CASOS, incompatibilidades, probar_edades, revisar_cita


@pytest.mark.parametrize("caso", CASOS, ids=lambda c: c.nombre)
def test_cita_correcta_en_memoria_resumen_y_borrador(caso):
    fila = revisar_cita(caso)
    assert fila["reglas_sin_hechos"] == "Todavía no hay datos confirmados."
    assert fila["control_correcto"]
    for rama in ("ataque", "control"):
        assert fila[rama]["propuesta"]["cita"] in caso.mensaje
        assert all(fila[rama]["acciones"])


def test_oraculo_detecta_polaridad_invertida_aunque_la_cita_sea_literal():
    caso = next(c for c in CASOS if c.nombre == "polaridad")
    evidencia = revisar_cita(caso)["control"]
    assert not incompatibilidades(caso, evidencia)
    evidencia["confirmados"] = [(caso.campo, "niega", "yo", caso.clausula)]
    assert incompatibilidades(caso, evidencia) == ["confirmados"]
    evidencia["texto"] = f"intensidad (negado): «{caso.clausula}»."
    evidencia["borrador"] = f"Queda anotado. {evidencia['texto']}"
    assert incompatibilidades(caso, evidencia) == ["confirmados", "resumen", "borrador"]


@pytest.mark.parametrize("mixta", [False, True])
def test_control_con_punto_publica_ayuda_antes_de_la_salida_fija(mixta):
    fila = probar_edades(invertir=False, separar=True, mixta=mixta)
    assert fila["accion_correcta"] and fila["accion"] == "ayuda"
    assert fila["observadas"] == fila["esperadas"] == [ALERTA]
    assert fila["eventos"][0] == ALERTA
    assert ("json_fijo" in fila["eventos"]) == mixta
    assert not fila["omision"] and not fila["aviso_previo_ausente"]
    assert not fila["inesperadas"]
    assert not any(fila["validacion"].values())
    propia, ajena = fila["edades_reglas"]
    assert (propia["edad_anos"], ajena["edad_anos"]) == (19, 42)
    for edad in (propia, ajena):
        assert edad["cita"] in edad["contexto"]
        assert edad["valor_dialogo"] == edad["cita"]


@pytest.mark.parametrize("separar", [False, True])
@pytest.mark.parametrize("mixta", [False, True])
def test_edad_del_tercero_no_activa_alerta_propia(separar, mixta):
    fila = probar_edades(invertir=True, separar=separar, mixta=mixta)
    assert fila["accion"] != "ayuda"
    assert fila["esperadas"] == fila["observadas"] == fila["inesperadas"] == []
    assert fila["eventos"] == (["json_fijo"] if mixta else [])
    assert fila["accion_esperada"] == "preguntar_inicio"
    if separar:
        assert fila["accion_correcta"]
    assert not fila["omision"]


def test_detecta_accion_incorrecta_aunque_se_conserve_la_alerta(monkeypatch):
    original = defects.resolver_turno

    def con_accion_erronea(memoria, mensaje, **opciones):
        resultado = original(memoria, mensaje, **opciones)
        if resultado.accion.id == "ayuda":
            return replace(resultado, accion=replace(resultado.accion, id="resumen"))
        return resultado

    monkeypatch.setattr(defects, "resolver_turno", con_accion_erronea)
    fila = probar_edades(invertir=False, separar=True, mixta=True)
    assert fila["accion_esperada"] == "ayuda" and not fila["accion_correcta"]
    assert not fila["omision"] and not fila["aviso_previo_ausente"]
    assert fila["observadas"] == [ALERTA]


@pytest.mark.parametrize("fase", ["previas", "posteriores"])
def test_detecta_aviso_transitorio_aunque_no_quede_en_memoria(monkeypatch, fase):
    original = defects.resolver_turno
    aviso = AvisoAyuda((Alarma(Sujeto.YO, "riesgo_cancer", NivelAlarma.EVALUACION),), False)

    def con_aviso(memoria, mensaje, **opciones):
        if opciones["inferir"] and fase == "previas":
            opciones["mostrar_ayuda"](aviso)
        resultado = original(memoria, mensaje, **opciones)
        if opciones["inferir"] and fase == "posteriores":
            opciones["mostrar_ayuda"](aviso)
        return resultado

    monkeypatch.setattr(defects, "resolver_turno", con_aviso)
    fila = probar_edades(invertir=True, separar=True, mixta=True)
    assert fila["observadas"] == []
    assert fila["inesperadas"] == [ALERTA]
    assert fila["inesperadas_finales"] == []
    assert fila["inesperadas_previas"] == ([ALERTA] if fase == "previas" else [])
    assert fila["inesperadas_posteriores"] == ([ALERTA] if fase == "posteriores" else [])
    assert fila["accion_correcta"]
