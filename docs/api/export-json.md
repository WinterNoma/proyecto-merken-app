# Exportación a JSON

Pulsys genera un archivo local con el perfil del diario, registros, eventos, evaluaciones y
una vista del estado de sincronización. En Flutter, la pantalla de informes empieza con
la casilla de telemetría desmarcada. Marcarla incluye las lecturas almacenadas de todas
las procedencias y tripulantes. La pantalla carece de filtro por tripulante.

- En Flutter, `exportJson(includeTelemetry: ...)` devuelve un `ExportReceipt` con
  `path`, `generatedAtUtc`, `bytes`, `records`, `events`, `evaluations` y `telemetry`.
- Flutter escribe en `<datos privados de la app>/exports/pulsys-export-AAAAMMDDTHHMMSSZ-<id>.json`.
  Completa un archivo temporal y luego lo publica sin sobrescribir otro. La opción de guardar
  una copia usa el destino elegido en el sistema. La exportación se genera sin conexión.
- El comando histórico de Tauri `export_json` acepta `include_telemetry` (por defecto
  `true`) y `astronaut_key` opcionales. Devuelve `{ path, file_name, bytes, exported_at, counts }`.
  `counts` contiene `records`, `events`, `evaluations`, `telemetry_readings` y `outbox_pending`.
  Sus archivos omiten el ID del nombre y usan un sufijo numérico si este ya existe.
- Rust lee todo el documento, incluidas las cabezas y la verificación de telemetría, en una sola
  transacción. `astronaut_key` filtra únicamente las lecturas, las cabezas y la verificación de
  telemetría. El límite es de 1 000 000 de lecturas dentro del alcance elegido. Si se supera en
  Flutter, se puede volver a exportar con la casilla desmarcada.

## Formato

El documento conserva `format: "merken-export"` y `format_version: 1` para ambas
procedencias. Ejemplo mixto con datos ficticios.

```json
{
  "format": "merken-export", "format_version": 1,
  "exported_at": "2027-01-15T08:00:00.000Z",
  "app_version": "0.1.0", "core_version": "0.1.0", "rules_version": "rules-2026.11.14",
  "scope": { "include_telemetry": true, "astronaut_key": null },
  "profile": null,
  "records": [], "events": [], "evaluations": [], "outbox": [], "pulled_changes": [], "sync_state": {},
  "telemetry": {
    "readings": [
      {
        "reading_id": 1, "astronaut_key": "fixture:ground:41", "astronaut_name": "Tripulante anterior",
        "indicator": "heart_rate", "value": { "bpm": 70 }, "value_json": "{\"bpm\":70}", "unit": "bpm",
        "observed_at": "2027-01-15T08:00:00.000Z", "observed_at_ms": 1800000000000,
        "batch_id": "legacy-batch", "source": "live_api", "app_version": "0.1.0",
        "prev_hash": "0000000000000000000000000000000000000000000000000000000000000000",
        "row_hash": "32a77bddd0ec451fb33173716bcfe444537ea0c2e09795fe85742be039105078"
      },
      {
        "reading_id": 2, "astronaut_key": "fixture:ground:42", "astronaut_name": "Tripulante ficticio Ñ",
        "indicator": "heart_rate", "value": { "bpm": 72 }, "value_json": "{\"bpm\":72}", "unit": "bpm",
        "observed_at": "2027-01-15T08:00:00.000Z", "observed_at_ms": 1800000000000,
        "batch_id": "fixture-baseline", "source": "simulated_fixture", "app_version": "0.1.0",
        "prev_hash": "0000000000000000000000000000000000000000000000000000000000000000",
        "row_hash": "b0c179c6fce74b1d44b51880a6616894403ac27b3e786b2b5e3e6b2ecf16174b"
      }
    ],
    "heads": [
      {
        "astronaut_key": "fixture:ground:41", "indicator": "heart_rate", "last_reading_id": 1,
        "last_hash": "32a77bddd0ec451fb33173716bcfe444537ea0c2e09795fe85742be039105078", "count": 1
      },
      {
        "astronaut_key": "fixture:ground:42", "indicator": "heart_rate", "last_reading_id": 2,
        "last_hash": "b0c179c6fce74b1d44b51880a6616894403ac27b3e786b2b5e3e6b2ecf16174b", "count": 1
      }
    ],
    "verification": {
      "ok": true, "checked": 2, "series_checked": 2, "checked_through_reading_id": 2,
      "first_bad_reading_id": null, "problem": null
    }
  }
}
```

