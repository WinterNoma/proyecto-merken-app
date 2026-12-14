# G1 · Saneamiento y arquitectura

**HECHO · segunda ronda validada.** Dividimos por función la composición de pulso, las páginas, el tema, el adaptador y los escenarios de prueba. La operación de pulso v1 conserva sus tipos y ficheros. Corregimos fallos reproducidos mediante respuestas retrasadas y la identidad en el grafo de correcciones. Base y entorno en [G0](G0-auditoria.md).

## G1.1–G1.4 · Cambios y pruebas por autor

- Coordinador — `cargo fmt --all` corrigió solo `crates/core/src/telemetry.rs` y `crates/store/src/records.rs`. `cargo fmt --all -- --check` PASÓ tras reproducir el fallo. Extraje estilos y valores compartidos de `app/lib/design/theme.dart` y la escritura simulada en `app/test/fakes/fake_pulsys_api.dart`. El primer análisis de tema FALLÓ por un condicional sin llaves, corregido antes del siguiente control.
- Sol pulso — `app/lib/features/pulse/` y `app/test/features/pulse_controller_test.dart`. Diálogo, formulario, historial y mensajes separados. Antes de corregir, `G1-pulso-previo.log` FALLÓ en los dos nuevos casos. Una respuesta perdida dejaba editar e iniciar una corrección (intent-1 pasó a intent-3) y un refresco viejo podía sustituir datos recién confirmados. Se conserva el intento hasta resolverlo y se descartan respuestas superadas por consulta.
- Sol páginas — `app/lib/features/{overview/{overview_screen,vital_card},assistant/recommendations_screen,history/history_screen}.dart`, `app/lib/routing/app_shell.dart`. Se mantienen claves y orden de controles.
- Sol plataforma — `app/lib/platform/{pulsys_api,rust_adapter}.dart`, `app/lib/contracts/` y `app/lib/platform/rust_mappers/`. Tipos puros importados y reexportados por PulsysApi, separados de conversiones FRB. La regla de fronteras prohíbe acceso nativo también desde los tipos. No se concedieron excepciones. Las 36 declaraciones públicas se conservaron.
- Sol pruebas — `app/integration_test/pulse_flow_test.dart`, `app/integration_test/support/` y las cuatro suites listadas abajo. Ambos recorridos de integración continúan de principio a fin. Los escenarios históricos conservan su archivo por la restricción sobre mover o borrar, con auxiliares organizados por comportamiento.

En Windows, `F:\Pulsys-local\8610f7a\test-local.ps1` serializa los siguientes comandos desde app/ con un mutex local. Cada fila usa `flutter --no-version-check test --no-pub --reporter expanded` seguido de los argumentos indicados. Las pruebas ya incluidas en el recorrido completo no se suman al total.

| Log | Argumentos | Resultado |
|---|---|---|
| G1-theme | test/fakes/fake_pulsys_api_test.dart test/goldens/body_figure_test.dart test/widget_test.dart | PASÓ 5 |
| G1-paginas | test/widgets/app_shell_test.dart test/widgets/history_screen_test.dart test/goldens/pages_test.dart test/goldens/history_screen_test.dart | PASÓ 31 |
| G1-pruebas | test/widgets/pages_recheck_test.dart test/widgets/pages_revision_test.dart test/widgets/pulse_review_test.dart test/widgets/responsive_pages_test.dart | PASÓ 25 |
| G1-plataforma | test/platform | PASÓ 6 |
| G1-pulso | test/features/pulse_controller_test.dart test/widgets/pulse_screen_test.dart test/widgets/pulse_navigation_test.dart test/goldens/pulse_initial_test.dart | PASÓ 26 |

## G1.5–G1.6 · Fronteras y contratos acordados para G2

- El widget interpreta campos de texto y conserva los editores. El controlador lleva un intento identificado, errores y confirmaciones. PulsysApi reexporta tipos de `app/lib/contracts/`. Solo `platform/` ve FRB o el sistema de archivos. El puente recibe tipos y una sesión opaca. El worker de SQLite conserva la cola de 16 operaciones, la fachada controla el reloj y la conexión pertenece a store. Las reglas y las unidades permanecen en core. El perfil básico no enlaza modelos.
- `RecordInput` lleva clave, `RecordValue` de variante cerrada, measuredAt opcional, nota y replaces opcional. `PreparedRecord` fija hora, raíz, destino, avisos y generación DEMO. `confirm_record` devuelve la preparación actualizada si cambió lo autorizado o un recibo de la transacción con ID, clave, estado y horas. El efecto se deduplica por UUID global y huella versionada. Los valores y unidades son los de [G0](G0-auditoria.md). Los errores recuperables conservan la intención. Una acción definitiva expirada exige revisar el destino.
- `list_records` devuelve lecturas tipadas y sus enlaces. Selección de ganador en la cadena completa, fecha inclusiva de UTC y límite hasta 2.000. La lista efectiva, el detalle con versiones y el estado general son consultas separadas. `status::overview` incluye la evidencia del dato evaluado. El motivo de mayor prioridad conserva su propia fuente. Una medición contextual no tiene categoría de salud.
- `events::raise` exige intención confirmada, mensaje y zona opcionales y los mismos controles de destino y reintento. La ayuda en DEMO advierte el reemplazo antes de guardar el evento real. El recibo solo acredita la operación local. Las operaciones de DEMO y tripulación nunca convierten el perfil único en otro propietario. La exportación se publica en almacenamiento de la aplicación al completar una instantánea coherente.
- Mantener la lectura de pendientes v1 y sus recibos al actualizar. No compartir mensajes de error opacos, cadenas JSON libres ni umbrales con Flutter. Un formulario guiado por variante y una consulta tipada evitan duplicar todo el corte de pulso por indicador.

