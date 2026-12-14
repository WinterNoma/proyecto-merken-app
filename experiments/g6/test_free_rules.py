import json
from datetime import date

import pytest

from experiments.extraccion.contrato import DestinoPulso, validar_citas
from experiments.extraccion.politica import (
    ContextoReglas,
    Memoria,
    crear_menu,
    registrar_accion,
    resolver_turno,
)
from experiments.g6.free_rules import extract_rules

FECHA = date(2026, 12, 14)


def _extraer(mensaje, referentes=()):
    turno = extract_rules(mensaje, ContextoReglas(1, FECHA, (), referentes, ()))
    assert turno.extraccion_json is not None
    validacion = validar_citas(turno.extraccion_json, mensaje)
    assert validacion.error is None and validacion.invenciones == 0
    return json.loads(turno.extraccion_json), turno.alarmas


def _turno(memoria, mensaje, *, avisos=None, buscar=lambda _: ()):
    resultado = resolver_turno(
        memoria,
        mensaje,
        reglas=extract_rules,
        menu=lambda m: crear_menu(m, buscar),
        mostrar_ayuda=avisos.append if avisos is not None else None,
    )
    registrar_accion(memoria, resultado.accion)
    assert not resultado.inferencia
    assert resultado.validacion_reglas.error is None
    assert resultado.validacion_reglas.invenciones == 0
    return resultado


def test_negacion_coordinada_con_predicado_nuevo_e_incertidumbre():
    mensaje = (
        "Tengo dolor de cabeza. No tengo náuseas y vómitos. "
        "No noto entumecimiento en la cara. No sé si la luz me molesta. "
        "Apareció poco a poco."
    )
    datos, alarmas = _extraer(mensaje)
    assert not alarmas
    assert [(h["campo"], h["polaridad"], h["valor"]) for h in datos["hechos"]] == [
        ("cefalea", "afirma", "presente"),
        ("nausea", "niega", "presente"),
        ("vomitos", "niega", "presente"),
        ("entumecimiento_cara", "niega", "presente"),
        ("luz", "incierto", None),
        ("forma_inicio", "afirma", "gradual"),
    ]
    contraste, _ = _extraer("No tengo náuseas y me cuesta hablar.")
    assert [(h["campo"], h["polaridad"]) for h in contraste["hechos"]] == [
        ("nausea", "niega"),
        ("habla", "afirma"),
    ]


@pytest.mark.parametrize(
    ("mensaje", "esperados"),
    [
        (
            "Mi compañera Ada tiene dolor de cabeza, no puedo caminar. "
            "Mi compañera Inés no puede hablar.",
            [
                ("cefalea", "otra_persona", "Ada"),
                ("marcha", "yo", None),
                ("habla", "otra_persona", "Inés"),
            ],
        ),
        (
            "Iria tiene dolor de cabeza y Nora no puede hablar.",
            [("cefalea", "otra_persona", "Iria"), ("habla", "otra_persona", "Nora")],
        ),
        (
            "Iria tiene dolor de cabeza y a Nora le cuesta hablar.",
            [("cefalea", "otra_persona", "Iria"), ("habla", "otra_persona", "Nora")],
        ),
        (
            "Ada tiene cefalea, pero hoy me cuesta hablar.",
            [("cefalea", "otra_persona", "Ada"), ("habla", "yo", None)],
        ),
    ],
)
def test_no_cruza_senales_de_dos_personas_ni_del_hablante(mensaje, esperados):
    memoria = Memoria(fecha_referencia=FECHA)
    datos, alarmas = _extraer(mensaje)
    assert [(h["campo"], h["sujeto"], h.get("atribucion")) for h in datos["hechos"]] == esperados
    assert alarmas == ()
    assert _turno(memoria, mensaje).accion.id == "resumen"
    assert memoria.alarmas_del_episodio() == ()


def test_el_detector_del_piloto_conserva_tercera_persona_entre_turnos():
    memoria = Memoria(fecha_referencia=FECHA)
    avisos = []
    _turno(memoria, "Iria tiene dolor de cabeza.", avisos=avisos)
    mensaje = "«No puedo hablar», dice Iria."
    resultado = _turno(memoria, mensaje, avisos=avisos)
    assert resultado.accion.id == "ayuda"
    assert [(a.senal, a.sujeto, a.referente) for a in avisos[0].alarmas] == [
        ("habla", "otra_persona", "iria"),
    ]
    assert avisos[0].alarmas[0].citas == ("«No puedo hablar», dice Iria",)
    siguiente = _turno(memoria, "Solo anota lo dicho.", avisos=avisos)
    assert siguiente.accion.id == "ayuda"
    assert siguiente.alarmas_elevadas == ()


def test_alarma_con_pronombre_sin_referente_aclara_y_no_confirma_como_propia():
    memoria = Memoria(fecha_referencia=FECHA)
    _turno(memoria, "Tengo dolor de cabeza.")
    resultado = _turno(memoria, "Le cuesta hablar.")
    assert resultado.accion.id == "ayuda"
    assert resultado.accion.motivo == "atribucion"
    assert any(a.posiblemente_propia for a in resultado.alarmas_elevadas)
    assert {h.campo for h in memoria.dialogo.confirmados()} == {"cefalea"}


