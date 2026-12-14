import json
import re
import sys
from collections import defaultdict
from importlib import import_module
from pathlib import Path

from experiments.extraccion.alarmas import Alarma, NivelAlarma
from experiments.extraccion.atribucion import REFERENTE_INCIERTO, ContextoMensaje
from experiments.extraccion.contrato import (
    CAMPOS_CITA,
    MAX_TEXTO_CARACTERES,
    PRESENCIA,
    Alcance,
    Campo,
    Polaridad,
    Sujeto,
    TipoHecho,
    TipoIntencion,
    cadena_valida,
    ojo_rojo_doloroso,
)
from experiments.extraccion.politica import ContextoReglas, ReglasTurno
from experiments.extraccion.temporal import edad_en

from .free_text import FragmentoLibre, fragmentos_libres


def _cargar_piloto():
    ruta = Path(__file__).resolve().parents[1] / "asistente-piloto"
    sys.path.insert(0, str(ruta))
    try:
        return import_module("experiments.asistente-piloto.episodio")
    finally:
        sys.path.remove(str(ruta))


piloto = _cargar_piloto()

_CAMPOS = {campo.value: campo for campo in Campo}
_PATRONES = {
    "cefalea": piloto.CEFALEA,
    **piloto.ASOCIADOS,
    **piloto.SENALES,
    **piloto.PATRONES_ADICIONALES,
    **piloto.FACTORES,
}
_INCERTIDUMBRE = re.compile(r"\b(?:no se|no estoy segur[oa]|no recuerdo|dudo)\b")
_DOLOR = re.compile(r"\b(?:dolor|cefalea|(?:me )?duele la cabeza|intensidad)\b")
_INICIO = re.compile(
    r"\b(?:empezo|comenzo|arranco|se inicio)(?:\s+(?:el dolor|la cefalea))?\s+"
    r"(?:ayer|hoy|anoche|anteayer|esta|el|al|antes|despues|desde|durante|hace|cuando|a las?)\b"
    r"|\bdesde\s+(?:ayer|hoy|anoche|anteayer|el|la|esta|hace|antes|despues|las?)\b"
)
_PICO = re.compile(
    r"\b(?:pico|maxim[oa] (?:intensidad|dolor)|intensidad maxima|su maximo|el maximo)\b"
    r".{0,70}\b(?:segundos?|minutos?|min|seg|al instante|de inmediato|inmediatamente)\b"
)
_NUMERAL_EDAD = (
    r"(?:[0-9]+|(?:(?:ciento|[a-z]+cientos) )?(?:un[oa]?|dos|tres|cuatro|cinco|seis|"
    r"siete|ocho|nueve|die\w+|once|doce|trece|catorce|quince|veint\w+|cien|"
    r"(?:treinta|cuarenta|cincuenta|sesenta|setenta|ochenta|noventa)(?: y [a-z]+)?))"
)
_EDAD_DECLARADA = re.compile(rf"\b(?:tengo|edad de|mi edad es|cumpli)\s+{_NUMERAL_EDAD}\s+anos\b")
_EDAD_SOLA = re.compile(rf"{_NUMERAL_EDAD}\s+anos")
_EDAD_DURACION = re.compile(r"^\s*(?:de\s+(?!edad\b)|en\b|como\b|desde\b|\w+(?:ando|iendo)\b)")
_ZONA_LITERAL = re.compile(
    r"\b(?:la nuca|la coronilla|la parte (?:de atr[aá]s|posterior|superior) de la cabeza|"
    r"(?:detr[aá]s|encima|debajo) del ojo(?: (?:izquierdo|derecho))?|las sienes)\b",
    re.IGNORECASE,
)
_LOCALIZADA = re.compile(
    r"\b(debilidad|entumecimiento|adormecimiento)\s+(?:(?:en|de)\s+)?"
    r"(?:un|el|la|mi)\s+(brazo|pierna|cara)\b"
)
_INTENSIDAD_TERMINOS = (piloto.INTENSIDAD, *piloto.INTENSIDADES.values())
_ORDEN_PATRONES = {
    **{campo: (patron,) for campo, patron in _PATRONES.items()},
    "zona": (*piloto.ZONAS.values(), _ZONA_LITERAL),
    "forma_inicio": tuple(piloto.FORMAS.values()),
    "intensidad": _INTENSIDAD_TERMINOS,
    "inicio": (_INICIO,),
    "tiempo_hasta_pico": (_PICO,),
    "traumatismo": (piloto.TRAUMA,),
    "edad_anos": (_EDAD_DECLARADA, _EDAD_SOLA),
    **{
        campo: (_LOCALIZADA,)
        for campo in _CAMPOS
        if campo.startswith(("debilidad_", "entumecimiento_"))
    },
}

