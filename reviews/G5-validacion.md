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