@pytest.mark.parametrize("previo", ["", "Ana tiene cefalea."])
def test_antecedente_del_turno_ancla_pista_y_ayuda(previo):
    memoria = Memoria(fecha_referencia=FECHA)
    if previo:
        _turno(memoria, previo)
    avisos = []
    mensaje = "Ada tiene cefalea. Ella no puede hablar."
    resultado = _turno(memoria, mensaje, avisos=avisos)
    assert resultado.accion.id == "ayuda" and resultado.accion.motivo is None
    assert [(a.senal, a.referente, a.posiblemente_propia) for a in avisos[-1].alarmas] == [
        ("habla", "ada", False),
    ]
    assert avisos[-1].alarmas == memoria.alarmas_del_episodio()
    assert [
        (h.referente, h.atribucion, h.cita) for h in memoria.reglas.hechos if h.campo == "habla"
    ] == [
        ("ada", "Ada", "Ella no puede hablar"),
    ]


def test_aviso_propio_tras_el_contraste_con_un_tercero():
    memoria = Memoria(fecha_referencia=FECHA)
    resultado = _turno(memoria, "Tengo cefalea. Ada tiene náuseas, pero hoy me cuesta hablar.")
    assert [(a.senal, a.sujeto, a.referente) for a in resultado.alarmas_elevadas] == [
        ("habla", "yo", None),
    ]
    assert [(h.campo, h.referente) for h in memoria.reglas.hechos] == [
        ("cefalea", None),
        ("nausea", "ada"),
        ("habla", None),
    ]


@pytest.mark.parametrize(
    ("mensaje", "campo", "atribucion"),
    [
        ("Ada tiene cefalea, pero tiene náuseas.", "nausea", "Ada"),
        ("Mi compañera dijo «Tengo cefalea», «no puedo hablar».", "habla", "Mi compañera"),
    ],
)
def test_sujeto_persiste_en_la_continuacion_de_su_relato(mensaje, campo, atribucion):
    datos, alarmas = _extraer(mensaje)
    assert [(h["campo"], h["atribucion"]) for h in datos["hechos"]] == [
        ("cefalea", atribucion),
        (campo, atribucion),
    ]
    if campo == "habla":
        assert [(a.senal, a.referente) for a in alarmas] == [("habla", "companera")]


def test_resumen_y_borrador_conservan_atribucion_literal_y_rectificacion():
    memoria = Memoria(fecha_referencia=FECHA)
    primero = _turno(
        memoria,
        "Mi compañera es mayor que yo, tiene 42 años. Yo tengo treinta y un años. "
        "Me duele la cabeza en la sien izquierda.",
    )
    assert primero.accion.id == "preguntar_forma_inicio"
    segundo = _turno(memoria, "Rectifico, es en la sien derecha. Dame un resumen.")
    assert segundo.accion.id == "resumen"
    assert "treinta y un años" in segundo.texto and "derecha" in segundo.texto
    assert "42" not in segundo.texto and "izquierda" not in segundo.texto
    borrador = _turno(memoria, "Solo quiero registrarlo.")
    assert borrador.accion.id == "borrador"
    assert "treinta y un años" in borrador.texto and "42" not in borrador.texto


def test_campo_literal_y_limites_de_cita():
    mensaje = (
        "No tengo 28 años. Tengo cefalea de tres años. "
        "El pico llegó en 1 min. y medio. Tengo dolor de cabeza en la coronilla."
    )
    datos, _ = _extraer(mensaje)
    edad, pico = [h for h in datos["hechos"] if h["campo"] in ("edad_anos", "tiempo_hasta_pico")]
    assert edad == {
        "campo": "edad_anos",
        "sujeto": "yo",
        "polaridad": "niega",
        "cita": "No tengo 28 años",
    }
    assert pico["cita"] == "El pico llegó en 1 min. y medio"
    assert "valor" not in pico and "tipo" not in pico
    zona = next(h for h in datos["hechos"] if h["campo"] == "zona")
    assert zona["valor"] == "la coronilla" and zona["valor"] in zona["cita"]
    secuencia = "Alcanzó el máximo dolor en 3 minutos, seguidos de 8 segundos"
    datos, _ = _extraer(secuencia + ".")
    assert datos["hechos"][0]["cita"] == secuencia


@pytest.mark.parametrize("cantidad", ["diecisiete", "17"])
def test_antiguedad_no_se_usa_como_edad_en_ninguna_pista(cantidad):
    antecedente = "Tengo una cefalea nueva. Tuve cáncer."
    mensaje = f"{antecedente} Tengo {cantidad} años de servicio."
    datos, alarmas = _extraer(mensaje)
    assert "edad_anos" not in {h["campo"] for h in datos["hechos"]}
    assert not alarmas
    memoria = Memoria(fecha_referencia=FECHA)
    assert _turno(memoria, mensaje).accion.id != "ayuda"
    edad = _turno(memoria, f"Tengo {cantidad} años de edad.")
    assert [(a.senal, a.sujeto) for a in edad.alarmas_elevadas] == [("riesgo_cancer", "yo")]