### Revisión inicial

Astra y Sol aprobaron independientemente la extracción de contratos y mapeos, sin P1/P2. Se identificaron como P3 la coincidencia del cierre con una recuperación en vuelo y la posibilidad de que una llamada al mapeador pasara un destino contradictorio. El llamador actual deriva ambos datos de la misma acción. Se revisarán al ampliar el adaptador. Sol verificó además páginas, estilos y fake de pulso sin hallazgos bloqueantes.

## G1.7 · Revisión de correcciones y recuperación

La prueba inicial del grafo en Rust FALLÓ en tres casos nuevos. La resolución en SQLite dentro de `crates/store/src/record_graph.rs`, `pulse_history.rs` y `records.rs` exige ahora la misma serie, zona canónica e identidad DEMO en cada salto. Se amplió `pulse_tests/history.rs`. El controlador conserva la acción ante un fallo ambiguo. `cargo test -p pulsys-store --locked` PASÓ 75 pruebas en la primera corrección.

`python -B tools/quality/check.py --base 8610f7a631cdf65731e80e35eaf4649e21e5ad2f` PASÓ en la primera ronda. 4 Python, 288 Rust con 3 omitidas, 119 Flutter. Formato Dart sobre 87 archivos, cero diagnósticos, 81 manuales con 35 avisos y cero excesos frente a 18 originales. Registro local `G1-completo.log`. Esta ejecución no cubre las modificaciones de la ronda siguiente.

| Revisión | Contraejemplo y prueba de cierre |
|---|---|
| P1 · flujo de pulso | Cerrar el formulario tras perder la respuesta y volver a entrar con el mismo adaptador podía ofrecer cancelar lo ya enviado. Recuperar el mismo recibo sin otra fila. |
| P2 · controlador | Después de una acción vencida, aprobar el nuevo destino, perder la respuesta y reintentar. No volver a ofrecer el diálogo cancelable tras haber autorizado el guardado. |
| P2 · corrección legada | Un cuello que enlaza a una cabeza no se puede corregir con éxito aparente. Rechazar la raíz no resoluble sin escritura ni salida y aceptar la llegada desordenada válida. |
| P2 heredado de exportación para G2.15 | A, C que reemplaza a B y finalmente B que reemplaza a A. El JSON legado lee la raíz materializada y puede divergir del historial. Resolver al exportar y contrastar el caso. |

La integración usa un AVD nuevo PulsysLocal26 en F: y una imagen SDK local x86_64. La primera invocación conjunta de arranque y configuración fue rechazada por la política de ejecución. El emulador se inició directamente y se configuró desde Ajustes. El comando shell para emitir el aviso de modo avión carecía de permisos y desactivar datos por sí solo dejó Wi-Fi conectado. Tras apagar Wi-Fi en la interfaz se verificó `Active default network: none`, `Wi-Fi is disabled` y `mobile_data=0`. RAM observada en /proc/meminfo de 1.530.892 kB. No se usó ningún AVD con datos del usuario.

### Segunda ronda

- Cuatro casos del adaptador FALLARON antes de la corrección. `test-local.ps1 G1-plataforma-r2 test/platform` PASÓ 10. Al volver a entrar con el mismo adaptador, una acción ambigua se resuelve con su recibo antes de permitir descartarla o sustituirla. El cierre espera las operaciones activas. El mapeador conserva la identidad del destino derivado. Cambios en `rust_adapter.dart`, `pulse_mapper.dart`, `test/fakes/fake_rust_session.dart` y `test/platform/rust_adapter_recovery_test.dart`.
- El caso de destino vencido FALLÓ con una confirmación cancelable tras autorizar el segundo intento. `G1-pulso-r2` con los mismos argumentos de la tabla PASÓ 26. El controlador consume la revisión del destino cuando se aprueba. Cambios en `pulse_controller.dart` y su prueba.
- La corrección cruzada devolvía éxito y la recuperada persistía la raíz B en vez de A. Se revalida la raíz resoluble en la transacción y se conserva el enlace crudo sin crear ciclos. `cargo test -p pulsys-store --locked` PASÓ 76. `cargo clippy -p pulsys-store --all-targets --locked -- -D warnings` y formato PASÓ. El plan de consulta usa índices de historia y enlaces.
- Dos revisiones de almacenamiento (Astra y Sol) y dos del reingreso y ciclo de vida (Astra y Sol) cerraron los P1/P2 en sus ámbitos. Queda un P3 para el adaptador ampliado. Verificar también la clave y el contenido de presentación al cancelar una copia que conserva la instancia del destino. La UI de pulso entrega la acción original.
- Huella de las 56 rutas técnicas evaluadas, incluyendo bibliotecas de plataforma, pulso, tres páginas, tema, integración, tests afectados y cinco fuentes Rust. SHA-256 acumulado con el método de la [etapa 3.5](etapa3-5-calidad-local.md) `242384e4d4ce06a4eed92f12b3531082f463e566707c10e9fa4a86a056423047`. El SHA remoto verificado de G0 fue `da7e886870807954b4bf4202da619d7bc86d154f`.