_SEGUIR = re.compile(
    r"\b(?:continuemos|prosigue|continua (?:con|la)|(?:siguiente|otra|proxima) pregunta|"
    r"que (?:mas|otra cosa) (?:te cuento|necesitas saber|quieres saber)|"
    r"(?:sigue|continua) preguntando|pasemos al siguiente (?:punto|tema))\b"
)
_RESUMIR = re.compile(
    r"\b(?:resumeme|resumelo|resume (?:esto|lo que|el episodio)|"
    r"(?:quiero|necesito|dame|haz(?:me)?|genera|lee(?:me)?|envia(?:me)?|muestra(?:me)?|"
    r"puedes (?:darme|leerme|mostrarme|hacer(?:me)?)|puedo ver)\s+"
    r"(?:ver\s+|leer\s+|escuchar\s+|recibir\s+)?(?:un |el |mi )?(?:resumen|recuento)\b|"
    r"como (?:queda|quedo) (?:el resumen|lo que te conte|lo registrado))"
)
_FICHA = re.compile(
    r"\b(?:que (?:datos|campos) (?:admite|acepta|pide|incluye) (?:el |la )?(?:diario|ficha|registro)|"
    r"que (?:datos|campos) (?:se pueden |puedo |debo )?(?:guardar|registrar|poner)|"
    r"(?:abre|consulta|muestra(?:me)?|quiero ver|quiero consultar|puedo ver|"
    r"podrias mostrarme|donde (?:esta|veo|consulto))\s+(?:la |una )?ficha|"
    r"que (?:puedo|debo) (?:poner|guardar) (?:en|del?) (?:la |el )?(?:ficha|diario|registro))\b"
)
_REGISTRO = re.compile(
    r"\b(?:(?:solo|solamente|simplemente|unicamente)\s+(?:quiero |necesito )?"
    r"(?:deja(?:r)? constancia|deja(?:r)?lo escrito|guarda(?:rlo)?|toma(?:r)? nota|"
    r"dejalo anotado|dejalo registrado)|"
    r"(?:anota|registra|guarda|deja constancia)\b.+\bsin (?:seguir preguntando|mas preguntas))\b"
)
_DIFERIDO = re.compile(r"\b(?:despues|luego|al terminar|a partir del proximo turno|en adelante)\b")
_CONSULTAR = re.compile(
    r"\b(?:consulta(?:me)?|ensena(?:me)?|recupera|trae(?:me)?|me (?:muestras|ensenas|buscas)|"
    r"podrias (?:mirar|traer|recuperar)|quiero (?:mirar|revisar))\b"
)
_PULSO_EXPLICITO = re.compile(r"\b(?:pulso|latidos|frecuencia cardiaca)\b")
_PULSO_ELIPTICO = re.compile(rf"^(?:(?:el|mi)\s+)?{_PULSO_EXPLICITO.pattern}")
_REFERENCIA_PULSO = re.compile(r"\b(?:a las?|de las?|anoche|ayer|esta manana)\b")
_PETICION_AJENA = re.compile(
    r"\b(?:puedes|podrias|quiero que|como (?:puedo|hago)|por que|que significa|donde puedo)\b"
)


