# Etapa 3.5 · Preparación local y revisión inicial

## 1. Resultado

**HECHO para la preparación local.** Base `flutter-migration` en `8610f7a`, sin commit.
La guía compartida fija el reparto de hasta 100 subagentes activos, un responsable por ruta y revisión independiente.
El verificador mide el código Dart, compara con una revisión local y comprueba dependencias directas de Dart y Rust.
La preparación conserva el comportamiento de la app. La reorganización de las pantallas queda pendiente.

## 2. Archivos

- [.gitignore](../.gitignore), [AGENTS.md](../AGENTS.md), [ESTADO.md](../ESTADO.md), [arquitectura](../docs/estructura-flutter.md), [guía local](../docs/calidad-local.md) y este informe. Se corrigió la omisión de `is_store_empty` en ZoneSnapshot.
- `app/pubspec.yaml` y `app/pubspec.lock` declaran analyzer 10.2.0 como dependencia directa de desarrollo. Era transitiva y conserva versión. `app/test/config/flutter_ci_test.dart` sustituye la antigua prueba textual de configuración por una comparación entre las huellas generadas de Dart y Rust. Se conserva el nombre de archivo y el control de plantillas.
- `app/tool/quality.dart`, `app/tool/quality/{boundaries,limits,metrics}.dart` y sus tres archivos en `app/test/quality/`.
- `tools/quality/check.py`, `rust_boundaries.py` y `test_rust_boundaries.py` en la misma carpeta.

Huella de los 13 archivos técnicos `195c12e34dbc5efb51c8a147c16d7d8a7023e17aa044b96931b46f25010839b7`. SHA-256 acumulado por ruta relativa POSIX ordenada, un byte cero y el digest binario SHA-256 del contenido con CRLF normalizado a LF. Excluye la documentación y .gitignore.

## 3. Verificación local en Windows

| Comando | Resultado |
|---|---|
| `flutter --no-version-check pub get --offline` desde app/ | PASÓ. Solo cambió la clasificación de analyzer en el lock. |
| `python -B tools/quality/check.py --base 8610f7a` | PASÓ, código 0. 116 Flutter con goldens, 285 Rust con 3 omitidas, 4 Python. Sin fallos. |
| `python -B tools/quality/check.py --quick --base 8610f7a` | PASÓ, código 0. 18 Flutter, 17 Rust y 4 Python. Son subconjuntos del recorrido anterior. |
| `ruff format --no-cache --check tools/quality`, `ruff check --no-cache tools/quality`, `python -B tools/quality/rust_boundaries.py` | PASÓ. Tres archivos Python y ocho paquetes del workspace. |
| `cargo fmt -p pulsys-api -p pulsys-bridge -- --check`, `cargo clippy --workspace --all-targets --locked -- -D warnings` | PASÓ con Rust 1.96.0. |
| `dart format --output=none --set-exit-if-changed .`, `dart analyze --fatal-infos` en app/ | PASÓ. 71 archivos sin cambios y cero diagnósticos. |
| `dart tool/quality.dart 8610f7a` desde app/ | PASÓ. 65 archivos manuales, 35 avisos, 18 excesos previos y cero errores. |
| `dart tool/quality.dart e7dfb84`, `dart tool/quality.dart 524e5f0` | Controles negativos antes de la segunda ronda. Código 1 con 12 regresiones frente a etapa 2, incluido el crecimiento del recorrido de integración. Código 2 con referencia anterior a Flutter. |
| `cargo fmt --all -- --check` | FALLÓ, código 1. Formato previo en crates/core/src/telemetry.rs y crates/store/src/records.rs. Sin cambios en estos archivos. |

### Revisión independiente

Tres ejecutores trabajaron en medición Dart, fronteras Dart y dependencias Rust. El coordinador integró los límites, la comparación local, el comando común y el resto de los cambios. Los revisores rastro y phoenix inspeccionaron el código y contrastaron la evidencia del coordinador. Ambos emitieron APTO tras una segunda ronda sobre los cuatro P2 corregidos.

| Hallazgo | Cierre |
|---|---|
| Una capa auxiliar podía reexportar el adaptador | Se revisan también archivos fuera de las carpetas de pantallas. Caso de shared y rutas con mayúsculas. |
| El registro de un grupo de pruebas sumaba la longitud de los casos | Exención del grupo de registro puro en archivos de prueba. Se mide cada caso y se conservan profundidad y grupos con lógica. |
| Se podían abrir canales desde una pantalla | Se detectan tres identificadores de canales y URI file. Los casos permiten teclado y portapapeles. |
| La fachada podía depender del puente en desarrollo | El test falla con esa dependencia y pasa al rechazarla. |

## 4. Revisión de lo construido y pendientes

Hay **dos archivos y dieciséis funciones o callbacks** por encima del máximo. El control mide también los métodos de composición. La longitud da una señal para revisar y no demuestra un fallo funcional.

1. [pulse_screen.dart](../app/lib/features/pulse/pulse_screen.dart) reúne 754 líneas y doce clases. Conviene extraer el formulario y los mensajes, manteniendo la pantalla como dueña del foco y del diálogo. El controlador tiene 500 líneas. Separar validación del estado antes de repetir el patrón en otros indicadores.
2. [pulse_flow_test.dart](../app/integration_test/pulse_flow_test.dart#L146) reúne 699 líneas y una función de 360. Separar confirmación, corrección y reapertura en auxiliares sin repetir toda la preparación por caso. Agrupar futuras regresiones por comportamiento y aprovechar los fixtures de pruebas visuales.
3. [PulsysTheme.dark](../app/lib/design/theme.dart#L39) ocupa 234 líneas. Los métodos build requieren revisar legibilidad y semántica antes de extraer widgets. El adaptador y los modelos rondan 490 líneas cada uno. Evitar que concentren todos los tipos de la etapa 4.

Los controles de dependencias son directos. Los nombres de canal se reconocen por sintaxis y una clase homónima puede generar un falso positivo. Las tres omisiones Rust corresponden a integraciones con requisitos externos. La rama y las referencias quedan locales.

**NO EJECUTADO** en esta preparación — builds móviles, pruebas en emuladores y equipos físicos, TalkBack y VoiceOver. No cambió la UI. La revisión de estructura no certifica esos recorridos ni valida contenido clínico.