## Firmas de la primera ampliación de datos

Este es el acuerdo de implementación para G2. Las variantes coinciden con el catálogo de core. El contenido se valida con Measurement y se vuelve a comprobar tras leerlo de SQLite. Los transportes de las pantallas son tipados. Se usan fechas UTC y opcionales reales.

```text
RecordValue
  HeartRate { bpm: f64 }
  BloodPressure { systolic_mm_hg: f64, diastolic_mm_hg: f64 }
  BodyTemperature { celsius: f64 }
  Glucose { mg_dl: f64 }
  Sleep { hours: f64, quality: SleepQuality?, window_start_ms: i64, window_end_ms: i64 }
  Mood { score: u8 }
  OxygenInBlood { percentage: f64 }
  SpaceRadiation { usv_h: f64 }
  DistanceFromEarth { km: f64 }
  Nutrition { kcal: f64 }
  Symptom { body_zone: BodyZone, score: u8, description: String? }

ActionContent
  Record { value: RecordValue, note: String?, replaces: String? }
  Event { kind: EventKind, message: String?, body_zone: BodyZone? }

RecordInput { key, value, measured_at_ms?, note?, replaces? }
EventInput { key, kind, message?, body_zone?, occurred_at_ms? }
ManualDraft { key, at_ms, content: ActionContent }
PreparedAction { key, at_ms, content, target, correction_root_id?, demo_to_replace?, warnings, confirmation }
ManualReceipt { key, entity_id, root_id?, content, at_ms, logged_at_ms, is_demo, outbox_state }
ManualOutcome = NeedsConfirmation(PreparedAction) | Saved(ManualReceipt)
RecordQuery { indicator, body_zone?, from_ms?, to_ms?, limit?, include_superseded }
RecordPoint { record_id, root_id, replaces?, value, note?, source, measured_at_ms, logged_at_ms, is_demo, effective, superseded_by?, future_timestamp }
```

Para un registro, `at_ms` es la hora medida. Para un evento, es la hora de ocurrencia. Ambos usan el reloj de Rust si no se especifica en la entrada. Un evento no tiene raíz de corrección. Las variantes de destino, confirmación, aviso y salida reutilizan la representación de pulso. La representación v1 queda reservada para la recuperación compatible del formulario de pulso. El resto comparte una versión propia. Nunca se sustituye un intento pendiente sin resolver. Las acciones manuales de evento están limitadas a `need_help` y `feeling_report`, como en el contrato del host.

La API del producto ofrece `prepare_record`, `confirm_record`, `prepare_event`, `raise`, `list_records`, `list_events`, `load_scenario`, `clear` y `export_json`. El estado agregado de la misma evaluación llega con `ZoneSnapshot` para evitar atribuir la lectura o las zonas a otra instantánea. La UI usa el primer ID de evidencia para cada valor evaluado y conserva los ID de antecedentes por separado.

## Cierre G1

**HECHO.** `cargo fmt --all -- --check`, `git diff --check` y `python -B tools/quality/check.py --base 8610f7a631cdf65731e80e35eaf4649e21e5ad2f` PASÓ tras R2. Python 4, Rust 289 con 3 omitidas, Flutter 123 con referencias visuales sin modificar. Clippy en ocho crates, 87 archivos Dart con formato y cero diagnósticos de análisis. El control de 81 archivos manuales registró 37 avisos, **cero excesos y cero errores**. Registro `F:\Pulsys-local\8610f7a\G1-cierre.log`.

Desde app/ `flutter --no-version-check test --no-pub --reporter expanded --timeout 10m integration_test/pulse_flow_test.dart -d emulator-5592` PASÓ 2/2. Gradle enlazó las dos ABI y ejecutó en Android API 26 x86_64, Wi-Fi y datos apagados antes y después. Se guardó, confirmó, corrigió y reabrió el adaptador en el mismo proceso. Registro `G1-pulse-device26.log`. **NO EJECUTADO** aún el reinicio del proceso con lectura conservada, la actualización, los lectores físicos ni iOS. Corresponden a G5. No se alteraron umbrales médicos. Próximo paso G2.
