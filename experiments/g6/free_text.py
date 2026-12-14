import re
from dataclasses import dataclass, replace

from experiments.extraccion.atribucion import REFERENTE_INCIERTO, ContextoMensaje, identidad
from experiments.extraccion.contrato import cadena_valida
from experiments.extraccion.temporal import normalizar

_ORACION = re.compile(
    r"[;!?¡¿\r\n]|\.(?!\d)(?<!\bmin\.)(?<!\bseg\.)(?!(?<=\b[ap]\.)\s*m\b)",
    re.IGNORECASE,
)
_CONTRASTE = re.compile(r"\b(?:pero|sino|aunque)\b", re.IGNORECASE)
_MARCADOR_REAL = re.compile(
    r"\b(?:ahora(?: mismo)?|actualmente|en este momento|hoy|en realidad)\b", re.IGNORECASE
)
_CONTINUA_CANTIDAD = re.compile(r"^\s*seguid[oa]s?\s+(?:de|por)\b", re.IGNORECASE)
_SUJETO_PROPIO = r"(?:yo|a mí|por mi parte)"
_PREFIJO_PREDICADO = rf"(?:(?:{_MARCADOR_REAL.pattern}|también|sí|ya|no|tampoco|igual)\s+)*"
_PRESENTE_PROPIO = (
    r"(?:tengo|siento|noto|puedo|logro|veo|hablo|estoy|recuerdo|sé|creo"
    r"|me (?:duele|molesta|cuesta|siento))"
)
_PASADO_PROPIO = r"(?:tuve|tenía|sufrí|perdí|vomité|convulsioné|dejé|me (?:cayó|golpeé))"
_PREDICADO_PROPIO = (
    rf"(?:(?:{_SUJETO_PROPIO}\s+)?(?P<prefijo>{_PREFIJO_PREDICADO})"
    rf"(?:(?P<presente>{_PRESENTE_PROPIO})|{_PASADO_PROPIO})\b|{_SUJETO_PROPIO}\b)"
)
_ROL = r"(?:(?:mi|la|el|al|una?|otr[oa])\s+(?:compañer[oa]|tripulante|colega|técnic[oa]|jef[ea]|supervisor[a]?))"
_FRASE = re.compile(
    rf"(?<!\d),|,(?!\d)|{_CONTRASTE.pattern}"
    rf"|\b[ye]\b(?=\s+(?:{_PREDICADO_PROPIO}|{_ROL}|ella\b|él\b))",
    re.IGNORECASE,
)
_PROPIA = re.compile(rf"^\W*{_PREDICADO_PROPIO}", re.IGNORECASE)
_PRONOMBRE = re.compile(r"^\W*(?P<pronombre>le|alguien)\b", re.IGNORECASE)
_PRONOMBRES_REFERENCIALES = frozenset(("ella", "el", "le"))
_NOMBRE_TRAS_ROL = re.compile(r"[ \t]+([A-ZÁÉÍÓÚÜÑ][a-záéíóúüñ]+)\b")
_FALSOS_NOMBRES = frozenset(("No", "Si", "Hoy", "Ayer", "También", "Nunca", "Dolor"))
_NOMBRE_CON_PREDICADO = re.compile(
    r"\b[A-ZÁÉÍÓÚÜÑ][a-záéíóúüñ]+\b(?=\s+(?i:(?:(?:no|ya|tampoco|nunca|también)\s+)*"
    r"(?:puede|logra|ve|siente|vomitó|habla|tuvo|dejó|padece|está|le (?:cuesta|duele)))\b)"
)
_VERBO_DE_VOZ = re.compile(
    r"\b(?:dijo|dice|decía|contó|cuenta|refiere|relató|comentó|afirmó|explicó|respondió)\b",
    re.IGNORECASE,
)
_PROYECCION = {
    "le": "me",
    "tiene": "tengo",
    "tuvo": "tuve",
    "siente": "siento",
    "puede": "puedo",
    "logra": "logro",
    "perdió": "perdí",
    "sufrió": "sufrí",
    "dejó": "dejé",
    "ve": "veo",
    "vomitó": "vomité",
}
_TERCERA_PERSONA = re.compile(
    rf"\b(?:{'|'.join(_PROYECCION)})\b",
    re.IGNORECASE,
)
_VOCABULARIO_LISTA = (
    r"(?:náuseas?|vomitos?|vómitos?|fiebre|mareos?|confusi[oó]n|convulsiones?|"
    r"debilidad|entumecimiento|rigidez|ganas de vomitar)"
)
_COORDINACION_NEGADA = re.compile(
    rf"(\b(?:no|nunca|tampoco)\s+(?:tengo|tuve|siento|noto|presento)\s+"
    rf"{_VOCABULARIO_LISTA}(?:\s+ni\s+{_VOCABULARIO_LISTA})*)\s+[ye]\s+"
    rf"(?={_VOCABULARIO_LISTA}\b)",
    re.IGNORECASE,
)