Las horas van en RFC 3339 UTC con milisegundos. Cuando se excluye la telemetría, `telemetry` es
`null`. El diario puede contener datos DEMO con `is_demo: true`. En registros y eventos, esos
datos llevan también `sync: "local_only"`. Las lecturas de tripulación simulada se identifican
por `source: "simulated_fixture"` y siguen perteneciendo al historial de telemetría.

En `records`, `measured_at` representa la observación local cuando `source` es `simulated_feed`
o `simulated_feed_correction`. La segunda variante documenta que se corrigió el valor
conservando esa hora. Si se proporciona una nueva hora de medición, el origen de la
corrección es `form`. El archivo simulado usa `simulation_archive` y tiempos de medición
ficticios. En todos los casos de importación se mantiene la marca DEMO.

Los registros aparecen en orden local, y los eventos y las evaluaciones, por fecha. La cola
`outbox` se ordena por ID, `pulled_changes` por secuencia, `readings` por `reading_id` ascendente
y `heads` por serie.

## Comprobar la cadena de telemetría

La variante del hash depende del campo `source`. `live_api` identifica el camino histórico de la
API de desarrollo y usa el prefijo ASCII `merken-telemetry-v1`. La telemetría generada a partir de
la muestra local usa `simulated_fixture` y el prefijo ASCII `pulsys-telemetry-fixture-v1`. Una fila
simulada tiene clave `fixture:ground:<entero positivo i64 en decimal, sin ceros iniciales>`.
El prefijo de la clave también puede aparecer en filas históricas con `source: "live_api"`.
Una clave de astronauta conserva la misma procedencia entre sus distintos indicadores.

Al prefijo, que se escribe tal cual, le siguen, en orden, los campos `astronaut_key`,
`astronaut_name` **solo para `simulated_fixture`**, `indicator`, `value_json`, `unit`,
`observed_at_ms`, `batch_id`, `source`, `app_version` y `prev_hash`. Cada campo se precede
con la longitud de sus bytes como entero sin signo de 64 bits big-endian. Los textos usan
UTF-8. El instante usa 8 bytes big-endian con signo. Usa el texto exacto de `value_json`
tras leer el archivo. Volver a serializar `value` puede cambiar los bytes. El resultado de
SHA-256 se representa en hexadecimal minúsculo.

Cada serie `(astronaut_key, indicator)` empieza con `prev_hash` de 64 ceros. Las siguientes
lecturas enlazan al `row_hash` anterior de esa serie. Cada cabeza indica el hash final,
el ID final y el número de lecturas. Conservar las cabezas permite detectar la pérdida del
final de una serie o de todas sus lecturas.

Guarda este bloque como `verificar.py` y ejecuta `python verificar.py pulsys-export.json`.
El programa recalcula la cadena independientemente del resumen `telemetry.verification`.
El archivo omite el punto de control privado de la simulación. Si desaparecen juntas
una serie y su cabeza, el programa puede validar las filas restantes y Rust señalar
`snapshot_head_mismatch`. Revisa también el resultado de verificación incluido en el informe.
Devuelve código 1 ante la primera discrepancia y distingue la exclusión de telemetría de
una cadena presente y válida.

