# G4 · Diseño y accesibilidad de Pulsys

**HECHO · Validación técnica sobre `27b0cfc9a2656d55673f5f3597e5bfa587e0d1f8`.** Se conservan la marca PULSYS, las acciones del diario y los resultados de Rust. La vista de micrófono es un efecto explicativo local. La entrada de datos sigue siendo manual.

## G4.1 · Inspección y propuestas antes del código

Inspeccioné la [base elegida 00](../entrega-diseno-pulsys/imagenes/00-base-elegida-hibrido-sin-rocas.png), la [figura 15](../entrega-diseno-pulsys/imagenes/15-cuerpo-generado-transparente.png), el material de entrega, Hex, las cuatro etapas, las capturas de etapa 3 y los goldens Flutter. Los PNG anteriores quedaron además en `F:\Pulsys-local\8610f7a\G4-antes`. Revisé el CSS anterior, las huellas con `Get-FileHash` y los GIF 18, 20 y 21 en varios instantes con FFmpeg. Duran 5 s y cuentan con 30, 30 y 75 fotogramas. La última versión mantiene la altura y el centro de la cápsula.

El Today anterior reserva 52 % a la figura. En 360 dp recorta Pressure, Temperature y los estados, reemplaza el subíndice de oxígeno por un glifo ausente y deja el contexto por debajo de la primera pantalla. El nombre, los números, la capacidad de grabación y la cola de la ilustración 00 tampoco representan el producto actual.

| Criterio | Propuesta Astra | Propuesta Sol | Decisión |
|---|---|---|---|
| 360 dp | 104 dp laterales y 108 centrales | 80 dp laterales y 144 centrales | Mantener 144 dp para blancos de 48 dp y reducir los márgenes interiores. Reorganizar con texto ampliado. |
| Mapa | Tinte sobre el original, Back y Other en All zones | Accesos frontales directos | All zones en Today cuesta un toque extra. El mapa independiente mantiene los 14 accesos directos. |
| Luz | Vidrio y partículas lentas | Gradiente estático | Campo separado con pausa y alternativa estática. Medir en G5. |
| Entrada | Micrófono inactivo | Micrófono informativo | Reacción visual a la pulsación que explica la ausencia de audio. Type abre los formularios. |
| Secundarias | Lecturas, tabla y acción primero | Evidencia progresiva | Preservar primero alertas, procedencia, atribución y tiempo. |

La aceptación estética definitiva queda en manos de Salva. Las pruebas técnicas y G5 continúan sin esperar esa decisión.

## Primera comparación · G4.1 HECHO

La primera composición ya permite leer los ocho valores con su unidad y llegar a la entrada manual. Los conteos de historial vienen del mismo escenario sintético de antes. La columna central conserva los 664 × 1594 píxeles del original y usa toda su proporción. Se ajustaron los rótulos, la espera del recurso en los goldens y el salto de la presión para que 118/76 siga junto. Esta evidencia corresponde al trabajo local anterior al cierre técnico de G4.

| Flutter de G3 · 360 × 800 | Primer render de G4 · 360 × 800 |
|---|---|
| ![Antes](G4-antes/demo_today_360.png) | ![Primera composición](G4-primera-composicion.png) |

`git hash-object` y `git rev-parse 27b0cfc:app/test/goldens/baselines/<archivo>` verificaron las nueve capturas conservadas en `G4-antes/`. **PASÓ** la lectura visual y la comparación de dos propuestas independientes. El orquestador conserva el código en integración hasta revisar la versión común. **NO APLICA** prueba de servicio o usuario real. **NO VERIFICADO** dictamen de diseño del dueño.

## G4.2–G4.11 · Implementación y comparación

Orquestación Astra, propuestas visuales independientes y autoría distribuida por función. El integrador reservó el manifiesto, las cadenas en inglés, la generación, el sistema de diseño, las rutas, la integración y el dispositivo. Se mantuvieron los contratos de Rust y del puente. No se cambió el host anterior ni se añadió una dependencia.

