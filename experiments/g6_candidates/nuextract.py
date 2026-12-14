import json

_GROUPS = (
    ("Síntomas que el hablante afirma tener", "yo", "afirma"),
    ("Síntomas que el hablante niega tener", "yo", "niega"),
    ("Síntomas que el hablante menciona como posibles en sí mismo", "yo", "incierto"),
    ("Síntomas que se afirma que tiene otra persona", "otra_persona", "afirma"),
    ("Síntomas que se niega que tenga otra persona", "otra_persona", "niega"),
    ("Síntomas que el hablante menciona como posibles en otra persona", "otra_persona", "incierto"),
)
_TEMPLATE_ITEM_TYPES = {"nuextract-tiny": (), "nuextract2": ("verbatim-string",)}


def prompt(slug: str, text: str) -> str:
    if slug not in _TEMPLATE_ITEM_TYPES:
        raise ValueError(f"Variante NuExtract desconocida: {slug}")

    item_types = _TEMPLATE_ITEM_TYPES[slug]
    template = json.dumps(
        {key: list(item_types) for key, _, _ in _GROUPS}, ensure_ascii=False, indent=4
    )
    if slug == "nuextract-tiny":
        return f"<|input|>\n### Template:\n{template}\n### Text:\n{text}\n\n<|output|>"

    # El prompt crudo conserva la rama de extracción sin pasar argumentos al chat de llama.cpp.
    return (
        "<|im_start|>system\nYou are NuExtract, an information extraction tool created by NuMind."
        "<|im_end|>\n<|im_start|>user\n"
        f"# Template:\n{template}\n# Context:\n{text.strip()}"
        "<|im_end|>\n<|im_start|>assistant\n"
    )


def _unique_object(pairs: list[tuple[str, object]]) -> dict[str, object]:
    result: dict[str, object] = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("La respuesta de NuExtract contiene una clave repetida")
        result[key] = value
    return result


def parse(output: str) -> list[tuple[str, str, str]]:
    if not isinstance(output, str):
        raise ValueError("La respuesta de NuExtract debe ser texto JSON")

    response = json.loads(output, object_pairs_hook=_unique_object)
    if not isinstance(response, dict) or response.keys() != {key for key, _, _ in _GROUPS}:
        raise ValueError("La respuesta de NuExtract debe contener los seis grupos de síntomas")

    mentions: list[tuple[str, str, str]] = []
    for key, subject, polarity in _GROUPS:
        fragments = response[key]
        if not isinstance(fragments, list):
            raise ValueError(f"{key} debe ser una lista")
        for fragment in fragments:
            if not isinstance(fragment, str) or not fragment.strip():
                raise ValueError(f"{key} debe contener citas no vacías")
            if any(0xD800 <= ord(character) <= 0xDFFF for character in fragment):
                raise ValueError(f"{key} contiene una cita Unicode inválida")
            mentions.append((fragment, subject, polarity))
    return mentions