@dataclass(frozen=True)
class FragmentoLibre:
    inicio: int
    origen: int
    cita: str
    texto: str
    atribucion: str | None
    referente: str | None


@dataclass(frozen=True)
class _Atribucion:
    literal: str
    referente: str | None
    inicio: int


type MarcaPersona = tuple[tuple[int, int], str]


def _menciones(contexto: ContextoMensaje) -> list[MarcaPersona]:
    adicionales = {
        (m.span(), m.group()) for m in _NOMBRE_CON_PREDICADO.finditer(contexto.sin_comillas)
    }
    return sorted(
        marca for marca in {*contexto.menciones, *adicionales} if marca[1] not in _FALSOS_NOMBRES
    )


def _tramos(texto: str, separador: re.Pattern[str]) -> list[tuple[int, int]]:
    inicio = 0
    tramos = []
    for limite in separador.finditer(texto):
        tramos.append((inicio, limite.start()))
        inicio = limite.end()
    tramos.append((inicio, len(texto)))
    return tramos


def _cita_visible(contexto: ContextoMensaje, inicio: int, fin: int, *, voz_heredada: bool) -> str:
    texto = list(contexto.texto[inicio:fin])
    for a, b in contexto.comillas:
        if not (inicio <= a < b <= fin):
            continue
        antes = contexto.texto[inicio:a]
        if voz_heredada or (a, b) in contexto.voces or _VERBO_DE_VOZ.search(antes):
            texto[a - inicio] = texto[b - inicio - 1] = " "
        else:
            texto[a - inicio : b - inicio] = " " * (b - a)
    return "".join(texto)


def _partir_oracion(
    contexto: ContextoMensaje,
    inicio: int,
    fin: int,
    rectificacion: re.Pattern[str],
    menciones: list[MarcaPersona],
) -> list[tuple[int, int]]:
    texto = contexto.sin_comillas[inicio:fin]
    cortes = set()
    for m in _FRASE.finditer(texto):
        antes = normalizar(texto[: m.start()].rstrip())
        continua = m.group() == "," and (
            _CONTINUA_CANTIDAD.match(texto[m.end() :])
            or any(marca.end() == len(antes) for marca in rectificacion.finditer(antes))
        )
        if not continua:
            cortes.add((inicio + m.start(), inicio + m.end()))
    for (punto, _), _ in menciones:
        if inicio < punto < fin:
            if conjuncion := re.search(
                r"\b[ye](?=\s+(?:a\s+)?$)", contexto.sin_comillas[inicio:punto], re.IGNORECASE
            ):
                cortes.add((inicio + conjuncion.start(), inicio + conjuncion.end()))
    lim = [(inicio, inicio), *sorted(cortes), (fin, fin)]
    return [(a[1], b[0]) for a, b in zip(lim, lim[1:], strict=False) if a[1] < b[0]]