def _polaridad(valor: bool | str) -> Polaridad:
    if isinstance(valor, bool):
        return Polaridad.AFIRMA if valor else Polaridad.NIEGA
    return Polaridad.INCIERTO if valor == "desconocido" else Polaridad.AFIRMA


def _catalogo_no_afirmado(datos, campo, catalogo, partes, turno):
    if campo in datos:
        return
    for valor, patron in catalogo.items():
        for parte, _, presente in piloto.menciones(patron, partes):
            if presente == "desconocido":
                datos[campo] = piloto.Dato(presente, turno, parte.texto)
                return
            if presente is False:
                datos[campo] = piloto.Dato((valor, presente), turno, parte.texto)
                return


def _datos(fragmento: FragmentoLibre, turno: int, cefalea: bool) -> dict:
    partes = piloto.fragmentos_actuales(fragmento.texto)
    datos = piloto.extraer_datos(partes, turno)
    if not partes:
        return datos
    texto = piloto.normalizar(fragmento.texto)
    original = piloto.Fragmento(fragmento.texto, texto)
    _catalogo_no_afirmado(datos, "forma_inicio", piloto.FORMAS, partes, turno)
    _catalogo_no_afirmado(datos, "zona", piloto.ZONAS, partes, turno)
    if cefalea or _DOLOR.search(texto) or piloto.INTENSIDAD.search(texto):
        _catalogo_no_afirmado(
            datos, "intensidad", {p.pattern: p for p in _INTENSIDAD_TERMINOS}, partes, turno
        )
    else:
        datos.pop("intensidad", None)
    for campo, patron in (
        ("inicio", _INICIO),
        ("tiempo_hasta_pico", _PICO),
        ("traumatismo", piloto.TRAUMA),
    ):
        for parte, m, presente in piloto.menciones(patron, [original]):
            if campo == "inicio" and piloto.TEMA_PULSO.search(texto) and not _DOLOR.search(texto):
                continue
            if campo == "tiempo_hasta_pico":
                prefijo = texto[: m.end()]
                if _INCERTIDUMBRE.search(prefijo):
                    presente = "desconocido"
                elif re.search(r"\b(?:no|nunca|tampoco) (?:llego|alcanzo|fue)\b", m.group()):
                    presente = False
            datos.setdefault(campo, piloto.Dato(presente, turno, parte.texto))
    edad = _EDAD_DECLARADA.search(texto) or _EDAD_SOLA.fullmatch(texto)
    if (
        edad
        and len(edad.group()) < 100
        and not _EDAD_DURACION.match(texto[edad.end() :])
        and edad_en(edad.group()) is not None
    ):
        presente = piloto.valor_de_mencion(texto, edad.start())
        datos["edad_anos"] = piloto.Dato(presente, turno, original.texto)
    if (cefalea or _DOLOR.search(texto)) and "zona" not in datos:
        if (zona := _ZONA_LITERAL.search(fragmento.cita)) and len(
            zona.group()
        ) <= MAX_TEXTO_CARACTERES:
            if zona.group() in original.texto:
                indice = len(piloto.normalizar(original.texto.partition(zona.group())[0]))
                presente = piloto.valor_de_mencion(texto, indice)
                datos["zona"] = piloto.Dato((zona.group(), presente), turno, original.texto)
    for parte, coincidencia, presente in piloto.menciones(_LOCALIZADA, partes):
        if presente is False:
            sustantivo, zona = coincidencia.groups()
            campo = "debilidad" if sustantivo == "debilidad" else "entumecimiento"
            if (general := datos.get("debilidad")) and general.valor is False:
                datos.pop("debilidad")
            datos[f"{campo}_{zona}"] = piloto.Dato(False, turno, parte.texto)
    if datos.get("ojo_rojo") and datos["ojo_rojo"].valor is True:
        if not ojo_rojo_doloroso(fragmento.cita):
            datos.pop("ojo_rojo")
    return datos


