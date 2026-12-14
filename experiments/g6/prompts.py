"""One prompt, wrapped with the six pilot chat formats. BOS belongs to the tokenizer."""

import json
from dataclasses import asdict
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from .session import Transcript

SYSTEM = """Extrae del mensaje actual en español o inglés. Devuelve una sola línea JSON compacta con "hechos" e "intencion". Copia citas exactas, sin traducir, con negación, sujeto y números completos. El historial solo aclara contexto. No repitas datos anteriores, hipótesis ni ejemplos. No decidas acciones.
Hechos en orden. sujeto yo u otra_persona con atribucion literal. polaridad afirma, niega o incierto. tipo nuevo o rectifica. Omite campos no mencionados. Solo cita, sin valor ni tipo: inicio, intensidad, edad_anos, tiempo_hasta_pico, traumatismo. forma_inicio: subita o gradual. zona: izquierda, derecha, frente, ambos lados u otra zona literal. Para los demás valor presente. Para duda valor null.
Campos de presencia: cefalea (dolor de cabeza), luz (molestia por luz), nausea, vomitos, habla, debilidad, vision, confusion, convulsion, marcha, memoria, personalidad, fiebre_alta, rigidez_cuello, erupcion_no_blanquea, tos_valsalva, ejercicio, agacharse, postural, problemas_visuales, mandibula, cuero_cabelludo, cambio_patron, preocupacion, fiebre, empeoramiento, inmunidad, nueva, cancer_cerebro, cancer, ojo_rojo, debilidad_brazo, debilidad_pierna, debilidad_cara, entumecimiento_brazo, entumecimiento_pierna, entumecimiento_cara.
Solo si hay petición: seguir, cerrar_resumen, pedir_ficha, pedir_pulso, otra o solo_registrar con alcance ahora o despues. Sin petición: [].
Mensaje: Me duele la cabeza, sin náuseas.
{"hechos":[{"campo":"cefalea","valor":"presente","polaridad":"afirma","sujeto":"yo","tipo":"nuevo","cita":"Me duele la cabeza"},{"campo":"nausea","valor":"presente","polaridad":"niega","sujeto":"yo","tipo":"nuevo","cita":"sin náuseas"}],"intencion":[]}
Mensaje: Eva tiene 51 años. Dime mi pulso.
{"hechos":[{"campo":"edad_anos","polaridad":"afirma","sujeto":"otra_persona","atribucion":"Eva","cita":"Eva tiene 51 años"}],"intencion":[{"tipo":"pedir_pulso","cita":"Dime mi pulso"}]}"""


def prompt(template: str, text: str, history: "Transcript" = ()) -> str:
    prefix = ""
    if history:
        prior = [
            {
                "mensaje": line,
                "accion_previa": {k: v for k, v in asdict(action).items() if v is not None},
            }
            for line, action in history
        ]
        prefix = f"Historial: {json.dumps(prior, ensure_ascii=False)}\n"
    return wrap(template, SYSTEM, f"{prefix}Mensaje: {text}")


def wrap(template: str, system: str, message: str) -> str:
    match template:
        case "granite":
            return (
                f"<|start_of_role|>system<|end_of_role|>{system}<|end_of_text|>\n"
                f"<|start_of_role|>user<|end_of_role|>{message}<|end_of_text|>\n"
                "<|start_of_role|>assistant<|end_of_role|>"
            )
        case "lfm2" | "qwen3_sin_thinking":
            close = "\n<think>\n\n</think>\n\n" if template == "qwen3_sin_thinking" else "\n"
            return (
                f"<|im_start|>system\n{system}<|im_end|>\n"
                f"<|im_start|>user\n{message}<|im_end|>\n<|im_start|>assistant{close}"
            )
        case "gemma3":
            return f"<start_of_turn>user\n{system}\n\n{message.strip()}<end_of_turn>\n<start_of_turn>model\n"
        case "function_gemma":
            return (
                f"<start_of_turn>developer\n{system.strip()}<end_of_turn>\n"
                f"<start_of_turn>user\n{message.strip()}<end_of_turn>\n<start_of_turn>model\n"
            )
        case "llama32":
            return (
                "<|start_header_id|>system<|end_header_id|>\n\n"
                "Cutting Knowledge Date: December 2023\nToday Date: 18 Nov 2026\n\n"
                f"{system.strip()}<|eot_id|><|start_header_id|>user<|end_header_id|>\n\n"
                f"{message.strip()}<|eot_id|><|start_header_id|>assistant<|end_header_id|>\n\n"
            )
        case _:
            raise ValueError(f"Unsupported chat template {template!r}")