| Hito | Entrega y criterio que se comprobó |
|---|---|
| G4.2 | `app/lib/design/`, `app/pubspec.yaml`, `app/lib/l10n/`. Fondo carbón con iluminación estática, superficies ahumadas con reflejo perimetral, iconos de línea, valores tabulares y unidad secundaria. Contraste conservado para foco y alarmas. Barlow Semi Condensed, Public Sans y Roboto Mono locales. Se usa SpO2 porque la fuente empaquetada carece del subíndice. |
| G4.3 | `app/lib/routing/` y `features/overview/`. Cabecera de sesión, evaluación con hora, ocho indicadores, contexto, entrada, avisos y barra de tres destinos. Rotulación DEMO persistente en la cabecera. `Type` lleva a los once tipos. Carga fallida, lectura anterior, falta de datos y medición sin evaluar son estados distintos. |
| G4.4 | `features/body/`. La copia de la figura 15 en `lib/design/images/body.png` tiene SHA-256 `a36ddcf0debbcfeaf4cbe89c48cfd96cb9b319c6b71c587cd62cac39781062bb`. La imagen y los tintes comparten proporción. Doce zonas frontales y lista completa de catorce, con izquierda y derecha del astronauta. La silueta tiene prioridad sobre las cajas ampliadas de 48 dp. Es un contorno simplificado. La lista permite elegir sin depender de un píxel del borde. |
| G4.5 | `features/history/`. Gráficos, unidades, escalas, filas, selección del período, huecos de la serie y versiones sustituidas. La presión distingue las dos series mediante círculos y cuadrados. Solo se rotula como observación el instante que proviene del feed. |
| G4.6 | `features/assistant/`. Prioridad del resultado y la acción, seguida de razón, fuentes e identificadores expandibles. Los eventos conservan su identidad. El acceso explícito a alertas revela la sección y le da el foco. No se habilitaron opciones sin respaldo. |
| G4.7 | `features/pulse/` y `features/records/`. Unidades y etiquetas persistentes, foco al primer error, nota desplazable dentro del campo, destino de corrección y recibo separados. Hora de las tarjetas de pulso con milisegundos. Reintentar la recuperación vuelve a leer historial y evaluación sin duplicar la acción. |
| G4.8–9 | `features/crew/`, `events/`, `reports/`. Origen, selección, hora, recibos y exportación optativa se mantienen visibles. Need help advierte antes de registrar que Tierra no recibe esta solicitud local. Error y reintento conservan el último dato compatible con su procedencia. |
| G4.10 | `design/ambient_field.dart`, `features/overview/microphone_preview.dart` y `routing/`. Transición de página de 280 ms que admite inversión. La cápsula tarda 480 ms en recogerse en su propio espacio. La pulsación breve mantiene un aviso legible durante un segundo. Se cancelan animaciones y temporizador al salir. El impulso de zona es local al volver de la ficha. El campo ambiental usa 56 puntos con intervalo objetivo de 34 ms. |
| G4.11 | `app/test/goldens/`, `test/widgets/`, `test/features/`, `test/support/`, `test/platform/` e `integration_test/`. Contraste, objetivos de toque, zoom, interacción, foco, mensajes y comparación manual de las imágenes. [Decisión de estructura](../docs/estructura-flutter.md#11-interfaz-móvil-en-g4). |

El fondo utiliza gradientes y trazos generados en Flutter para conservar legibilidad y acotar el coste. La figura original permanece intacta. En el panel se muestra el estado o el historial disponible aunque ocupe una línea más que la referencia. Se conserva la acción de ayuda visible y las tres pestañas se nombran. El micrófono indica su indisponibilidad. No se pide permiso de audio ni se crea una acción del diario desde la cápsula.

| Android 26 · G3 | Android 26 · G4 | Pulsación sostenida |
|---|---|---|
| ![Android de partida](G4-android/antes.png) | ![Today actual](G4-android/today.png) | ![Cápsula activa](G4-android/capsula.png) |

Mismo AVD y misma instantánea sintética SIMULATION Demo Avery. Las franjas laterales proceden del ajuste de pantalla del emulador. La interfaz de G3 recortaba los rótulos de las tarjetas y perdía la parte inferior del cuerpo. En G4 se ven los pies, los ocho indicadores, el contexto y ambos avisos sin mover Today. La fecha de evaluación cambia al consultar de nuevo. El PNG del AVD se tomó antes de los últimos cambios de recuperación y del acceso a alertas, que no alteran este estado de reposo.

| Escenario | G3 | G4 integrado |
|---|---|---|
| Today sintético | [Antes](G4-antes/demo_today_360.png) | [Después](../app/test/goldens/baselines/demo_today_360.png) |
| Mapa | [Antes](G4-antes/body_figure.png) | [Después](../app/test/goldens/baselines/body_figure.png) |
| History | [Antes](G4-antes/page_history_411.png) | [Después](../app/test/goldens/baselines/page_history_411.png) |
| Historial de presión | [Antes](G4-antes/demo_pressure_history_360.png) | [Después](../app/test/goldens/baselines/demo_pressure_history_360.png) |
| Recommendations | [Antes](G4-antes/demo_recommendations_360.png) | [Después](../app/test/goldens/baselines/demo_recommendations_360.png) |
| Presión | [Antes](G4-antes/demo_pressure_360.png) | [Después](../app/test/goldens/baselines/demo_pressure_360.png) |
| Pulso corregido | [Antes](G4-antes/pulse_corrected.png) | [Después](../app/test/goldens/baselines/pulse_corrected.png) |
| Perfil | [Antes](G4-antes/demo_profile_360.png) | [Después](../app/test/goldens/baselines/demo_profile_360.png) |
| Solicitud de ayuda | [Antes](G4-antes/demo_help_360.png) | [Después](../app/test/goldens/baselines/demo_help_360.png) |

**PASÓ** la inspección de la composición con áreas seguras de 24 y 48 dp. [360 × 800](../app/test/goldens/baselines/demo_today_safe_360_1x.png), [411 × 891](../app/test/goldens/baselines/demo_today_safe_411_1x.png) y [430 × 932](../app/test/goldens/baselines/demo_today_safe_430_1x.png) permiten leer el ejemplo compacto. A [320 × 568](../app/test/goldens/baselines/demo_today_safe_320_1x.png) se muestra el cuerpo antes que los indicadores, con desplazamiento. A [2×](../app/test/goldens/baselines/demo_today_safe_320_2x.png) hay dos filas en la barra. Los cuatro anchos a 2× comprueban alarma y acceso a la presión de [123.125/79.875 mmHg](../app/test/goldens/baselines/demo_pressure_zoom_411.png). La unidad sigue completa. El usuario puede ampliar y desplazarse cuando hay más avisos o evidencia.

## Estabilidad de los controles y revisión independiente

Tres revisores de solo lectura comprobaron la entrega y volvieron sobre los puntos abiertos. La ejecución de Flutter y la operación del emulador corresponden al integrador. Todas las acciones del dispositivo emplearon registros sintéticos del AVD de pruebas, sin red activa.

| Ronda y prioridad | Contraejemplo e impacto | Resolución y evidencia |
|---|---|---|
| R1 · P2 · Datos | Un fallo de consulta parecía ausencia de datos en el contexto. Al refrescar, radiación, distancia y cola podían parecer actuales. Faltaban advertencias de DEMO y de orientación. | `ContextStrip` usa el resultado tipado, también en semántica. `OverviewNotices` y la cabecera de alarma conservan el alcance. `pages_revision_test.dart` y `journal_test.dart` cubren fallo, reintento y protocolo aprobado. Cierre R2. |
| R1 · P2 · Datos | La corrección de pulso DEMO ofrecía guardar datos reales y el ID ocultaba la procedencia. | Acción, destino, ID y recibo local indican DEMO incluso ante fallo de zonas. Una lectura nueva que realmente sustituye la muestra conserva la advertencia. `pulse_review_test.dart`. Cierre R2. |
| R1 · P2 · Flujo | Una serie que baja aún puede estar sobre su referencia. La flecha ascendente sugería la evolución contraria. | Se muestra el sentido de la comparación con la regla y un icono de aviso. `pages_recheck_test.dart` usa una serie decreciente sobre la referencia. Cierre R2. |
| R1 · P2 · Flujo | La nota de pulso podía crecer cientos de líneas. A 2×, Guardar podía fallar con el error fuera de vista. | Máximo visual de tres líneas, desplazamiento interno y texto completo. Se enfoca y revela el primer error en pulso y en los formularios manuales. Casos de pulso y Sleep en 320 × 568 a 2×. Cierre R2. |
| R1 · P2 · Mapa | El toque iniciado en (332,255) de la figura y soltado en (332,309) cambiaba Neck por Chest. El punto (240,280) del hombro quedaba sin respuesta. | El inicio decide la zona, y desplazarse o cancelar descarta el toque. Se ajustaron ambas clavículas. Antes fallaron 3 pruebas, después pasaron 17 del grupo. En AVD, (540,668) a (540,682) abrió Neck y (487,675) abrió Chest. El movimiento mayor de 32 px se canceló en Android. Cierre R2. |
| R1 · P2 · Acceso | Enter quitaba el foco de la pestaña. Faltaba comprobar el retorno desde el selector y una zona, los estados largos y el contraste activo. | Foco en el destino, retorno al cerrar hoja y ficha, ampliación con reflujo, guías de blanco Android, etiqueta y contraste sobre el Today de 360 dp. Cierre R2. |
| R1–2 · P3 | Impulso de fondo global y tardío. La hora de la tarjeta manual y del archivo se truncaba al minuto. | El impulso se centra en el toque al volver de la ficha y se descarta al salir. Las tarjetas distinguen dos instantes del mismo minuto y la hora del archivo conserva .789 UTC. Cierre R2–3. |
| R2 · P2 · Alertas | Después de bajar al final en Recommendations, `View alerts` mostraba los indicadores de abajo y perdía el foco. | `_viewAlerts` espera a la página activa, comprueba la sesión y revela y enfoca `Active event alerts`. La barra conserva la posición normal. Caso rojo y verde con toque y Enter en `shell_transitions_test.dart`. Cierre R3. |
| R2 · P2 · Procedencia | Tras sustituir la DEMO, si fallaban las dos consultas aún aparecían dos marcas DEMO y se podía elegir una fila retirada. | `_showReceipt` invalida la instantánea, las filas y las consultas en curso de procedencia incompatible antes de notificar. `pages_revision_test.dart` verifica que el recibo y ambos reintentos siguen disponibles. Cierre R3. |
| R3 · P2 · Recuperación | Reintentar una acción aprobada que había quedado bloqueada recuperaba el recibo sin cargar el pulso real. Se veía un historial vacío. | `recoverAndRefresh` unifica entrada y reintento. La prueba pasó de no encontrar 78 bpm a encontrar la lectura, con una consulta por fuente en cada etapa y una confirmación. Ambos revisores cerraron en R4. |

Además, el recorrido de uso detectó que una opción de 6 h crecía de 144 a 194 px al aparecer la marca de selección, desplazaba otras opciones y se perdía al cambiar de página. Se eliminó la marca que cambiaba el ancho y se conserva el estado seleccionado mediante relleno, contraste y semántica. El controlador mantiene solo tres páginas de creación diferida. Un toque rápido de la cápsula podía no llegar a pintar su respuesta. Se reprodujo la ausencia de `No audio captured` y se comprobó el aviso, la cancelación y la salida de página.

**PASÓ · Emulador Android 26 x86_64.** Vista de 1080 × 2400 a 480 dpi, equivalente a 360 × 800 dp, sobre una pantalla virtual física de 1080 × 1920. Se inspeccionaron los PNG y varios instantes de los vídeos. Los comandos fueron `adb -s emulator-5592 install -r <apk>`, `shell am start -W`, `shell input tap/swipe/keyevent`, `emu event mouse`, `exec-out uiautomator dump /dev/tty`, `exec-out screencap -p` y `emu screenrecord start/stop`. Los movimientos se enviaron al AVD. Se recorrieron Today, History, Recommendations, Atrás, mapa y lista, ficha, pulso, teclado numérico, diálogo y cancelación. También se abrió y desplazó el selector manual, se comprobó el aviso de ayuda sin enviarla y se revisó el perfil simulado.

- Antes, al volver a History, la selección de 6 h volvía a 24 h. Ahora se conserva. El encabezado Readings se mantuvo en `[48,916][1032,991]`. Los tres filtros permanecieron en los intervalos X 96–255, 279–446 y 470–677, con Y 1251–1395. El indicador de selección cambia dentro del control.
- Con la cápsula en reposo, pulsada y tras cancelar, UIAutomator devolvió `[255,1776][825,1998]` para el micrófono, `[45,1815][231,1959]` para Feeling y `[849,1815][1035,1959]` para Type. La barra conservó Y 2112–2256, la cabecera Y 252–345 y el pulso Y 495–735. Se eliminó el pequeño desplazamiento residual del panel compacto sin desactivar el desplazamiento necesario a otras escalas.
- El muestreo independiente de las capturas en reposo y durante la pulsación dio 5,07 a 1 para la leyenda, 8,29 a 1 para Type, 4,99 a 1 para el aviso y 6,70 a 1 para el icono activo. Es una comprobación de esas regiones. No certifica toda la interfaz ni todas las interpolaciones.
- En la inversión de gesto se ve History a la izquierda, la vuelta por Today y la llegada a Recommendations. Siete toques en la barra en 540 ms terminaron en el último destino elegido. Atrás volvió a Today. Con 201 bpm, cancelar conservó el valor y el formulario. Los 540 ms describen la secuencia de entrada y no son una medida de latencia.
- Evidencia local en `F:\Pulsys-local\8610f7a\`. Los pares `G4-prev-*.mp4` y `G4-new-*.mp4` de `nav`, `filters`, `keyboard`, `dialog` y `mic` corresponden al prototipo G4 antes y después de corregir las interacciones. Se conservaron además `G4-v8-press.mp4`, `G4-v8-repeat-turn.mp4`, `G4-v8-repeat-dock.mp4` y `G4-short-body.mp4`. `ffmpeg -map 0:v:0 -an -c:v libx264 -crf 18` y `ffprobe` verificaron 14 clips de 540 × 960 sin audio. Los originales WebM y los APK de instrumentación quedan fuera del repositorio. Las pausas de primera carga en debug y el ritmo de captura del AVD requieren medir en profile en G5.

## Verificación local de la entrega

Comandos desde la raíz y desde `app/` para Flutter. Entorno Windows, toolchain Rust 1.96.0 y dependencias disponibles localmente. Los conteos por grupo se solapan. No se suman a la suite.

- `flutter --no-version-check gen-l10n` y `dart format` en las rutas editadas, **PASÓ**. Se corrigió el singular visto en el AVD y la acción muestra `View event alerts (1)`. Los estados sin razón o sin ID explican qué falta. Revisión final de catálogo y consumidores sin hallazgos.
- `flutter --no-version-check test --no-pub --reporter expanded <rutas>` por módulo. **PASÓ** mapa y adaptación 17, recomendaciones 7, historial 21, tarjetas 14, perfil y anexos 18, foco de formulario 10, transición y toque breve 23, reemplazo de DEMO 48, atajo de alertas y flujos asociados 34. `test/widgets/pulse_screen_test.dart test/widgets/pulse_review_test.dart test/features/pulse_controller_test.dart test/platform/rust_adapter_recovery_test.dart test/widgets/pages_revision_test.dart` pasó 64 tras la última corrección de recuperación.
- `flutter --no-version-check test --no-pub --update-goldens --reporter expanded test/goldens`. **FALLÓ** un intento de escritura con 1224 de Windows por tener un PNG asignado en memoria. Se leyó después por bytes y se repitió. **PASÓ** 20 pruebas y 25 imágenes. Tras el último texto, `test/goldens/journal_test.dart` pasó 10 y solo cambió la imagen de Recommendations. En la suite se comparan sin regenerar. Las primeras referencias omitían la figura cuando el recurso aún no se había decodificado. Se espera ahora la imagen y se verifica que esté pintada antes de comparar.
- `flutter --no-version-check build apk --debug --no-pub`, **PASÓ** arm64-v8a y x86_64. La versión revisada en el AVD antes de los últimos textos fue `G4-verified.apk`, SHA-256 `9490ad0ce0fcc8c9537daee5034a5617a757d02e257e41610634c9b1d90bd48d`. En la [corrección](G4-android/correccion.png) conservó `Observed`, la hora y el ID DEMO. El diálogo se canceló. Se cambió la muestra por Alarm event desde Profile. Se verificó en [alertas](G4-android/alerta.png) el mismo encabezado en `[60,240][1020,387]` al entrar y tras desplazarse al fondo y volver por el acceso directo.
- `flutter --no-version-check test --no-pub --reporter expanded --timeout 10m integration_test/pulse_flow_test.dart -d emulator-5592`, **PASÓ** 2 sobre la versión con los textos finales y red desactivada. Incluye Flutter, puente, confirmación, corrección, reapertura del adaptador, persistencia e idempotencia. Se restauraron los valores iniciales de resolución y densidad del AVD tras la prueba.
- `python -B tools/quality/check.py --quick --base 8610f7a631cdf65731e80e35eaf4649e21e5ad2f` **PASÓ** en la revisión previa al último cambio de recuperación, 4 Python, 55 Rust y 18 Flutter. El control completo posterior cubre la versión final.
- `cargo fmt --all -- --check`, `cargo clippy --workspace --all-targets --locked -- -D warnings`, `dart format --output=none --set-exit-if-changed .` y `dart analyze --fatal-infos` se incluyen en la validación local con el formato global ejecutado por separado.

- `python -B tools/quality/check.py --base 8610f7a631cdf65731e80e35eaf4649e21e5ad2f`, **PASÓ**. Formato global Rust y de Dart, Clippy, límites y análisis estricto sin errores. Python 4, Rust 388 con 3 omitidas y Flutter 239. 187 archivos formateados sin cambios, 175 medidos y 78 avisos de tamaño, cero excesos. Evidencia `G4-final.log`, `G4-final-fmt.log` y `G4-pulse-flow.log`. Huella SHA-256 de las 177 rutas bajo `app/lib/{design,features,l10n,routing}`, `app/pubspec.yaml`, `app/test` y `app/integration_test`, ordenadas por nombre con separador NUL y digest individual tras normalizar CRLF, `29972e0141af2acd1d210d0115528709cb37f3ce285770a1a9c31472a140510a`.

**HECHO · G4.1–G4.11.** Sin P1 ni P2 abiertos en las cuatro rondas. Se revisaron por separado las pruebas y el render. **NO VERIFICADO** aceptación estética de Salva, comportamiento de lector de pantalla físico, iOS y rendimiento en equipos reales. **NO EJECUTADO** captura de audio e interpretación por alcance. **NO APLICA** cambio de FFI, de regla clínica ni de contrato externo. G5 continúa con el mismo recorrido de interacción, temporización en profile, actualización, reinicio y APK de demostración. La autorización posterior de commit y push por hito sustituye la prohibición anterior. Validación local y `[skip ci]` en la rama autorizada.