def _orden(campo: str, texto: str) -> int:
    return min(
        (
            m.start()
            for patron in _ORDEN_PATRONES.get(campo, ())
            if (m := patron.search(texto)) is not None
        ),
        default=len(texto),
    )


def _hecho(campo: Campo, valor, fragmento: FragmentoLibre) -> dict:
    literal = fragmento.cita
    polaridad = _polaridad(valor[1] if isinstance(valor, tuple) else valor)
    if isinstance(valor, tuple):
        valor = valor[0]
    if campo == Campo.FORMA_INICIO and valor == "no súbita":
        valor, polaridad = "subita", Polaridad.NIEGA
    hecho = {"campo": campo}
    if campo not in CAMPOS_CITA:
        conocido = valor if campo in (Campo.FORMA_INICIO, Campo.ZONA) else PRESENCIA
        hecho["valor"] = None if polaridad == Polaridad.INCIERTO else conocido
    hecho["polaridad"] = polaridad
    hecho["sujeto"] = Sujeto.OTRA_PERSONA if fragmento.atribucion else Sujeto.YO
    if fragmento.atribucion:
        hecho["atribucion"] = fragmento.atribucion
    if campo not in CAMPOS_CITA:
        rectifica = piloto.ACTUALIZACION.search(piloto.normalizar(fragmento.texto))
        hecho["tipo"] = TipoHecho.RECTIFICA if rectifica else TipoHecho.NUEVO
    hecho["cita"] = literal
    return hecho


def _previos(contexto: ContextoReglas, referente: str | None) -> dict:
    return {
        h.campo.value: piloto.Dato(
            h.valor if h.campo == Campo.FORMA_INICIO else True,
            contexto.turno - 1,
            h.cita,
        )
        for h in contexto.hechos
        if h.referente == referente and h.polaridad == Polaridad.AFIRMA
    }


def _texto_alarma(texto: str) -> str:
    def edad_o_duracion(m: re.Match[str]) -> str:
        if (
            _EDAD_DURACION.match(texto[m.end() :])
            or piloto.valor_de_mencion(texto, m.start()) is not True
        ):
            return f"durante {m[1]} anos"
        return m[0]

    return piloto.EDAD.sub(edad_o_duracion, texto)


def _alarma_piloto(
    fragmentos: list[FragmentoLibre], previos: dict, turno: int
) -> tuple[Alarma, ...]:
    evidencia = [
        (_texto_alarma(parte.normalizado), f.cita)
        for f in fragmentos
        for parte in piloto.fragmentos_actuales(f.texto)
    ]
    texto = " ; ".join(parte for parte, _ in evidencia)
    candidatos = piloto.detectar_alarmas(texto, "cefalea" in previos, turno, previos)
    por_texto = dict(evidencia)
    referente = fragmentos[0].referente
    sujeto = Sujeto.OTRA_PERSONA if fragmentos[0].atribucion else Sujeto.YO
    return tuple(
        Alarma(
            sujeto,
            a.senal,
            NivelAlarma[a.nivel.upper()],
            tuple(dict.fromkeys(por_texto.get(t, t) for t in a.texto.split(" | "))),
            referente,
        )
        for a in candidatos
        if a.sujeto == "persona"
    )


def _peticion(patrones: tuple[re.Pattern[str], ...], texto: str) -> bool:
    return any(
        piloto.valor_de_mencion(texto, m.start()) is True
        for patron in patrones
        for m in patron.finditer(texto)
    )


