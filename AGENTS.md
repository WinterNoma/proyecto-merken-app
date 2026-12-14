# AGENTS.md — reglas comunes para todos los agentes

Esta es la fuente única de reglas para todos los agentes del proyecto: Codex (Sol, Astra), Antigravity (Hydrogen, Argon), OpenCode (DeepSeek y otros) y Claude Code. Si una instrucción de una tarea contradice este archivo, gana la tarea, y lo dices en tu informe.

## Proyecto

Pulsys es una app móvil de salud para astronautas. Se está migrando a Flutter (`app/`) con un núcleo en Rust (`crates/`). `src-tauri/`, `ui/` y `plugins/` son el host viejo: sirven **solo para consultar** cómo se comportaba la app. No los modifiques. La estructura de destino está en `docs/estructura-flutter.md` y el plan en `docs/plan-flutter-migracion.md`.

## Retomar y coordinar

1. Lee [ESTADO.md](ESTADO.md) y el último informe pertinente. Contrasta la rama, la revisión local, archivos nuevos y cambios previos con `git status --short --branch` y `git log -1 --oneline`. El encargo actual determina qué iniciar. La decisión de [estructura](docs/estructura-flutter.md) prevalece donde actualiza el plan antiguo.
2. Mantén el flujo **local**. El orquestador conserva el objetivo, acuerda firmas, unidades, errores y pruebas antes de paralelizar, integra y actualiza el estado. Un análisis puntual se responde directamente.
3. **Máximo 100 subagentes activos simultáneamente en todo el árbol**, incluidos los descendientes. Respeta el límite inferior del entorno, descontando al coordinador si consume un cupo. Solo el coordinador reparte cupos. Lanza únicamente trabajo independiente útil y reduce el paralelismo si se acumulan revisiones.
4. Cada encargo indica responsable, objetivo observable, rutas exclusivas, restricciones, prueba de cierre y dónde responder. Un escritor por archivo. Reserva FRB, catálogos, locks y compilaciones compartidas a un integrador. Un proceso por emulador y bases de prueba aisladas. Antes de un relevo comprueba el proceso, recoge los avances y distingue interrupción de defecto.
5. Separa autor y revisor. Para cambios de código pide revisión independiente de solo lectura. Para persistencia, FFI o reglas clínicas, dos revisiones independientes. El revisor busca un contraejemplo y devuelve hallazgos con prioridad, ubicación, impacto y prueba de cierre. El coordinador consolida duplicados. La revisión de una corrección cubre puntos abiertos y cambios posteriores. Un dictamen ausente queda pendiente.
6. Resuelve desacuerdos con el mismo caso reproducible y las mismas condiciones. Expón al dueño las decisiones que cambian el alcance y sus costes. Un fallo esencial o de datos (P1), otro defecto material o evidencia obligatoria pendiente (P2) impiden cerrar. Las sugerencias (P3) pueden esperar. Usa un informe por cambio con las rondas dentro.

## Alcance

- Varios agentes trabajan a la vez. Toca **solo** los archivos que te asigna la tarea. Dos agentes nunca escriben el mismo archivo.
- Antes de empezar, lee los informes de `reviews/` que mencione tu tarea. Ahí está lo que hicieron los demás.
- No hagas commit, no borres ni muevas archivos y no reviertas cambios ajenos.
- Deja tu informe donde diga la tarea, normalmente en `reviews/<tarea>.md`.

## Reglas de código

1. **El código se explica solo.**
   - Usa nombres del dominio y pon las unidades en el nombre o en el tipo (`heart_rate_bpm`, `BloodPressureMmHg`).
   - Cada función hace una sola cosa. Evita anidar más de 4 niveles.
   - Representa la ausencia, los errores y los estados con tipos: `Option`, `Result`, `enum` y clases selladas en Dart.
   - En Dart, las opciones van como parámetros con nombre, nunca como un booleano suelto.
2. **Casi sin comentarios.**
   - No escribas comentarios que repitan lo que ya dice el código, ni comentarios que justifiquen un parche ("workaround", "por si acaso").
   - Solo se permiten tres tipos: el **porqué** de una decisión que no es obvia; la **fuente, versión y sección** de cada umbral o regla médica; y la propiedad, vida útil y liberación de recursos en FFI (`SAFETY:`).
3. **El lint es obligatorio.**
   - Rust: `cargo fmt --all -- --check` y `cargo clippy --workspace --all-targets --locked -- -D warnings`. Están prohibidos `unwrap`, `expect`, `panic` e indexar sin comprobar fuera de los tests. Rige `unsafe_code = "forbid"`, salvo en `crates/bridge`.
   - Dart: `dart format --output=none --set-exit-if-changed .` y `dart analyze --fatal-infos`, con `flutter_lints` y tipos estrictos.
   - Durante la adopción, la barrera aplica a `crates/api`, `crates/bridge` y `app/`. Corrige todo diagnóstico nuevo. Una excepción (`#[allow]`, `// ignore:`) necesita un motivo comprobable en esa misma línea. Separa cualquier relajación de reglas del cambio que se beneficiaría de ella.
4. **Los errores repetidos se convierten en reglas.** Si un revisor señala dos veces el mismo patrón, se propone un lint, un tipo o un test que lo impida, en vez de añadir más texto a este archivo.
5. **Nombres fijos.** Las pantallas, los componentes, los comandos y los DTO usan los nombres de `docs/estructura-flutter.md`. No crees otro con un nombre parecido: si falta uno, dilo en el informe.
6. **Causa y recursos.** Reproduce el fallo y corrige la capa responsable. Evita esperas arbitrarias, reintentos ilimitados y errores silenciados. Cada tarea, controlador, conexión y recurso nativo tiene dueño y liberación. Justifica dependencias nuevas. Las pantallas consumen PulsysApi. Las reglas del dominio pertenecen a Rust.
7. **Tamaño.** Se aplican los [límites Dart](app/tool/quality/limits.dart) también a pruebas y herramientas. Divide por responsabilidad. No aumentes excesos heredados ni comprimas líneas para pasar.

## Pruebas: demuestra que funciona

- No basta con decir que compila o que "debería funcionar". Ejecuta los tests y el lint de lo que cambiaste.
- Busca primero el escenario existente. Amplíalo o explica qué fallo adicional detecta el caso nuevo. Usa datos ficticios. Comprueba límites, rechazos y recuperación según proceda. Para un control nuevo demuestra que falla por la causa prevista.
- El autor ejecuta los casos afectados. El coordinador valida el conjunto una vez por versión y entorno según la [guía local](docs/calidad-local.md). Repite resultados caducados o dudosos. Un cambio de DTO exige comprobar ambos extremos y el consumidor.
- En el informe, pega el comando y su resultado real (pasa o falla, cuántos tests). Si no pudiste ejecutar algo, por sandbox, red o herramienta, dilo en una línea aparte, empezando por **NO EJECUTADO**.
- Para un cambio visual, adjunta una captura o un golden test.
- Los datos médicos no se inventan: cita la fuente (NASA HRP u otra) o márcalos como **NO VERIFICADO**.

## Formato del informe

1. Qué hiciste, en 3 a 5 líneas.
2. Los archivos que tocaste.
3. Los comandos que ejecutaste, con su resultado.
4. Pendientes, revisión de la entrega vigente y resultado HECHO, PARCIAL o BLOQUEADO. Diferencia FALLÓ, NO EJECUTADO, NO VERIFICADO y NO APLICA.