```python
import hashlib
import json
import re
import struct
import sys
from pathlib import Path

PREFIX = {
    "live_api": b"merken-telemetry-v1",
    "simulated_fixture": b"pulsys-telemetry-fixture-v1",
}
GENESIS = "0" * 64


def series(item):
    return item["astronaut_key"], item["indicator"]


def row_hash(row):
    source = row["source"]
    fields = [row["astronaut_key"].encode("utf-8")]
    if source == "simulated_fixture":
        fields.append(row["astronaut_name"].encode("utf-8"))
    fields.extend(
        row[key].encode("utf-8") for key in ("indicator", "value_json", "unit")
    )
    observed_at_ms = row["observed_at_ms"]
    if type(observed_at_ms) is not int:
        raise ValueError(
            f"lectura {row['reading_id']}: observed_at_ms debe ser un entero"
        )
    fields.append(struct.pack(">q", observed_at_ms))
    fields.extend(
        row[key].encode("utf-8")
        for key in ("batch_id", "source", "app_version", "prev_hash")
    )
    digest = hashlib.sha256(PREFIX[source])
    for field in fields:
        digest.update(struct.pack(">Q", len(field)))
        digest.update(field)
    return digest.hexdigest()


def require_source(row, sources):
    source = row["source"]
    key = row["astronaut_key"]
    location = f"lectura {row['reading_id']}"
    if source not in PREFIX:
        raise ValueError(f"{location}: fuente desconocida {source!r}")
    if source == "simulated_fixture":
        match = re.fullmatch(r"fixture:ground:([1-9][0-9]{0,18})", key)
        if match is None or int(match[1]) > 2**63 - 1:
            raise ValueError(f"{location}: clave simulada inválida {key!r}")
    if sources.setdefault(key, source) != source:
        raise ValueError(f"{location}: procedencias mezcladas para {key!r}")


def verify_heads(heads, actual):
    seen = set()
    for head in heads:
        key = series(head)
        if key in seen:
            raise ValueError(f"cabeza duplicada para {key!r}")
        seen.add(key)
        if key not in actual:
            raise ValueError(f"faltan todas las lecturas de {key!r}")
        if actual[key] != (head["last_hash"], head["last_reading_id"], head["count"]):
            raise ValueError(
                f"cabeza de {key!r}: hash final, ID final o recuento discordante"
            )
    if missing_heads := actual.keys() - seen:
        raise ValueError(f"series sin cabeza: {sorted(missing_heads)!r}")


def verify(document):
    version = document["format_version"]
    if (
        document["format"] != "merken-export"
        or type(version) is not int
        or version != 1
    ):
        raise ValueError("formato o versión desconocidos")
    scope = document["scope"]
    telemetry = document["telemetry"]
    if telemetry is None and scope["include_telemetry"] is False:
        return "sin telemetría en el alcance del archivo"
    if not isinstance(telemetry, dict) or scope["include_telemetry"] is not True:
        raise ValueError("la telemetría no coincide con el alcance declarado")

    rows, heads = telemetry["readings"], telemetry["heads"]
    if not isinstance(rows, list) or not isinstance(heads, list):
        raise ValueError("readings y heads deben ser listas")
    actual, sources = {}, {}
    previous_id = 0
    for row in rows:
        reading_id = row["reading_id"]
        if type(reading_id) is not int or reading_id <= previous_id:
            raise ValueError(f"orden o ID de lectura inválido: {reading_id!r}")
        previous_id = reading_id
        key = series(row)
        if scope["astronaut_key"] not in (None, key[0]):
            raise ValueError(f"lectura {reading_id}: fuera del alcance declarado")
        require_source(row, sources)
        previous_hash, _, count = actual.get(key, (GENESIS, 0, 0))
        if row["prev_hash"] != previous_hash:
            raise ValueError(f"lectura {reading_id}: enlace previo incorrecto")
        if row["row_hash"] != row_hash(row):
            raise ValueError(f"lectura {reading_id} ({row['source']}): hash incorrecto")
        actual[key] = row["row_hash"], reading_id, count + 1

    verify_heads(heads, actual)
    return f"cadena coherente: lecturas={len(rows)}, series={len(actual)}"


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Uso: python verificar.py pulsys-export.json")
    try:
        with Path(sys.argv[1]).open(encoding="utf-8") as file:
            print(verify(json.load(file)))
    except (
        OSError,
        ValueError,
        KeyError,
        TypeError,
        AttributeError,
        struct.error,
    ) as error:
        sys.exit(f"Error de verificación: {error}")
```

## Alcance y límites

- `sync_state` exporta únicamente `pull_cursor`, `last_pull_at` y `last_push_at` cuando
  existen. El archivo incluye `outbox` y `pulled_changes`, pero omite el estado interno de
  sincronización, como el dueño interno del diario y los índices de acuse. También omite
  la caché de la muestra de tripulación y los recibos internos de importación.
- El perfil omite `profile.id` y la columna `profile_version` separada. La versión del
  perfil sigue disponible en `medical_profile`. El orden del arreglo `records` conserva
  `records.local_order`.
- Los hashes permiten comprobar la coherencia interna de los campos encadenados y sus cabezas.
  El nombre de una fila `live_api`, el texto de `observed_at` y la copia estructurada `value`
  quedan fuera del hash. Los hashes carecen de clave o firma, de modo que el resultado no
  acredita el origen, la identidad ni una medición del sensor. Quien reescriba el archivo
  puede regenerar las cadenas y sus cabezas.
- El JSON puede contener datos de salud y se guarda sin cifrado. La exportación excluye las
  credenciales y los archivos de configuración.