def _intenciones(contexto: ContextoMensaje) -> list[dict]:
    reconocidas = {}
    otra = None
    fin = 0
    inicio_diferido = None
    for fragmento in piloto.fragmentos_actuales(contexto.sin_comillas):
        inicio = contexto.sin_comillas.index(fragmento.texto, fin)
        separacion = contexto.texto[fin:inicio]
        fin = inicio + len(fragmento.texto)
        cita = contexto.texto[inicio:fin]
        if not cadena_valida(cita) or not contexto.relato_actual(cita):
            inicio_diferido = None
            continue
        texto = fragmento.normalizado
        pide = separacion.rstrip().endswith("¿") or contexto.texto[fin:].lstrip().startswith("?")
        desde = inicio_diferido if re.fullmatch(r"\s*,\s*", separacion) else None
        inicio_diferido = inicio if _DIFERIDO.fullmatch(texto) else None
        tipos = {
            TipoIntencion.SEGUIR: _peticion((piloto.SEGUIR, _SEGUIR), texto),
            TipoIntencion.CERRAR_RESUMEN: _peticion((_RESUMIR,), texto),
            TipoIntencion.SOLO_REGISTRAR: _peticion((piloto.SOLO_ANOTAR, _REGISTRO), texto),
            TipoIntencion.PEDIR_FICHA: _peticion((piloto.CONSULTAR_FICHA, _FICHA), texto),
            TipoIntencion.PEDIR_PULSO: bool(
                (piloto.TEMA_PULSO.search(texto) or _PULSO_EXPLICITO.search(texto))
                and (
                    _peticion((piloto.PEDIR_PULSO, _CONSULTAR), texto)
                    or (
                        pide
                        and _PULSO_ELIPTICO.match(texto)
                        and _REFERENCIA_PULSO.search(texto)
                        and not re.search(r"\b(?:es|fue|era|marco|subio|bajo)\b", texto)
                    )
                )
            ),
        }
        for tipo, coincide in tipos.items():
            if not coincide:
                continue
            intencion = {"tipo": tipo, "cita": cita}
            if tipo == TipoIntencion.SOLO_REGISTRAR:
                if desde is not None:
                    intencion["cita"] = contexto.texto[desde:fin]
                alcance = (
                    Alcance.DESPUES
                    if desde is not None or _DIFERIDO.search(texto)
                    else Alcance.AHORA
                )
                intencion["alcance"] = alcance
            reconocidas.setdefault(tipo, intencion)
        if _peticion((_PETICION_AJENA,), texto):
            otra = {"tipo": TipoIntencion.OTRA, "cita": cita}
    return list(reconocidas.values()) or ([otra] if otra else [])


def extract_rules(mensaje: str, contexto: ContextoReglas) -> ReglasTurno:
    contexto_mensaje = ContextoMensaje(mensaje, contexto.referentes)
    grupos = defaultdict(list)
    for fragmento in fragmentos_libres(contexto_mensaje, piloto.ACTUALIZACION):
        origen = fragmento.origen if fragmento.referente == REFERENTE_INCIERTO else None
        grupos[(fragmento.referente, origen)].append(fragmento)

    hechos = []
    alarmas = []
    for (referente, _), fragmentos in grupos.items():
        previos = _previos(contexto, referente) if referente != REFERENTE_INCIERTO else {}
        alarmas.extend(_alarma_piloto(fragmentos, previos, contexto.turno))
        cefalea = "cefalea" in previos or any(
            piloto.afirmado(piloto.CEFALEA, piloto.fragmentos_actuales(f.texto)) for f in fragmentos
        )
        for f in fragmentos:
            datos = _datos(f, contexto.turno, cefalea)
            texto = piloto.normalizar(f.texto)
            hechos.extend(
                (f.inicio, _orden(campo, texto), _hecho(_CAMPOS[campo], dato.valor, f))
                for campo, dato in datos.items()
                if campo in _CAMPOS
            )
    ordenados = [h for _, _, h in sorted(hechos, key=lambda candidato: candidato[:2])]
    salida = {"hechos": ordenados, "intencion": _intenciones(contexto_mensaje)}
    return ReglasTurno(
        json.dumps(salida, ensure_ascii=False, separators=(",", ":")), tuple(alarmas)
    )
