# G5 · Validación de Android, rendimiento y estabilidad

**PARCIAL · En curso.** Se parte de [G4](G4-diseno.md) en `f455facd2d0764758b381525058ba1a5a61d9d98`, con la base de calidad fija en `8610f7a631cdf65731e80e35eaf4649e21e5ad2f`. Todo el trabajo utiliza perfiles ficticios, herramientas locales y dispositivos virtuales aislados. El APK anterior se conservó en G0 y no tiene un SHA de código fuente verificable.

Se comprueban los dos AVD de prueba API 26 y 37, compilación y actualización sobre 1.0.0+1, reanudación tras cierre real, accesibilidad, interacción reversible, latencia y memoria. Se miden también el historial SQLite, el tamaño del APK y la necesidad de dependencias. Se dejan fuera los dispositivos del usuario y los servicios reales. El cierre requiere pruebas del estado integrado y revisión independiente.

## G5.1 · APK local de verificación y primeras pruebas en Android 26

**PASÓ** la compilación de cualificación `G5-release-C.apk`. Se elevó `app/pubspec.yaml` de 1.0.0+1 a 1.0.1+2 para poder verificar una actualización con cambio de versión de Android. La firma de desarrollo es la misma que en el APK anterior. Este primer binario de G5 sirve de referencia antes de optimizar. El de demostración se identifica por separado al cerrar las pruebas.