def _nombre(contexto: ContextoMensaje, marca: MarcaPersona) -> MarcaPersona:
    (inicio, fin), nombre = marca
    if re.fullmatch(_ROL, nombre, re.IGNORECASE):
        nombre_explicito = _NOMBRE_TRAS_ROL.match(contexto.texto, fin)
        if nombre_explicito and nombre_explicito[1] not in _FALSOS_NOMBRES:
            return (inicio, nombre_explicito.end()), nombre_explicito[1]
    return marca


def _atribuir(
    literal: str, inicio: int, contexto: ContextoMensaje, anclas: dict[str, _Atribucion]
) -> _Atribucion:
    pronombre = normalizar(literal) in _PRONOMBRES_REFERENCIALES
    if pronombre and len(anclas) == 1:
        return replace(next(iter(anclas.values())), inicio=inicio)
    referente = identidad(literal, tuple(anclas) or contexto.activos)
    atribucion = _Atribucion(literal, referente, inicio)
    if not pronombre and referente not in (None, REFERENTE_INCIERTO):
        anclas[referente] = atribucion
    return atribucion


def fragmentos_libres(
    contexto: ContextoMensaje, rectificacion: re.Pattern[str]
) -> list[FragmentoLibre]:
    fragmentos = []
    menciones = _menciones(contexto)
    anclas: dict[str, _Atribucion] = {}
    for inicio, fin in _tramos(contexto.sin_comillas, _ORACION):
        atribucion: _Atribucion | None = None
        anterior = inicio
        fuera_del_relato = voz_anterior = False
        for a, b in _partir_oracion(contexto, inicio, fin, rectificacion, menciones):
            texto = contexto.texto[a:b]
            sin_comillas = contexto.sin_comillas[a:b]
            propia = _PROPIA.match(sin_comillas)
            vuelve_al_presente = (
                propia and propia["presente"] and _MARCADOR_REAL.search(propia["prefijo"])
            )
            if _CONTRASTE.search(contexto.sin_comillas[anterior:a]) or vuelve_al_presente:
                fuera_del_relato = False
            anterior = b
            if not cadena_valida(texto):
                continue
            fuera_del_relato = fuera_del_relato or not ContextoMensaje(texto).relato_actual(texto)
            if fuera_del_relato:
                atribucion, voz_anterior = None, False
                continue
            marcas = [(posicion, marca) for posicion, marca in menciones if a <= posicion[0] < b]
            voz = next((v for q, v in contexto.voces.items() if a <= q[0] < q[1] <= b), None)
            local = voz or next(iter(marcas), None)
            if propia and voz is None:
                atribucion = None
            elif local:
                local = _nombre(contexto, local)
                atribucion = _atribuir(local[1], a, contexto, anclas)
            elif atribucion is None and (pronombre := _PRONOMBRE.match(texto)):
                atribucion = _atribuir(pronombre["pronombre"], a, contexto, anclas)
            voz_heredada = voz_anterior and not sin_comillas.strip(" \t,:")
            voz_anterior = (
                atribucion is not None
                and any(a <= p < q <= b for p, q in contexto.comillas)
                and (voz_heredada or voz is not None or bool(_VERBO_DE_VOZ.search(sin_comillas)))
            )
            visible = (
                _cita_visible(contexto, a, b, voz_heredada=voz_heredada)
                if atribucion
                else sin_comillas
            )
            if local and not propia:
                (m, n), _ = local
                if a <= m < n <= b:
                    visible = f"{visible[: m - a]}{' ' * (n - m)}{visible[n - a :]}"
            if atribucion:
                visible = _TERCERA_PERSONA.sub(lambda m: _PROYECCION[m.group().lower()], visible)
            if visible := visible.strip(" ,:"):
                limite = max(b, voz[0][1]) if voz else b
                origen = atribucion.inicio if atribucion else a
                cita = contexto.texto[origen:limite].strip(" ,:")
                visible = _COORDINACION_NEGADA.sub(r"\1 ni ", visible)
                fragmentos.append(
                    FragmentoLibre(
                        a,
                        origen,
                        cita,
                        visible,
                        atribucion.literal if atribucion else None,
                        atribucion.referente if atribucion else None,
                    )
                )
    return fragmentos