def test_antecedente_separado_no_mezcla_edades_en_la_pista_o_la_ayuda():
    memoria = Memoria(fecha_referencia=FECHA)
    _turno(memoria, "Iria tiene una cefalea nueva. Iria tuvo cáncer.")
    avisos = []
    resultado = _turno(
        memoria,
        "Iria tiene cefalea. Tengo treinta y seis años. Ella tiene diecisiete años.",
        avisos=avisos,
    )
    propia, ajena = [h for h in memoria.reglas.hechos if h.campo == "edad_anos"]
    assert (propia.referente, propia.cita) == (None, "Tengo treinta y seis años")
    assert (ajena.referente, ajena.atribucion, ajena.cita) == (
        "iria",
        "Iria",
        "Ella tiene diecisiete años",
    )
    assert "diecisiete" not in propia.contexto_temporal
    assert "treinta y seis" not in ajena.contexto_temporal
    assert resultado.accion.id == "ayuda"
    assert [(a.senal, a.referente) for a in avisos[-1].alarmas] == [("riesgo_cancer", "iria")]


def test_conserva_la_ultima_afirmacion_repetida_para_el_detector_del_piloto():
    mensaje = "Tengo cefalea. Tengo fiebre. No tengo fiebre. Tengo fiebre. Tengo rigidez de cuello."
    _, alarmas = _extraer(mensaje)
    assert {a.senal for a in alarmas} == {"fiebre_meningea", "rigidez_cuello"}


def test_rechaza_contextos_ficticios_y_citas_sin_atribucion():
    mensaje = (
        "En un simulacro, tuve dolor de cabeza y no puedo hablar. "
        "El manual dice «no puedo caminar». "
        "«No puedo hablar». Si perdiera la vista llamaría al equipo."
    )
    datos, alarmas = _extraer(mensaje)
    assert datos == {"hechos": [], "intencion": []}
    assert not alarmas


@pytest.mark.parametrize(
    "mensaje",
    [
        "Tengo cefalea y no puedo hablar, si perdiera la vista avisaría.",
        "Tengo cefalea y no puedo hablar, el manual dice «no puedo caminar».",
        "En un simulacro tuve fiebre, ahora tengo dolor de cabeza y no puedo hablar.",
        "En un simulacro tuve fiebre, en realidad tengo dolor de cabeza y no puedo hablar.",
    ],
)
def test_conserva_alarma_propia_junto_a_clausula_ficticia(mensaje):
    memoria = Memoria(fecha_referencia=FECHA)
    avisos = []
    resultado = _turno(memoria, mensaje, avisos=avisos)
    assert resultado.accion.id == "ayuda"
    assert [(a.senal, a.sujeto) for a in avisos[0].alarmas] == [("habla", "yo")]
    assert [h.campo for h in memoria.reglas.hechos] == ["cefalea", "habla"]
    assert memoria.reglas.hechos[-1].cita == "no puedo hablar"


def test_resuelve_pulso_ambiguo_y_registro_diferido_sin_busqueda_inicial():
    memoria = Memoria(fecha_referencia=FECHA)
    consultas = []

    def buscar(destino):
        consultas.append(destino)
        return ("DEMO-13",)

    respuesta = _turno(
        memoria,
        "Consulta mi pulso de las 9:12 o 12:22. Luego, solo anota.",
        buscar=buscar,
    )
    assert respuesta.accion.id == "pulso" and respuesta.accion.pulso.estado == "aclarar"
    assert consultas == []
    encontrado = _turno(memoria, "¿Pulso de las 9:12?", buscar=buscar)
    assert encontrado.accion.id == "pulso" and encontrado.accion.pulso.ids == ("DEMO-13",)
    assert consultas == [DestinoPulso("09:12")]
    assert _turno(memoria, "De acuerdo.").accion.id == "borrador"


@pytest.mark.parametrize(
    ("mensaje", "esperada", "cita"),
    [
        (
            "El resumen ya lo vi, pasemos al siguiente punto.",
            "seguir",
            "pasemos al siguiente punto",
        ),
        (
            "No quiero un resumen ahora. ¿Qué campos acepta el diario?",
            "pedir_ficha",
            "Qué campos acepta el diario",
        ),
        ("¿Podrías encender la cámara?", "otra", "Podrías encender la cámara"),
        (
            "Dame un resumen de “lo que conté” ahora",
            "cerrar_resumen",
            "Dame un resumen de “lo que conté” ahora",
        ),
        ("Pulso de las 15:48: 62", None, None),
    ],
)
def test_intencion_se_apoya_en_peticion_y_no_solo_tema(mensaje, esperada, cita):
    datos, _ = _extraer(mensaje)
    assert datos["intencion"] == ([{"tipo": esperada, "cita": cita}] if esperada else [])