- **FALLÓ** `flutter --no-version-check build apk --release --no-pub --target-platform=android-arm64,android-x64` tras la integración debug. En Flutter 3.50.0, `--no-pub` omite la generación por variante. El Java generado conservó el complemento de integración que Gradle excluye en release. El revisor independiente de empaquetado reprodujo la explicación en las fuentes del SDK. No se tocó el Java generado ni se eliminó la dependencia de pruebas.
- Se interrumpieron dos resoluciones de paquetes sin acceso al exterior. `flutter --no-version-check pub get --offline --enforce-lockfile` conservó el lock pero `dart pub --verbose check-resolution-up-to-date` aún fallaba al ser el manifiesto más reciente. **PASÓ** `flutter --no-version-check pub get --offline` con las mismas versiones y hash de lock. **PASÓ** la comprobación de resolución posterior. **PASÓ** `flutter --no-version-check build apk --release --target-platform=android-arm64,android-x64` con los accesos HTTP de compilación bloqueados. Gradle tardó 264,1 s incluyendo ambos puentes nativos optimizados. [Secuencia local](../docs/calidad-local.md#alternar-entre-pruebas-y-un-apk-android).
- `aapt dump badging`, `apksigner verify --verbose --print-certs`, `zipalign -c -P 16 -v 4` y lectura de las cabeceras ELF con Python y `zipfile`, **PASÓ** en el previo y esta variante. Seis bibliotecas en total, `libflutter.so`, `libapp.so` y `libpulsys_bridge.so` en arm64-v8a y x86_64. Segmentos de carga y entradas ZIP compatibles con alineación de 16 KiB. Sin complemento de integración dentro del release. Paquete `com.pulsys.app`, mínimo 26, destino 36. Firma v2 de pruebas. Revisor de empaquetado R2 cerró el P2.
- El APK de referencia de G0 pesaba 41.662.041 bytes. Este APK pesa 47.303.615 bytes, SHA-256 `ef31c8d75b34f7cde1d628f33e587f868b090674fd77ce093299a8a352384b53`. El motor mantuvo su tamaño, crecieron los binarios AOT de Dart y Rust, y la figura agregó 624.008 bytes. El paquete contiene las dos ABI para facilitar la prueba común. El grafo móvil deja fuera los motores de IA y voz y el cliente HTTP opcional.

### G5.3–G5.5 · Primera actualización offline

En el AVD exclusivo PulsysLocal26 x86_64, 1080 × 1920, densidad 420, 60 Hz, página de memoria de 4 KiB, 1.530.892 KiB de RAM disponibles para Android según MemTotal. Wi-Fi y datos deshabilitados y sin red predeterminada. Se usaron `adb -s emulator-5592 install -r`, `shell am force-stop com.pulsys.app`, `shell pidof com.pulsys.app`, `shell am start -W -n com.pulsys.app/.MainActivity`, `dumpsys package`, `dumpsys meminfo` y comprobaciones de la interfaz con UIAutomator.

**PASÓ** el guardado de 74,25 bpm con nota ficticia `Offline26` en el APK anterior. Al relanzar cambió el PID 9647 → 10014. El editor anterior mostraba la nota vacía al corregir. La actualización sobre el paquete conservó el UID 10079 y la fecha de instalación y cambió la de actualización. Tras un nuevo cierre forzado se confirmó la desaparición del proceso 11347 y la apertura de 11431. En el nuevo formulario seguían la lectura, `2026-12-14 06:01:09.513 UTC` y la nota original. No se efectuó ninguna reinstalación limpia entre ambas versiones. Registro en `F:\Pulsys-local\8610f7a\G5-upgrade-26.log`.

**FALLÓ** el tiempo de espera de `am start -W` la primera vez tras la actualización. Se agotó a los 10.112 ms y ActivityManager registró el primer dibujo a los 11.012 ms. Se pudo entrar y consultar la lectura. El siguiente inicio tardó 1.454 ms. Se documenta aparte para distinguir instalación y primeros accesos de los siguientes diez arranques por variante.

| Android 26 · diez cierres de proceso y arranques por versión | TotalTime p50 / p95 | PSS p50 / p95 tras leer el pulso en pantalla |
|---|---|---|
| APK previo 1.0.0+1 | 933 / 2.253 ms | 60.186 / 60.598 KiB |
| Primera compilación release 1.0.1+2 | 1.493 / 2.172 ms | 68.410 / 70.942 KiB |

Percentiles por rango más próximo, p95 equivale al máximo con diez observaciones. Se sumó el PSS de los procesos del paquete, uno en estas muestras. La medición es de proceso nuevo con cachés de sistema en estado normal. `TotalTime` mide lo que informa Android hasta mostrar la actividad. La consulta del contenido visible tiene además el coste de UIAutomator. Se midió cada versión en bloque para conservar la actualización ascendente. Las diferencias no aíslan una sola causa. Datos en `G5-cold-old26.jsonl`, `G5-cold-C26.jsonl` y `G5-install-26-activity.log`.

### G5.6 · Primeras pruebas de accesibilidad

El control del filtro en `app/lib/features/history/records/record_history_filters.dart` anunciaba Head sin Body zone. **FALLÓ** la primera prueba de nombre y valor. Ahora `MergeSemantics` reúne decorador y selector. El menú conserva el acceso independiente a cada opción. Se corrigió un identificador de semántica redundante de la prueba que provocó un fallo al terminar la segunda ejecución. **PASÓ** `flutter --no-version-check test --no-pub --reporter expanded test/widgets/accessible_actions_test.dart test/widgets/record_history_test.dart`, 12 casos, incluidos 3 escenarios de accesibilidad en la versión nueva. La repetición usó acciones del árbol semántico para abrir el menú, elegir Head y reintentar el historial de eventos, además de comprobar los blancos táctiles. `dart format` y `dart analyze --fatal-infos` sobre los archivos afectados sin errores. El revisor independiente cerró también el refuerzo de acciones accesibles.

**G5.1 HECHO · G5 PARCIAL.** Continúan la repetición en el otro AVD, las pruebas integradas, las mediciones de perfil y la revisión de las optimizaciones. Dos archivos de pruebas pendientes de integrar reprodujeron un problema al pasar entre filtros vacíos y la pérdida de posición al volver de una ficha con 30 lecturas. El APK de cualificación precede a esas correcciones. **NO VERIFICADO** TalkBack, VoiceOver y hardware físico. **NO EJECUTADO** iOS en este entorno Windows.

### G5.7 y G5.8 · Primeras trazas observadas en Android 26

**FALLÓ** el primer `flutter --no-version-check build apk --profile --target=tool/profile_frames.dart --target-platform=android-x64`. La caché local carecía de `flutter_embedding_profile` y `x86_64_profile` del motor `371f77202a73e8dff57a8b3bff75bca55c090aee`. Un intento de limitar los hosts públicos de Gradle falló al interpretar los separadores de la opción en Windows. Se entrecomilló la opción para el proceso de compilación. La resolución de los artefactos públicos del SDK quedó en la caché local. Los AVD siguieron aislados y las compilaciones posteriores se efectuaron con el bloqueo de red restablecido. Sin servicios de producto ni Actions.

**PASÓ** la compilación y el arranque de `G5-profile-sdk2.apk`, SHA-256 `4022a2d0d64a810074b8f9cabfa778f25a35ff6460e2a43c8fa45db6829cbbb1`. El control `G5-profile-static.apk`, SHA-256 `12a029f5fb597dbed796fe67d3fa7a395ca0da8a7dce72da50b91344abd047f3`, añade `--dart-define=PULSYS_AMBIENT=false`. Ambos usan el lanzamiento normal desde una entrada aislada en `app/tool/profile_frames.dart`, sin tocar el arranque de entrega. Usar solo un emulador con datos de laboratorio. El paquete comparte el almacén de `com.pulsys.app`. Las dos pruebas se ejecutaron en `emulator-5592` sin grabación de pantalla simultánea, en SwiftShader a 60 Hz, con la lectura de 74,25 y sin red. La versión ensayada ya corregía los filtros vacíos y la vuelta directa desde una ficha. Precede a los cambios de editor, pulso y Rust de esta sección.

Se calentaron las tres pestañas con ocho pulsaciones. Después, tres secuencias de ocho destinos con intervalo de 750 ms por control, siete pulsaciones separadas 100 ms y Atrás, apertura del registro de pulso y Atrás, reposo y reanudación. Sincronización por contenido visible con UIAutomator. Las ventanas de navegación incluyen los tiempos sin movimiento entre toques. `adb -s emulator-5592 logcat -v epoch -T 1 -s PulsysMetrics:I flutter:I` conservó las marcas de inicio y fin y los lotes de Flutter. Las trazas se filtraron por PID y etiquetas START/END, quitando las cabeceras y los separadores de sesión ENTER/LEAVE. `python -B tools/performance/frame_summary.py F:/Pulsys-local/8610f7a/G5-original26-trace.log --hz 60` y el mismo comando sobre `G5-static26-trace.log`. Los ficheros `*-raw.txt`, `*-trace.log`, `*-frames.json` y el registro de cada recorrido están en ese directorio.

| Ventana | Finalizaciones de rasterización observadas | Construcción p95 | Ráster p50 / p95 / p99 | De vsync a fin de ráster p95 | Construcción o ráster >16,667 ms |
|---|---:|---:|---:|---:|---:|
| Today 6 s, fondo activo | 178 | 1,271 | 9,842 / 22,643 / 41,116 | 29,290 | 28 |
| Navegación, activo | 530 | 8,606 | 16,681 / 26,235 / 30,249 | 46,395 | 266 |
| Navegación, estático | 399 | 9,005 | 18,461 / 28,718 / 35,553 | 49,986 | 276 |
| Pulsaciones rápidas, activo | 99 | 6,616 | 16,031 / 26,997 / 48,263 | 49,512 | 45 |
| Pulsaciones rápidas, estático | 67 | 7,513 | 19,096 / 27,851 / 37,909 | 48,245 | 54 |
| Pulso, activo | 124 | 2,583 | 11,465 / 35,758 / 64,239 | 62,787 | 34 |
| Pulso, estático | 49 | 4,016 | 16,868 / 51,837 / 86,676 | 81,210 | 26 |

Tiempos en ms. Cero fotogramas observados en las dos ventanas de History en reposo (4 s), fondo de la aplicación (5 s) y Today estático (6 s). En navegación el fondo se detiene al comenzar el movimiento. La variante activa también aporta fotogramas de reposo entre gestos. Las poblaciones difieren y la variación de carga del anfitrión impide deducir de estos dos recorridos que un fondo mejore la navegación. Desactivarlo por sí solo tampoco resolvió el coste del ráster. En la primera ejecución el PSS en KiB pasó de 89.533 en Today a 101.838 tras calentar, 102.982, 103.483 y 104.154 tras cada vuelta, 106.958 tras pulso, 105.592 en segundo plano y 105.738 al volver. Al cerrar no quedaron procesos del paquete. Serie corta, insuficiente para descartar fugas.

Revisión de instrumentación R1 por un agente independiente. Coincidencia íntegra del JSON original con el cálculo repetido. Mismos 261 lotes y 16 marcas entre el bruto y el filtrado. 1.232 finalizaciones en total y 301 fuera de ventanas. Las 266 muestras de navegación que exceden presupuesto en una fase son distintas de las 416 cuyo intervalo total supera 16,667 ms. Falta observación de la presentación de Android y la latencia de entrada. Los huecos de numeración de Flutter pueden ocurrir antes de rasterizar. P3, si logcat pierde un lote entero antes de la captura, el parser carece de un ordinal independiente para detectarlo. P2 pendiente durante esta ronda, cotejar el binario final sin los marcadores de instrumentación, la repetición de perfil y la ejecución completa del banco móvil.

### G5.9 · Historial, estado y memoria de SQLite

**HECHO** para las cargas locales. `crates/store/examples/history_profile.rs` y `history_profile/fixture.rs` preparan una base temporal por tamaño con datos sintéticos a través de `Store::apply_journal_page`. La cierran y reabren antes de medir. Diez consultas por tamaño, 3 calentamientos, 51 muestras y percentiles por rango más próximo. Se comprueban las cantidades, el orden y las versiones pertinentes, y los últimos datos de cuatro series al consultar el estado. Las pruebas puntuales cubren los casos adversos de corrección.

`crates/core/src/effective.rs` conserva la detección de marcas de tiempo futuras y omite el conjunto de visitados cuando la lectura no tiene predecesora. Reserva las raíces por ID, libera el índice de ascendientes antes de calcular los ganadores y conserva una referencia a cada registro ganador. Evita una tabla adicional. Se mantienen los desempates, el aislamiento por serie y procedencia, los ciclos y la raíz propia ante ancestros ausentes. Sin cambios en SQL, esquema, contrato nativo, umbrales ni persistencia de evaluaciones.

**PASÓ** `cargo build --offline --locked --release --package pulsys-store --example history_profile`. Para repetir una ejecución se puede usar `cargo run --offline --locked --release --package pulsys-store --example history_profile`. Windows x86_64, Ryzen 5 5600, SQLite 3.54.1. Diarios de 1.000 raíces con 91 correcciones y de 30.000 con 2.728 correcciones, de 1.077.248 y 28.291.072 bytes. Una prueba anterior que coincidió con el AVD activo fue más lenta. La app se detuvo para las comparaciones siguientes.

- A corresponde al código anterior y al mismo ejemplo. `G5-history-before.exe` SHA-256 `718171f3ddb48d90cbcaa7edaa01162e359c5b3904fffed69e83e5bc6342a339`.
- El primer candidato reservaba la tabla de ganadores por filas. La mediana de los p50 de la consulta de estado a 30.000 raíces bajó de 99,647 a 89,548 ms, pero con muchas revisiones de una sola lectura esa reserva podía quedar ociosa. Los archivos `G5-sql-roots-*.log` pertenecen a ese candidato descartado.
- B corresponde a la solución que se conserva. `G5-history-compact.exe`, SHA-256 `87abc0a622957414eb77d8634e852ff91f7390d1c2cb3b46b5631c35f2565375`. Después de compilar solo se trasladaron dos líneas de instrucciones del ejemplo a este informe.
- **PASÓ** `python -B -u F:/Pulsys-local/8610f7a/G5-sql-compare.py direct` en orden A B B A B A A B. Registros `G5-sql-direct-*-*.log` y `G5-sql-direct.jsonl`. Se consultaron los contadores de máximos del proceso de Windows cada 50 ms hasta la última muestra antes de salir. Incluyen la siembra, todas las operaciones y los dos tamaños. Coinciden los recuentos de las 20 mediciones de cada corrida.

| Mediana por versión en Windows | A | B |
|---|---:|---:|
| Pico de memoria residente, MiB | 67,52 | 64,43 |
| Pico de memoria comprometida, MiB | 64,14 | 61,13 |
| Estado, 1.000 raíces, p50 / p95 ms | 4,021 / 5,849 | 3,433 / 5,270 |
| Estado, 30.000 raíces, p50 / p95 ms | 163,387 / 240,511 | 131,668 / 180,902 |
| Último pulso entre 30.000 raíces, p50 / p95 ms | 0,062 / 0,098 | 0,077 / 0,107 |
| 50 pulsos, p50 / p95 ms | 0,551 / 0,852 | 0,590 / 0,977 |
| 2.000 pulsos, p50 / p95 ms | 23,803 / 34,899 | 24,966 / 36,295 |
| 2.000 presiones efectivas, p50 / p95 ms | 28,846 / 45,513 | 43,481 / 52,566 |

Los cuatro picos de memoria de B quedaron por debajo de los cuatro de A en ambos contadores. Se conserva el cambio por esa evidencia y la eliminación de una tabla completa. **NO VERIFICADO** el ahorro de tiempo. En estado a 30.000 raíces mejoró el p50 en dos pares y empeoró en dos. El anfitrión llegó al 94 % de CPU en una observación. Las consultas indexadas de historial siguen otra ruta y mostraron también una dispersión importante. La consulta de estado todavía recorre el historial y persiste cambios de evaluación. Limitar la lectura por antigüedad perdería ancestros.

**PASÓ** `cargo fmt --all -- --check` con salida 0, `cargo clippy --locked --offline --package pulsys-core --package pulsys-store --all-targets -- -D warnings` y `cargo test --locked --offline --package pulsys-core --package pulsys-store` con 86 y 124 pruebas, 210 en total. Entre ellas `effective_chains`, `indexed_history_matches_effective_set_for_edges_of_correction_graph`, `demo_pulse_edges_cannot_hide_or_join_real_readings`, `symptom_corrections_cannot_cross_zones_or_use_inconsistent_rows` y `out_of_order_corrections_share_the_resolved_root`. Dos revisores independientes de Rust aprobaron el desempate, los casos límite y el uso de referencias. Resueltos el P3 de reserva por filas y el P2 de repetir el banco con el binario vigente.

#### Series móviles con el adaptador real

**PASÓ** `flutter --no-version-check build apk --profile --target=tool/profile_series.dart --target-platform=android-x64`. `G5-series-compact.apk` SHA-256 `8ecd32e17651668561585b4195dd807b8b8ee2b9b0119fd1bed231ecfb000523`. La entrada de prueba `app/tool/profile_series.dart` mide llamadas completas por el adaptador Dart, FRB y SQLite, y mide aparte la reducción de puntos en Dart. En el AVD 26 aislado se instaló con `adb -s emulator-5592 install -r`, seguido de `shell am start -W -n com.pulsys.app/.MainActivity` y `logcat -v epoch -d -s flutter:I`. Cada operación usa 3 calentamientos y 25 muestras con cachés calientes. La evaluación puede escribir durante el calentamiento. Se validaron las lecturas y su orden, los extremos, la última lectura evaluada y 30 puntos dibujables en ambos casos.

| Operación, p50 / p95 en ms | 30 pulsos | 2.000 pulsos |
|---|---:|---:|
| Historial efectivo | 0,742 / 1,890 | 31,368 / 40,761 |
| Estado de zonas | 0,675 / 1,535 | 11,215 / 23,130 |
| Construir PulseTrend | 0,008 / 0,008 | 0,082 / 0,092 |

Se separó la siembra, de 2,737 s y 48,911 s. `G5-series26.log`, `G5-series26-records.txt`, `G5-series26-complete.png` y `G5-series26-after.log` registran los seis grupos, dos VERIFIED, DONE, cierre y limpieza. Tras el cierre no quedó ningún proceso del paquete y `adb -s emulator-5592 shell run-as com.pulsys.app find . -type d -name 'profile-series-*'` no encontró los directorios privados temporales. Es una medición de B en emulador. **NO VERIFICADO** el cambio de memoria o velocidad A/B en un móvil.

**G5.9 HECHO · G5 PARCIAL.** La instrumentación de fotogramas de la sección anterior se integrará al cerrar la verificación de la versión visual final. Continúan los controles de navegación y el segundo AVD.

### G5.6–G5.8 · Estado de los controles y lecturas durante la navegación

Después del APK de cualificación y del hito SQLite se reprodujeron regresiones al completar acciones y consultas en distinto orden. Contraste en `flutter --no-version-check test --no-pub --reporter expanded` desde `app/`. Se amplió el escenario existente si ya representaba el recorrido. Los números de las rondas son ejecuciones superpuestas, sin sumarlas al total de la aplicación.

| Ronda | Fallo demostrado | Resultado al corregirlo |
|---|---|---|
| R1 | **FALLÓ** el cambio de rango entre dos estados vacíos idénticos. Con 30 lecturas y 450 ms de consulta, al volver de la ficha de presión la tarjeta pasó de y = 56 a 1.446. | El selector notifica el rango aunque coincida el estado vacío. Se comprobó la posición del control y el número de consultas. **PASÓ** la primera tanda de 54 pruebas. |
| R2 | **FALLÓ** la misma vuelta sin cambios desde Pulso. La tarjeta bajó de y = 56 a 1.274. | El adaptador Dart distingue el último recibo en memoria de una recuperación que pasó por confirmación. La pantalla avisa de un guardado o de un resultado incierto. Repetir un recibo idempotente no implica otra escritura nativa. **PASÓ** la ampliación a 84 pruebas. |
| R3 | **FALLÓ** cancelar Añadir en la ficha y volver, cruzar un límite temporal sin escribir y pulsar Atrás en el mismo fotograma que Guardar. Se llegó a persistir 78 sin que Today lo mostrara. | `PopEntry` se actualiza al recibir el estado del controlador. Las visitas anidadas propagan los avisos, incluidos los tardíos. Sin escritura se recalculan el estado de Rust y la ventana en memoria. **FALLÓ** una compilación por inferencia de `ValueListenable`, resuelta con `ValueNotifier<bool>`. **PASÓ** la batería de 100 casos. |
| R4 | **FALLÓ** la vuelta tras corregir una fila intermedia, una lectura que vencía durante su consulta, la recuperación de la opción DEMO tras un fallo de comprobación del vacío y la exposición semántica de la lectura anterior durante la sustitución. | La consulta toma la hora al filtrar. Se vuelve a comprobar un vacío dudoso. Se conserva la geometría al recargar, con el contenido anterior fuera del tacto y la semántica. Se comprobó la fila vecina sin desplazar de nuevo la lista. **PASÓ** la batería de 102 casos. |
| R5 | **FALLÓ** el deslizamiento al cubrir también el PageView. Cancelar Feeling excluía del foco al botón de entrada. | La protección se aplica dentro de cada página y el gesto se conserva en el contenedor. El editor de eventos comunica cambios con el mismo mecanismo. **PASÓ** la batería de 110 casos. |
| R6 | **FALLÓ** la superposición de consultas. Reintentar o volver sin guardar de Need help durante el refresco permitía volver a anunciar 70 bpm tras corregir a 78. | Retry queda deshabilitado mientras se consulta. La petición más reciente hereda la protección todavía activa. Se comprobó un solo guardado, 78 al finalizar, ausencia de 70 en el árbol accesible y ningún evento registrado. Ambos revisores cerraron los P2 de la revisión vigente. **PASÓ** la batería de 115 casos, incluido el cambio de reposo del fondo descrito más adelante. |

El primer intento de prueba de corrección no avanzó el reloj simulado hasta completar la preparación. Dos intentos posteriores compararon también la coordenada X durante la salida horizontal de la ruta. A 380 ms se midió x = 15,7 frente a 16 e y = 56 en ambas, con diferencias menores al acercarse al cierre. La prueba final avanza la latencia simulada por operación, inspecciona Y justo antes de que responda la consulta y verifica ambas coordenadas una vez completada la transición. Mantiene el gesto para cambiar de pestaña durante la espera. Registros `G5-history-*.log` y `G5-visit-*.log`, desde los fallos hasta `G5-visit-R6-green.log`.

El alcance comprende `app/lib/routing/`, `design/surface.dart`, `features/history/`, `features/overview/overview_controller.dart`, `features/pulse/`, `features/records/`, `features/events/event_screen.dart`, `contracts/pulse_types.dart` y `platform/rust_adapter.dart`. Los auxiliares internos `AppPageSlot`, `PulsysRefreshCover` y `observeHistoryVisit` gestionan estado, presentación y ciclo de vida. Sin cambios de comandos, catálogos o firmas nativas. El cambio de procedencia del recibo de pulso pertenece a Dart. El adaptador, su consumidor y el caso de confirmación con respuesta perdida se verificaron juntos.

La última tanda usó como argumentos `test/widgets/shell_transitions_test.dart test/widgets/history_screen_test.dart test/widgets/pages_revision_test.dart test/widgets/app_shell_test.dart test/widgets/pulse_screen_test.dart test/widgets/record_history_test.dart test/platform/rust_adapter_recovery_test.dart test/widgets/pulse_navigation_test.dart test/widgets/record_form_test.dart test/widgets/accessible_actions_test.dart test/widgets/pages_recheck_test.dart test/widgets/ambient_motion_test.dart`. El auxiliar de la prueba de historial en `test/widgets/record_history/controlled_record_journal.dart` admite el mismo reloj que el diario fingido. Las dos revisiones independientes fueron de solo lectura y se centraron en los hallazgos abiertos y cambios posteriores.

### Frecuencia de reposo, gesto activo y coste de presentación

Las mediciones de Today justificaron limitar el dibujo de `app/lib/design/ambient_field.dart` a cada tercer intervalo en reposo (102 ms), sin cambiar la velocidad del movimiento. Durante la presión, la respuesta al soltar y el impulso de la ficha permanece el intervalo de 34 ms. El temporizador sigue despertando cada 34 ms cuando está activo. Se pausa al salir de Today, durante el desplazamiento entre páginas, al abrir otra ruta, en segundo plano y con movimiento reducido. **FALLÓ** la prueba ampliada en `ambient_motion_test.dart` en la versión de partida. En dos intervalos de 670 ms notificó 20 veces tanto en reposo como al pulsar. Ahora comprueba la diferencia de actividad, conserva la prueba geométrica intermedia y exige cero actualizaciones con movimiento reducido. La mejora medida es de trabajo gráfico en reposo. **NO VERIFICADO** ahorro de energía.

**PASÓ** `python -B -m unittest discover -s tools/performance -v` con 8 casos. También `ruff check --no-cache tools/performance` y `ruff format --no-cache --check tools/performance`, dos archivos. La herramienta exige un solo proceso por captura y rechaza filas corruptas, duplicadas o marcas incompatibles. Los contadores no demuestran el instante de presentación de cada fotograma en la pantalla.

Usando `flutter --no-version-check build apk --profile --target=tool/profile_frames.dart --target-platform=android-x64` y la misma lectura de 74,25 bpm:

- A, `G5-profile-nav.apk`, SHA-256 `1be2630064bf0277c47dd6541c580a448fd21c1850fb195a5c1390d94ec3dedd`, incluye los arreglos de posición y de gestos hasta R5. Conserva la frecuencia de reposo anterior.
- B, `G5-profile-final.apk`, SHA-256 `b307a612d7c17e269cbbc68f9e9330829ac980ecf38294fe0c49cf7d715021b8`, incluye R6 y la extracción del bloque de avisos. Las dos versiones comparten el mismo puente nativo. El control intermedio `G5-profile-adaptive.apk` de SwiftShader, SHA-256 `9c4283e01d5856700f271c07cb22bcc2cc5db68519bfdbf285a8394be5347e8a`, precede a la extracción del bloque de avisos.

En la comparación inicial sin GPU del anfitrión, los 6 s de Today pasaron de 177 a 59 finalizaciones. En las tres secuencias de navegación hubo 249 de 515 y 293 de 394 por encima de presupuesto en alguna fase. El p95 de ráster pasó de 32,043 a 42,288 ms. El emulador seguía mostrando tirones con SwiftShader. En las pulsaciones rápidas el anfitrión tampoco consiguió sostener todos los intervalos programados. Los registros son `G5-nav26` y `G5-adaptive26`.

Se apagó ese AVD y se inició el mismo disco de pruebas con `emulator -avd PulsysLocal26 -port 5592 -no-window -no-audio -no-snapshot -no-boot-anim -gpu host -no-metrics -camera-back none -camera-front none`. Se confirmó OpenGL ES Translator sobre Radeon RX 9070 XT, 60 Hz, mismo tamaño y densidad, sin Wi-Fi, sin datos y sin red predeterminada. El emulador avisó que ignoraba el proxy sin servicio. El aislamiento se comprueba en Android. Flutter generó un aviso de obsolescencia al arrancar en este AVD. El manifiesto de la aplicación no define una exclusión de Impeller.

El segundo recorrido alternó A B B A sin grabar vídeo. Tras ocho pulsaciones de calentamiento, se midieron ventanas individuales con marcas `PulsysMetrics` alrededor de cada cambio de pestaña (objetivo de 360 ms desde el inicio del toque antes de solicitar la marca de fin, 800 ms entre destinos). Se incluyeron la cápsula, la liberación y las pulsaciones repetidas. Hay 32 transiciones por variante. El script de laboratorio `F:/Pulsys-local/8610f7a/G5-gpu26-profile.py` reproduce la secuencia en ese AVD. Los sufijos de ejecución fueron `G5-gpu26-old1`, `new1`, `new2`, `old2`. Se comprobó cada lote contra el bruto y cada JSON contra el parser. `G5-gpu26-pairs.json` agrupa las muestras por fase y versión antes de calcular percentiles.

| Fase y versión, emulador con GPU | Muestras | Construcción p95 ms | Ráster p50 / p95 / p99 ms | Total p95 ms | Fuera de presupuesto de fase |
|---|---:|---:|---:|---:|---:|
| Today en reposo A | 355 | 0,585 | 2,366 / 3,486 / 4,757 | 9,185 | 0 |
| Today en reposo B | 118 | 0,560 | 2,759 / 3,660 / 4,305 | 6,753 | 0 |
| Transiciones A | 608 | 5,996 | 3,284 / 6,365 / 8,572 | 12,724 | 3 |
| Transiciones B | 587 | 6,615 | 3,628 / 13,656 / 20,212 | 23,126 | 20 |
| Mantener la cápsula A | 232 | 1,579 | 3,397 / 6,122 / 7,800 | 11,038 | 0 |
| Mantener la cápsula B | 224 | 2,297 | 3,662 / 6,157 / 7,425 | 10,452 | 0 |
| Soltar A | 173 | 1,776 | 3,436 / 6,669 / 19,989 | 11,993 | 3 |
| Soltar B | 132 | 2,118 | 2,616 / 5,286 / 6,004 | 9,684 | 0 |
| Pulsaciones rápidas A | 203 | 7,608 | 5,479 / 22,284 / 58,879 | 44,199 | 39 |
| Pulsaciones rápidas B | 166 | 6,816 | 3,623 / 6,999 / 15,011 | 14,817 | 1 |

En History en reposo ambas versiones registraron cero fotogramas. Today pasó de 29,41 a 9,77 finalizaciones por segundo en reposo. Se comprobó que se conservaran los límites de la cápsula y la barra inferior. El empeoramiento agregado de las transiciones merece cautela. Los 20 excesos de B se concentraron en dos de las 32 ventanas. Nueve coincidieron con la tercera transición del primer recorrido hacia Recommendations y once con la primera hacia History del segundo. El uso de CPU total de Windows en esas ventanas fue del 65,77 % y 79,31 %. Las otras 30 no superaron el presupuesto de fase. Los tres excesos de A fueron al volver a Today en su ventana 16. El coste del anfitrión es una posible influencia y no explica por sí solo la diferencia. No se acredita una mejora general de FPS ni un objetivo de 60 FPS en hardware móvil.

### Validación del conjunto de cambios

**PASÓ** `cargo fmt --all -- --check` y `python -B tools/quality/check.py --base 8610f7a631cdf65731e80e35eaf4649e21e5ad2f`. La primera ejecución integrada registró 4 pruebas Python, 388 Rust con 3 omitidas y 249 Flutter. Hubo 81 avisos de tamaño y ningún exceso. Se separó la presentación de estado en `AppShell`, se extrajo la interacción de corrección de ánimo de `record_history_test.dart` y se compartió la preparación del pulso desde `test/support/overview_fixture.dart`. Se revisó independientemente la conservación de datos, tiempos y verificaciones.

**PASÓ** la repetición integrada tras las extracciones, mismos conteos, Clippy del workspace con `--all-targets --locked -- -D warnings`, 191 archivos Dart formateados sin cambios, `dart analyze --fatal-infos` sin diagnósticos y 78 avisos de tamaño sin errores ni excesos. `G5-complete.log` y `G5-complete-fmt.log`. Las tres omisiones de Rust corresponden a dos pruebas en vivo del servicio externo y a una prueba de un paquete local de voz, ajeno a esta etapa. **NO EJECUTADO** ese servicio ni el motor de voz. Las ocho comprobaciones del lector de métricas se ejecutaron aparte. Sin cambios en las excepciones de calidad.

### G5.10 · Paquete de demostración y dependencias

**PASÓ** `flutter --no-version-check build apk --release --target-platform=android-arm64,android-x64` desde `app/`. Binario de demostración `F:/Pulsys-local/8610f7a/Pulsys-1.0.1-2-demo.apk` de 47.303.487 bytes (45,11 MiB), SHA-256 `0bcb850777122ed53ee50a094c997e9543acf6137567fa65105ba6c47cc17ba5`. Versión Android 1.0.1+2, SDK mínimo 26, destino 36, compilación 37. La firma de desarrollo v2 coincide con la versión previa. Es para pruebas locales. **NO APLICA** firma de distribución o subida a tienda.

**PASÓ** `aapt dump badging`, `apksigner verify --verbose --print-certs`, `zipalign -c -P 16 -v 4` de Android Build Tools 36 y lectura de las cabeceras ELF de las seis bibliotecas sin extraer datos al dispositivo. Los segmentos de Rust tienen alineación de 16 KiB y los del motor y la aplicación de 64 KiB. Java advirtió del acceso nativo de Conscrypt al ejecutar apksigner y la verificación terminó con código 0. ZIP íntegro, 75 entradas, sin nombres duplicados y sin marcadores `PULSYS_FRAMES_V1`, `PULSYS_SERIES` ni modelos incorporados en la entrega. El binario de perfil de fotogramas y el de series contienen cada uno su marcador. En ambos ABI cambiaron las huellas de la aplicación y de Rust respecto a la cualificación. El manifiesto de entrega no solicita permisos de Internet, micrófono o cámara.

| Contribución al APK en bytes, ambas ABI | 1.0.0+1 | 1.0.1+2 final |
|---|---:|---:|
| libflutter.so | 23.813.440 | 23.813.440 |
| libapp.so | 10.946.480 | 13.698.992 |
| libpulsys_bridge.so | 6.201.352 | 8.450.568 |
| Recursos de Flutter | 358.377 | 986.013 |
| DEX | 239.876 | 245.090 |
| Otros archivos, estructura y firma | 102.516 | 109.384 |
| Total | 41.662.041 | 47.303.487 |

El incremento del paquete completo fue de 5.641.446 bytes (13,54 %). La mayor parte corresponde al código de Dart y Rust para las dos arquitecturas. La figura aporta 624.008 bytes. **PASÓ** `dart pub deps --json` con ocho dependencias directas y seis de desarrollo, y `cargo tree --offline --locked --package pulsys-bridge --target aarch64-linux-android --edges normal --prefix none` con 90 nombres de crates distintos contando el puente. Se mantienen las bibliotecas de presentación, localización, serialización y enlace nativo. `pulsys-sync` queda sin cliente HTTP, IA ni voz. Sin cambios de dependencias ni locks en G5. Los iconos Cupertino permanecen en el manifiesto de Flutter. No se encontró uso directo desde la aplicación y su fuente reducida cuesta 532 bytes. Evidencias en los ficheros `*-analysis.json`, `*.size.json`, `*-inspect.log`, `G5-mobile-tree.txt` y `G5-dart-deps.json` del directorio de laboratorio.

**Revisión de la versión final.** La revisión independiente de empaquetado repitió la inspección de firma, SHA, ABI y seis ELF sobre el archivo entregado. Sin IntegrationTestPlugin ni modelo. La revisión de instrumentación volvió a calcular las huellas de los cuatro binarios y los resultados desde las trazas A B B A y de series. P2 de ambas revisiones cerrados. El contador de lotes permite detectar discontinuidades una vez que hay datos. Queda como P3 la ausencia de evidencia de un lote que se perdiera íntegramente antes de su primera escritura. No se rellenan huecos con ceros.

### G5.3, G5.5–8 · Recorrido de la entrega en API 26

**PASÓ** `adb -s emulator-5592 install -r Pulsys-1.0.1-2-demo.apk` sobre la variante de cualificación del mismo código 2 con aceleración del anfitrión. Se conservaron UID 10079, fecha de instalación y lectura de 74,25 bpm. La actualización con salto de versión se documentó antes. El primer `am start -W` registró 700 ms. Diez ciclos de `am force-stop com.pulsys.app`, comprobación de ausencia del PID, inicio y lectura de `dumpsys meminfo` dieron los siguientes resultados. Cada percentil es el valor observado por rango, con n = 10 el p95 coincide con el máximo.

| Métrica en x86_64, GPU host | Mínimo | p50 | p95 |
|---|---:|---:|---:|
| TotalTime de Android (ms) | 294 | 378 | 461 |
| Confirmación externa de la interfaz, incluye XML (ms) | 1.602 | 1.699 | 1.784 |
| PSS total del proceso recién abierto (KiB) | 64.108 | 64.885 | 69.575 |

**PASÓ** otro cierre con PID 11037 ausente antes de iniciar el 11147. El detalle conservó el instante original `2026-12-14 06:01:09.513 UTC` y el editor mostró `Offline26`. Archivos `G5-final-cold26.{log,jsonl}`, `G5-release26-{review,open,explore}.log` del laboratorio. Los arranques con SwiftShader y GPU del anfitrión pertenecen a entornos diferentes. **NO VERIFICADO** efecto aislado de las optimizaciones sobre el arranque o la autonomía de un teléfono.

**PASÓ** el recorrido de gestos y controles con el APK final. Se usaron `adb shell input`, eventos de puntero del emulador, `uiautomator dump`, `dumpsys input_method`, capturas y `adb emu screenrecord`. Las mediciones corresponden a los rectángulos accesibles en píxeles del AVD de 1080 × 1920.

- Al alternar las tres páginas con botones, pulsaciones repetidas, gestos en ambos sentidos y Atrás, permanecieron fijas las tres zonas de la barra inferior en x de 0 a 405, 405 a 675 y 675 a 1080, y de 1668 a 1794 en y. Soltar fuera de History canceló el gesto. Invertir y soltar tras una pausa con desplazamiento neto del 39 % volvió a Today y con el 63 % llegó a Recommendations.
- Mantener, soltar y cancelar la cápsula conservó el rectángulo `[291,1413][789,1608]` y los de Type, Feeling, el aviso y la barra. La vista previa comunica que la voz está desactivada. Se abrió y cerró la ficha Head y se comprobó el retorno a Today.
- En Pulse se introdujo 201 como valor ficticio para activar la confirmación. Al cerrar el teclado se recuperaron los rectángulos de entrada `[84,914][996,1045]` y de Save `[84,1583][996,1709]`. Pulsación mantenida, Cancel y una segunda salida con Atrás conservaron la edición sin reabrir el teclado ni guardar el dato. Al salir, Today mantuvo la lectura anterior.
- En el recorrido libre, Need help conservó el texto al elegir Keep editing y lo descartó con Discard draft. Event history confirmó que ambas listas seguían vacías. Se recorrieron Profile, la vista previa de Report y la vista Crew desconectada, volviendo a Today sin publicar ni enviar información.

Se conservaron ocho pares de MP4 de 540 × 960 sin audio. Prefijos `G5-pre26-` y `G5-release26-`, nombres `nav-dock`, `nav-return`, `nav-turn`, `nav-swipe`, `nav-dock-cancel`, `body`, `mic` y `pulse`. En los dos últimos el prefijo previo es `G5-pre26-verified-`. **PASÓ** verificación con ffprobe e inspección de fotogramas de las maniobras. Capturas `G5-release26-*.png`. **FALLÓ** la primera automatización al confundir el título de Recommendations con la pestaña, esperar cambio de página en una inversión corta y leer como teclado visible una vista IME aún creada pero oculta. Se usaron la selección y posición del botón, la distancia neta y el estado real de entrada. Se repitieron las maniobras afectadas. Pendientes de contraste la lista larga con filtro, la segunda imagen de Android y la revisión del conjunto.

### G5.7 · Retorno del editor con 30 filas visibles en la tabla

**FALLÓ** el recorrido en `G5-release-C.apk`. Se añadieron a la lectura original otras 29 sintéticas por la interfaz, de 71,11 a 71,39 bpm. Cada envío obtuvo su propio recibo y se volvió a abrir el proceso. En History se cambió de 24 h a 6 h y se desplazó la lista seis veces hasta los indicadores. Se abrió Pressure → Add reading, se salió sin editar con dos pulsaciones de Atrás y se repitió la vuelta desde Pulse. La tarjeta de Pressure partió del centro y = 975 px y en ambos regresos quedó fuera de pantalla. Se veían las filas intermedias del gráfico. Para retomar la prueba hicieron falta tres desplazamientos cada vez. El filtro sí se conservó.

**PASÓ** el mismo recorrido sobre los mismos datos en `Pulsys-1.0.1-2-demo.apk`. El área táctil de Pressure permaneció en `[42,886][1038,1067]` antes y después de abrir y cancelar el formulario, entrar y salir de Pulse y pasar por Today. Al subir de nuevo hasta el selector, 6 h continuaba seleccionado. Las pruebas de widgets descritas en R1–R6 controlan además el orden y la demora de las respuestas. No se utilizó la duración de los vídeos como medida de velocidad.

[Inicio](G5-android/historial-inicio.png) · [Regreso anterior](G5-android/historial-antes.png) · [Regreso corregido](G5-android/historial-despues.png) · [Comparación en paralelo](G5-android/historial.mp4). El vídeo presenta los primeros 6,6 s de cada recorrido a velocidad real y con rótulos, 198 fotogramas verificados por ffprobe. Grabaciones completas `G5-{pre,release}26-history.mp4` en el laboratorio. Captura con ADB, UIAutomator y FFmpeg como en la prueba anterior. Ficheros `G5-history26-setup.log`, `G5-load26.log`, `G5-prepare-history26.log` y `G5-history26-{previous,final}.log`. El primer intento del guion final abortó al no cargar las funciones locales, antes de ejecutar la instalación. Se repitió con el guion completo.

### G5.8 · Recursos durante navegación repetida

**PASÓ** la prueba del APK final con treinta lecturas sintéticas en API 26, sin grabar vídeo. En cada una de diez vueltas se pulsaron ocho destinos de las tres pestañas a intervalos de 560 ms, se entró en Pulse y se salió con Atrás. En cada retorno se verificaron la selección y los rectángulos de la barra en el árbol accesible. Para el PID 16656 se consultaron `adb shell ps -A`, `adb shell pidof com.pulsys.app` y `adb shell dumpsys meminfo 16656`. Se comprobó la reanudación tras Home y el cierre de todos los procesos del paquete tras `am force-stop`. Datos en `G5-release26-memory.{log,jsonl}`.

| PSS y heaps en KiB | Inicio | Vuelta 1 | Vuelta 5 | Vuelta 7 | Vuelta 10 | Segundo plano | Reanudación |
|---|---:|---:|---:|---:|---:|---:|---:|
| PSS total | 64.844 | 82.330 | 86.728 | 87.448 | 87.956 | 86.841 | 86.854 |
| Heap nativo | 13.324 | 19.868 | 20.092 | 20.288 | 20.112 | 20.100 | 19.988 |
| Heap Java | 1.468 | 2.188 | 2.160 | 2.160 | 2.184 | 1.216 | 1.348 |

La primera vuelta concentra el 76 % del aumento de PSS hasta la décima. Entre vueltas 7 y 10 el aumento neto fue de 508 KiB. Se mantuvo el mismo proceso durante 95,4 s. La revisión independiente focal no encontró P1/P2. Revisó las tres páginas conservadas, el desmontaje de Pulse y del registro de Atrás, foco, listeners y temporizadores, la sesión nativa y el tope de 16 trabajos. Una respuesta en curso puede retener temporalmente el controlador hasta que se complete. Las consultas de Pulse tienen un límite de 50 filas para esta vista. **NO VERIFICADO** el comportamiento durante horas o la ausencia de fugas lentas. El PSS no permite atribuir el incremento a instancias específicas ni conocer toda la memoria de la GPU.

**PASÓ** `pwsh -NoProfile -File app/integration_test/android_back_test.ps1 -Serial emulator-5592`. Con Today seleccionado, la tecla Atrás de Android dejó en primer plano NexusLauncher y Pulsys en segundo plano.

### G5.2 y G5.6 · Integración y accesibilidad de Recommendations

Desde `app/` **PASÓ** `flutter --no-version-check pub get --offline` para volver a debug. Se regeneró IntegrationTestPlugin y se conservó el lock. Cada prueba usó almacenamiento temporal privado y bloqueó el cliente HTTP. Se comprobó Android en modo avión con Wi-Fi y datos desactivados y sin red predeterminada.

**FALLÓ** la integración de Pulse en API 26 al contar dos widgets con el aviso de orientación. El paginador conserva Today y Recommendations. El buscador de texto global y luego `bySemanticsLabel` contaron ambos objetos. El segundo inspeccionaba la semántica de cada objeto de render, incluso de aquellos fuera del árbol accesible. Se amplió el recorrido de `app/integration_test/support/pulse_ui_flow.dart` y `pulse_flow_driver.dart`. El código de producto de la entrega conserva su contenido.

La revisión R1 encontró un P2 en la posible aceptación de un nodo de otro aviso u oculto por su contenedor y un P3 en permitir que la prueba recentrase el paginador. El recorrido comprueba el único texto en Recommendations, lo revela solo con el desplazamiento vertical y verifica la selección, el hit test, la identidad del único nodo de esa etiqueta y la visibilidad de él y de sus ancestros. **FALLÓ como se esperaba** al envolver el aviso en un contenedor semántico oculto con hijos explícitos, manteniendo visible el texto. El nodo 227 con `isHidden` produjo el rechazo en la línea 49. Se restauró el original de `health_recommendations.dart`, SHA-256 `102f6d9dc8775c669bde3f4a333ce9afb195b2645d459d1cc59954188a3b4536`. Registros `G5-26-pulse-{finder-red,finder-semantics,tree,hidden}.log`.

R2 verificó la corrección y el fallo intencional. Condicionó el cierre a los recorridos con la fuente restaurada y al análisis. **PASÓ** `dart format --output=none --set-exit-if-changed .`, `dart analyze --fatal-infos` y `dart tool/quality.dart 8610f7a631cdf65731e80e35eaf4649e21e5ad2f`. 191 archivos sin cambios, 78 avisos y cero errores o excesos. `G5-integration-dart.log`.

### G5.3–G5.5 · Segunda imagen de Android

Se utilizó `PulsysLocal37`, serie `emulator-5594`, Android 17 API 37, imagen local `android-37.1/google_apis_playstore_ps16k/x86_64`, 1440 × 3120, 560 dpi y frecuencia activa de 60 Hz. `adb shell getconf PAGE_SIZE` devolvió 16.384. El emulador elevó la RAM a 4 GiB y `/proc/meminfo` dio 4.009.240 KiB. WHPX, OpenGL ES 3.1 traducido a Radeon RX 9070 XT. El primer arranque del sistema virtual duró 113,8 s. **NO VERIFICADO** el consumo o la velocidad en arm64 físico.

Antes de instalar Pulsys, `svc data disable` dejó el ajuste global en 1 en esta imagen aun con modo avión activo. Se fijó `mobile_data` en 0 en el AVD de laboratorio y se verificó con `settings get global`, `dumpsys wifi` y `dumpsys connectivity` que Wi-Fi estuviera desactivado y no hubiera red predeterminada. El emulador puede ignorar su opción de proxy. Se comprobó el estado real de Android. Incorporar la app desde un paquete anterior, reiniciar el proceso y actualizar se hizo con ADB, sin limpiar su almacén.

**PASÓ** la instalación local de `previo-app-release.apk`, 1.0.0+1. UID de laboratorio 10229. Se introdujeron 74,25 bpm y `Offline37`. El recibo local indicó sincronización pendiente. `am force-stop` dejó sin PID al paquete y al iniciarlo pasó de 4561 a 4948. La tarjeta mantuvo la lectura. En el editor de la versión antigua la nota se mostraba vacía. El guion se adaptó al título Save reading presente en la versión antigua. **FALLÓ** la conexión local a ADB durante una consulta del entorno y en la primera serie de arranques, tras cuatro muestras. Se comprobó la recuperación de ambos AVD y se repitió la serie completa con un único emulador activo. Las cuatro observaciones de `G5-cold-old37.jsonl` se excluyeron.

**PASÓ** actualización directa `adb -s emulator-5594 install -r Pulsys-1.0.1-2-demo.apk` sobre la versión 1.0.0+1. Se mantuvieron `appId=10229` y `firstInstallTime=2026-12-14 04:32:07`. Android cambió el código de 1 a 2 y la hora de actualización a 04:39:53. El proceso 6880 terminó y el nuevo 7018 tardó 1.307 ms en mostrar la actividad. Tras forzar otro cierre y comprobar que no había PID, el 7164 arrancó en 1.029 ms. El detalle mostraba `74.25 bpm` y `2026-12-14 07:32:44.720 UTC`. Al abrir la corrección se recuperó `Offline37`. [Antes de actualizar](G5-android/antes-37.png) y [tras actualizar](G5-android/despues-37.png), misma lectura y mismo tamaño de pantalla.

| API 37, diez arranques de proceso por versión | TotalTime p50 / p95, ms | Consulta visual con XML p50 / p95, ms | PSS p50 / p95, KiB |
|---|---:|---:|---:|
| Anterior | 836 / 1.337 | 3.641 / 3.926 | 74.553 / 76.205 |
| APK de entrega | 856 / 1.803 | 3.352 / 4.963 | 75.771 / 77.777 |

**PASÓ** comprobación de diez PID nuevos distintos por grupo y del indicador de pulso en cada arranque. Mismo método de rango que en API 26. La mediana de TotalTime subió 20 ms y la de PSS 1.218 KiB. El p95 de lanzamiento subió 466 ms y en esta serie equivale al máximo. Las versiones se instalaron en orden ascendente sobre la misma base. Los dos grupos no permiten aislar variación de carga del PC. **PASÓ** `pwsh -NoProfile -File app/integration_test/android_back_test.ps1 -Serial emulator-5594`, con NexusLauncher en primer plano tras Atrás. Registros `G5-{system37,install37,original37,original37-cold,cold-prev37,upgrade37,back-37}.log`, series `G5-cold-{prev,final}37.jsonl`, captura `G5-release37-note.png`.

**PASÓ** la repetición en API 26 con la comprobación reforzada. 1 integración de diario, 1 de tripulación y 2 de Pulse. Se reinstaló la entrega sin datos tras las pruebas, porque el ejecutor de integración retira su propio paquete al finalizar. Esta instalación final queda fuera de las pruebas de actualización. Se cerró el AVD 26. En el siguiente hito se verifica el mismo control en API 37 antes de incorporar las dos modificaciones de soporte de integración.

### G5.6 · Texto aumentado y movimiento reducido en Android

**PASÓ** recorrido en el binario de entrega sobre API 37 con la lectura de la actualización. En el AVD de prueba se usaron `adb -s emulator-5594 shell settings put system font_scale 2.0` y los ajustes globales `animator_duration_scale`, `transition_animation_scale` y `window_animation_scale` a 0. Se comprobaron por lectura los valores iniciales y su restauración exacta al terminar. `G5-a11y37.log` y capturas `G5-access37-*.png`.

- En [Today](G5-android/texto-2x-inicio.png) la cabecera y la navegación se repartieron en dos filas. Las pestañas conservaban los límites `[0,2644][720,2840]`, `[720,2644][1440,2840]` y `[0,2840][1440,3036]` al cambiar de página. No se exigió que la posición con texto normal y con texto ampliado coincidiera.
- El filtro de 6 h de History, la lectura y el gráfico se alcanzaron mediante desplazamiento. En [Recommendations](G5-android/texto-2x-aviso.png) se encontró exactamente un aviso de orientación en el árbol de Android, en `[112,1699][1328,1944]`. En el recorrido se usaron las pestañas y Atrás para llegar de nuevo a Today.
- Se localizó la lectura de Pulse desplazando la pantalla, se abrió la ficha y se llegó a [Save reading](G5-android/texto-2x-guardar.png) en `[112,2132][1328,2349]`. Se volvió sin guardar. Las etiquetas, la unidad, la indicación UTC y las ayudas resultaron legibles en las capturas revisadas. **NO EJECUTADO** recorrido con TalkBack o VoiceOver. Las consultas de UIAutomator y la semántica de Flutter no demuestran el comportamiento de un lector real.

### G5.7–8 · Perfil de la segunda imagen

**PASÓ** la ejecución offline del mismo perfil final B con 74,25 bpm en API 37. Android registró en logcat `Using the Impeller rendering backend (OpenGLES)` con los PID 8968 y 9622. La imagen usa 4,49 millones de píxeles. La cadencia de 60 Hz deja 16,667 ms por fase. Se calentaron las tres pestañas, se hicieron tres series de ocho cambios, se probó una ráfaga seguida de Atrás, se abrió y cerró Pulse y se envió la aplicación al fondo. La ventana de ráfaga incluye comprobaciones de UIAutomator y el retorno. Los siete toques previstos a 100 ms se iniciaron en 0, 242, 452, 678, 846, 974 y 1.149 ms por el coste del control externo. Se consultaron las trazas con `python -B tools/performance/frame_summary.py <traza> --hz 60`. Datos en `G5-profile37.log`, `G5-reduced37.log` y sus respectivos `-raw.txt`, `-trace.log` y `-frames.json`.

| Fase | Fotogramas | Construcción p95 (ms) | Ráster p95 (ms) | Total p95 (ms) | Exceso en construcción o ráster |
|---|---:|---:|---:|---:|---:|
| Today en reposo | 60 | 1,116 | 37,645 | 45,912 | 8 |
| Navegación | 404 | 11,618 | 48,484 | 89,676 | 181 |
| Ráfaga | 88 | 20,706 | 49,398 | 110,658 | 48 |
| Pulse | 103 | 2,257 | 16,390 | 22,708 | 5 |
| Tres cambios con movimiento reducido y texto ampliado | 13 | 34,264 | 25,565 | 62,565 | 5 |

**FALLÓ** el presupuesto de fase en parte de las muestras. Las tres vueltas superaron el límite de construcción o ráster en 60/129, 60/133 y 61/142. En ráster por separado se observaron 60/129, 59/133 y 60/142. Se registraron 9,85 finalizaciones por segundo en Today en reposo, cero en History sin interacción y cero en segundo plano. Con movimiento reducido Today quedó en cero tanto antes como después del cambio de pestañas, en ventanas de 6 y 5 s. Sin fotogramas el percentil **NO APLICA**. El total incluye más tiempo que cada fase individual. **NO VERIFICADO** el tiempo de entrada a presentación física.

En ese perfil el PSS en KiB fue 114.569 al abrir, 126.602 tras calentar, 128.066, 128.102 y 129.526 al finalizar cada vuelta, 135.633 al volver de Pulse, 132.599 en segundo plano y 130.343 tras reanudar. El proceso terminó al forzar el cierre. La diferencia con los APK release incluye el modo de compilación, la carga y el punto del recorrido.

#### Contraste de resolución, carga del PC y fondo

La revisión de las trazas de API 37 encontró excesos repetidos y variación entre visitas al mismo destino. El backend OpenGLES de Impeller informó cero bytes en los contadores de caché de capa e imagen en los fotogramas registrados. En API 26, el contador de imagen sí tenía valores distintos de cero. Estas observaciones no bastan para atribuir el problema al fondo.

**FALLÓ** el primer control de resolución. Al forzar 1080 × 2340 y 420 dpi con `adb shell wm size` y `wm density`, el árbol accesible cambió sus coordenadas. `adb emu event mouse` seguía usando las físicas. En `G5-density37-small1` y `small2` aparecieron solo 108 y 103 fotogramas en 16 ventanas, con la cadencia de Today en reposo. **PASÓ** la reproducción específica de `G5-pixel37.log`. El punto lógico (202, 2214) dejó seleccionado Today. Con (269, 2952) se abrió History y con (1169, 2952) se abrió Recommendations. Se descartó el primer bloque completo `G5-density37`.

El segundo ensayo escaló los puntos y comprobó por UIAutomator el destino de cada toque medido. Se conservaron tamaño lógico, lectura, dispositivo y versión de Flutter. Se usó la APK de perfil final con pantalla nativa A, la misma a 1080 × 2340 B y una compilación de prueba a resolución nativa C. Esta última recortó la superficie de dibujo de los tres degradados anulares y los dos focos en `app/lib/design/frame.dart`, manteniendo sus colores y transformaciones. La fuente de prueba está en `G5-ring-frame.dart`. **PASÓ** `flutter --no-version-check build apk --profile --target=tool/profile_frames.dart --target-platform=android-x64`. `G5-profile-rings.apk` tiene SHA-256 `274543e4128e11abcf0734153f5db5c46ce8f593161f27e4f8e2474e9e2aedae`. Al terminar la compilación se verificó la restauración de la fuente de entrega sin diferencias.

**PASÓ** repetición A B C C B A con 48 destinos confirmados, ocho en cada pasada. Se comprobó la selección de las tres pestañas en el calentamiento y el destino después de cada toque medido. El registro de la primera pasada perdió el marcador de entrada al arrancar logcat. Se recuperó del búfer de Android por etiqueta y PID. Desde la primera marca START hasta LEAVE los 116 registros coincidieron con los ya capturados. Se excluyeron los mensajes posteriores al cierre. En las demás pasadas se leyó directamente `adb logcat -v epoch -d -s PulsysMetrics:I flutter:I` con marcas únicas de ensayo. Se revirtieron las dimensiones y densidad del emulador a los valores iniciales. Al comparar las 157 entradas de ambos APK de perfil solo cambiaba `lib/x86_64/libapp.so`.

| Ensayo de resolución y fondo | Ventanas | CPU media del PC | Construcción p95 (ms) | Ráster p50 / p95 (ms) | Total p95 (ms) | Excesos de fase |
|---|---:|---:|---:|---:|---:|---:|
| A · Nativa, entrega en perfil | 16 | 54,35 % | 6,573 | 2,451 / 16,689 | 26,497 | 17/319 |
| B · Resolución reducida, misma APK | 16 | 47,74 % | 5,675 | 2,341 / 9,910 | 24,113 | 7/317 |
| C · Nativa con coronas de prueba | 16 | 45,20 % | 6,529 | 2,543 / 15,994 | 22,712 | 9/316 |

Las ventanas, de 538 a 576 ms, se marcaron alrededor de cada toque y se verificaron por separado de los intervalos de navegación continuada. El coste del comando de entrada estuvo entre 46 y 131 ms. No se suman las series. El uso total del PC se obtuvo con `GetSystemTimes` en cada ventana. Las condiciones de carga variaron y la selección posterior por CPU es descriptiva. En las ventanas por debajo del 50 % ninguna variante superó el presupuesto en construcción o ráster (A 0/197, B 0/197, C 0/179). Por debajo del 80 %, A registró 2/256, B 0/278 y C 7/297. Quince de los diecisiete excesos de A se observaron en tres ventanas con CPU media del 97,6 %. La mediana de ráster de C fue ligeramente superior a la de A. La reducción del p95 global de C frente a A se invirtió al considerar las ventanas por debajo del 80 % (C 15,830 ms, A 13,097 ms).

Se conserva el fondo de entrega. El ensayo no demuestra una ventaja estable de la modificación ni justifica forzar otra resolución o anular gestos y efectos. Sigue siendo necesario medir en hardware, con presión de CPU controlada y telemetría de presentación. [Datos por destino](G5-android/navegacion-37.csv), `G5-verified37.log`, `G5-verified37-*-trace.log`, `G5-verified37-large1-recovered.txt`, `G5-rings-check.log`, `python -B F:/Pulsys-local/8610f7a/G5-compare-navigation.py G5-verified37 G5-destinations37.csv` y `python -B F:/Pulsys-local/8610f7a/G5-compare-conditions.py`. Los agregadores usan el lector del repositorio, comprueban los JSON, los destinos y las ventanas antes de agrupar los fotogramas.

**Revisión R2.** El revisor independiente de API 37 reprodujo a partir de los registros las 952 muestras, ventanas, percentiles y 48 destinos, incluida la coincidencia desde START hasta LEAVE. Cerrado el P2 del instrumento de coordenadas. Se subsanó la ambigüedad entre 179 excesos de ráster y 181 de cualquiera de las dos fases en la primera serie de navegación. Sin evidencia para adoptar C.

### G5.8 y G5.9 · Sesión SQLite en Android 37

**PASÓ** la instalación y ejecución de `G5-series-compact.apk`, en la resolución nativa restaurada, contra directorios temporales distintos del diario de la app. La siembra de 30 y 2.000 observaciones duró 1,179 y 29,911 s respectivamente. El proceso 14474 registró 93.505 KiB de PSS en la primera muestra y 108.994 KiB al terminar. En cada escenario se verificaron los 30 puntos de la tendencia. Se capturaron tres calentamientos y 25 mediciones útiles por operación. Se recalcularon los seis pares de percentiles a partir de las muestras, 150 en total.

| Operación en API 37 | 30 lecturas, p50 / p95 (ms) | 2.000 lecturas, p50 / p95 (ms) |
|---|---:|---:|
| Historial efectivo | 1,962 / 6,009 | 31,359 / 65,006 |
| Estado por zona | 1,554 / 2,836 | 14,905 / 26,330 |
| Serie de la gráfica | 0,012 / 0,056 | 0,087 / 0,254 |

**PASÓ** cierre y comprobación posterior con `adb -s emulator-5594 shell run-as com.pulsys.app find . -type d -name 'profile-series-*'`. No quedaron directorios de ese banco ni procesos del paquete. Archivos `G5-series37.log`, `G5-series37-records.txt` y `G5-series37-complete.png`. **G5.8 HECHO** en los entornos disponibles.

### Límites de plataforma

**PASÓ** la inspección estática en Windows `python -B F:/Pulsys-local/8610f7a/G5-check-apple.py`. El Info.plist del Runner consume la versión y el número de Flutter. Las tres configuraciones de la app declaran `com.pulsys.app`. Se analizaron el workspace y los dos storyboards como XML. Los nombres de los canales `environment` y `reports` y métodos `getEnvironment` y `saveExportCopy` coinciden en Dart y Swift. Se localizaron la salida de biblioteca estática de la fase de Xcode, ambos targets arm64 en `app/rust_builder/ios/build_rust.sh` y la selección de `ExternalLibrary.process` en Dart.

**PASÓ** `cargo tree --offline --locked --package pulsys-bridge --target aarch64-apple-ios --edges normal --prefix none` y el equivalente con `aarch64-apple-ios-sim`. Ambos árboles resolvieron 87 nombres de paquetes, incluido el propio puente. Registros `G5-check-apple.log` y `G5-tree-aarch64-apple-ios*.txt`. No se añadió ninguna dependencia móvil ni se modificaron proyectos de Apple en G5.

**NO EJECUTADO** compilación, enlace y ejecución en iOS. Requieren macOS con Xcode, Rust y Flutter, un simulador arm64 o un dispositivo aprovisionado. Repetir `flutter build ios --simulator --debug`, las tres entradas de integración en ese destino, la actualización con la misma identidad y contenedor, la copia de informes, rotación y áreas seguras, texto dinámico, VoiceOver, movimiento reducido y perfil en hardware. **NO VERIFICADO** ese comportamiento ni la compatibilidad binaria por la mera resolución de dependencias. En Android tampoco se ejecutó un dispositivo físico arm64.

### G5.2 y G5.6 · Cierre de las integraciones

En `app/` se ejecutó `flutter --no-version-check test --no-pub --reporter expanded --timeout 10m integration_test/pulse_flow_test.dart -d emulator-5592` y el mismo comando con los otros dos archivos y los dos identificadores de prueba. Se excluyen de los conteos las ejecuciones previas y la mutación intencional.

| Archivo bajo `integration_test/` y alcance | Android 26, emulator-5592 | Android 37, emulator-5594 |
|---|---:|---:|
| `pulse_flow_test.dart` · Escritura idempotente, reapertura, formulario, confirmaciones, corrección, navegación y aviso accesible | PASÓ 2/2 | PASÓ 2/2 |
| `journal_flow_test.dart` · Diario, ayuda, reemplazo de DEMO, corrección y exportación JSON | PASÓ 1/1 | PASÓ 1/1 |
| `crew_flow_test.dart` · Telemetría offline e importación revisada de tripulación ficticia | PASÓ 1/1 | PASÓ 1/1 |

Registros `G5-{26,37}-{pulse,journal,crew}.log`. Cuatro recorridos diferentes reproducidos en dos entornos, ocho ejecuciones positivas. El APK de pruebas lo instaló Flutter en cada caso. Se verificó por separado la variante release sin complemento de integración. Cumplidas las condiciones de la revisión R2 del aviso de Recommendations y comprobado `git diff --check` de las modificaciones finales. **G5.2 y G5.6 HECHOS** con el alcance de emulación descrito.

### G5.11 · Revisión independiente integral y retorno desde Profile

El primer dictamen revisó la coherencia entre el diario, la navegación y la evidencia de Android de `d7418b6`. La muestra inicial con 249 pruebas Flutter había pasado. **FALLÓ** un recorrido sin escritura al final de History. Desde Routine con 6 h y el último indicador visible en API 37, abrir Profile y volver con Atrás eliminó del área visible la fila Symptom que ocupaba `[56,2644][1384,2812]`. `G5-profile-return-old.log` y vídeo homónimo. En el caso ampliado `shell_transitions_test.dart`, 30 puntos y 700 ms de latencia, la tarjeta pasó de y = 688 a 865 dp. `G5-profile-repro.log`, diez éxitos y un fallo.

- **R1, P2.** El retorno de Profile descartaba el resumen y consultaba de nuevo el historial aun sin cambios. Al reconstruir una lista temporalmente más corta se recortaba el desplazamiento. Se usa el mismo observador de visita que en los formularios. Sin cambios se reevalúan estado y ventana de tiempo. Si una carga o retirada de DEMO, una importación o un formulario abierto desde Event history puede haber escrito se vuelve a consultar y se descartan los datos incompatibles. El observador atiende también respuestas posteriores a la salida de la ruta, con comprobación de sesión.
- **R2.** Se revisó la propagación desde controladores hasta la barra y la semántica. **PASÓ** la tanda local `G5-profile-green` de 41 y la ampliación `G5-profile-699` de 11 al comprobar la posición antes de vencer la latencia y al terminar, el filtro 6 h y una sola consulta de 2.000. La comprobación completa intermedia `G5-profile-qa` pasó con 249 Flutter. La segunda revisión detectó la variación de disponibilidad de DEMO por la telemetría. **FALLÓ** `G5-feed-red` al conservar la invitación a explorar DEMO tras guardar telemetría sin importarla. El contrato de vacío de SQLite incluye la tabla de telemetría. El nuevo `profile_visits_test.dart` distingue la respuesta que llega tras abandonar ambas rutas. Las demás verificaciones se añadieron a escenarios existentes.
- **R3.** El refresco de Crew avisa del posible cambio si se partió de un almacén vacío o desconocido, incluso tras desmontar la pantalla. Al bloquear la operación por una acción pendiente, los adaptadores de DEMO impiden llegar a la escritura. **FALLÓ** `G5-contract-crew-r2-red` precisamente en los dos bloqueos. El control compartido reconoce esos códigos y conserva el aviso ante errores inciertos, `real_data_present` y `action_expired`, ya que pueden indicar otra revisión del diario. Un pulso pendiente que impide abrir un evento tampoco implica haber guardado ese evento. La comparación de identidad de selección se reunió con la de tripulante. La presentación de reintentos se separó de la ruta en `status_summary.dart`.

**PASÓ** `pwsh -NoProfile -File F:/Pulsys-local/8610f7a/test-local.ps1 G5-feed-green test/widgets/profile_visits_test.dart test/widgets/record_form_test.dart test/widgets/shell_transitions_test.dart test/widgets/pages_recheck_test.dart`, 27 de 27. Mismo ejecutor, `G5-contract-crew-r2-green test/widgets/crew_screen_test.dart`, 12 de 12, y `G5-contract-profile test/widgets/profile_report_test.dart`, 6 de 6. Los dos revisores independientes aprobaron los cambios de R3. Queda como P3 que dos refrescos seguidos desde vacío, con el segundo terminando tras salir, pueden provocar otra consulta por precaución. Los dictámenes de código dejan condicionada la entrega al control del conjunto y a repetir el recorrido de Android en la versión corregida.

Archivos de R1–3 en `app/lib/` bajo `contracts/api_error.dart`, `routing/app_shell.dart`, `features/crew/` (pantallas Profile y Crew, controladores de perfil, tripulación y telemetría), `features/events/event_history_screen.dart`, `features/history/history_visit.dart`, `features/overview/status_summary.dart` y `features/records/manual_form_attempt.dart`. En `app/test/`, `fakes/fake_crew_api.dart`, `fakes/fake_pulsys_api.dart`, `widgets/crew_screen_test.dart`, `widgets/profile_report_test.dart`, `widgets/profile_visits_test.dart` y `widgets/shell_transitions_test.dart`. Se conservan los contratos nativos, las firmas FFI y los límites de calidad.

### R4 · Verificación de Profile

**PASÓ** la revisión independiente del cambio, del AVD y del APK. Sin P1 o P2 abiertos en la visita de Profile. El primer intento de control completo detectó que faltaban llaves después de ajustar el formato de Dart. Se corrigió en la fuente. `cargo fmt --all -- --check` terminó con código 0 y sin salida. `python -B tools/quality/check.py --base 8610f7a631cdf65731e80e35eaf4649e21e5ad2f` pasó con 4 pruebas Python, 388 Rust y 3 omitidas, 250 Flutter. Clippy y análisis Dart limpios, formato Dart de 192 archivos sin diferencias y control de tamaño con 78 avisos y 0 excesos. Las 8 pruebas Python independientes de rendimiento siguen vigentes. Registros `G5-{close,close-fmt}.log`.

**PASÓ** `flutter --no-version-check build apk --release --target-platform=android-arm64,android-x64`, con Gradle en 49,3 s. El candidato `Pulsys-1.0.1-2-Android.apk` de 47.303.487 bytes da SHA-256 `451f92a7b60148a48181386df07588ca0060e1ef269395a20c5bf406c41d811e`. `aapt dump badging`, `apksigner verify --verbose --print-certs`, `zipalign -c -P 16 -v 4` y los seis ELF correctos. Entre las 75 entradas solo cambiaron los dos `libapp.so` respecto de la primera demostración. Misma versión de prueba 1.0.1+2, mismo UID y misma primera instalación tras `adb -s emulator-5594 install -r`. Evidencia en `Pulsys-1.0.1-2-Android-inspect.log`, `G5-R7-compare.log` y `G5-R7-visit-37.log`.

- [Routine](G5-android/routine-37.png), API 37. Tras entrar y volver de Profile, Report, Event history y Other crew members sin escribir se mantiene Symptom en `[56,2644][1384,2812]` y sigue seleccionado [6 h](G5-android/filtro-37.png). [Dos repeticiones comparadas](G5-android/perfil-37.mp4), 5,57 s desde la pantalla Profile, anterior a la izquierda y corregida a la derecha. Se mantuvo el último fotograma del clip más corto. Las dos sesiones usaron la misma lectura, con distinta hora del sistema.
- **PASÓ** `pwsh -NoProfile -File app/integration_test/android_back_test.ps1 -Serial emulator-5594` y, tras `flutter --no-version-check pub get --offline` con lock idéntico, la repetición en debug de `flutter --no-version-check test --no-pub --reporter expanded --timeout 10m integration_test/pulse_flow_test.dart -d emulator-5594`, 2/2. Registros `G5-R7-{back-37,37-pulse}.log` y `G5-R7-restore37.log`.
- **PASÓ** en el APK, instalación nueva sin red. Explore DEMO scenarios estaba visible al final de History. Refresh simulated feed almacenó 22 entradas sintéticas sin importación. Al volver se mantenía el aviso de ausencia de pulso y la última fila pasó a ser Symptom, sin esa invitación. El primer muestreo agotó el tiempo buscando un texto fuera del área visible. Se comprobó el principio y el final con desplazamiento explícito, sin volver a escribir. `G5-R7-feed37{,-after}.log` y `G5-R7-crew37-feed.png`.

Durante el recorrido libre, **FALLÓ** otra comprobación de estabilidad. En `G5-Pulsys-Routine.mp4`, entre 15,22 y 15,44 s del arranque de la grabación, se ve el formulario de Pulse con las correcciones de DEMO y después se inserta arriba la tarjeta de estado. Se desplazan el campo, el botón de guardado y el de corrección. El rótulo pasa de Save reading a Save real data. Dos análisis independientes ubican el desfase entre la recuperación y la respuesta de zonas. El destino y la confirmación se validan en Rust. No se observó escritura errónea. **P2 abierto** para la entrada en Pulse. Se conserva el APK como referencia de este recorrido.
