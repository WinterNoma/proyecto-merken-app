# Pulsys · Relevo de la migración

## Encargo G0–G6 · Punto de decisión

**19-dic-2026 · Fin de G6.9.** La demostración sigue siendo manual y funciona sin conexión. La evaluación experimental terminó. Recomiendo conservar la versión de G5 sin integrar IA, conversación ni voz. La decisión es de Salva. G7 queda fuera del encargo.

Inicio 13-dic-2026, 23:27 Chile. Rama `flutter-migration`. Base fija `8610f7a631cdf65731e80e35eaf4649e21e5ad2f`. Se conservó el trabajo inicial de la etapa 3.5. [Plan maestro](docs/plan-maestro-pulsys.md) y [matriz de partida](reviews/G0-auditoria.md). La instrucción posterior de Salva sustituyó la restricción original de Git durante G0–G6. Autorizó commit y push normal a `origin/flutter-migration` por cada hito, siempre con `[skip ci]`, comprobación de SHA por `git ls-remote` y sin lanzar Actions. Los ensayos fueron locales. Sin despliegue ni llamadas al servicio de salud.

| Entrega | Resultado y evidencia |
|---|---|
| [G0](reviews/G0-auditoria.md) | HECHO. Inventario, 32 comandos del host anterior y barrera local. `da7e886870807954b4bf4202da619d7bc86d154f` |
| [G1](reviews/G1-saneamiento.md) | HECHO. Formato global y separación de responsabilidades. `771cc1ea361895cd9293991556428ba955e74422` |
| [G2](reviews/G2-funcionalidades.md) | HECHO en alcance local. Indicadores, síntomas, eventos y ayuda local, filtros, correcciones, DEMO, exportación y recomendaciones deterministas. `0fe19287f3bf624be834808b957f487fe27f3e7e` |
| [G3](reviews/G3-integracion-datos.md) | PARCIAL. Tripulación, telemetría y reanudación con fuentes marcadas como simuladas. Falta el contrato vigente y un entorno autorizado de prueba. Sin recepción por Tierra. `27b0cfc9a2656d55673f5f3597e5bfa587e0d1f8` |
| [G4](reviews/G4-diseno.md) | HECHO técnicamente. Híbrido móvil, 14 zonas, ampliación de texto y revisión de gestos. Aceptación estética de Salva pendiente. `f455facd2d0764758b381525058ba1a5a61d9d98` |
| [G5](reviews/G5-validacion.md) | HECHO en Windows y emuladores Android. APK de desarrollo, arranque, actualización, persistencia, fluidez y cargas grandes. `02c90d3c73fb84c69db58ae57078b148092e0c9c` |
| [G6](reviews/G6-evaluacion-ia.md) | HECHO como evaluación. [Arquitecturas](reviews/G6-evaluacion-ia.md#g68--comparación-de-arquitecturas) y [recomendación](reviews/G6-evaluacion-ia.md#g69--recomendación-y-decisión-de-salva). Adopción bloqueada por los fallos de atribución y de avisos. |

### Cómo comprobar la entrega

En los informes, `$lab` representa la carpeta local `Pulsys-local` elegida fuera de Git y `$evidence` su subcarpeta `8610f7a`. El almacén de pesos `$stored` es `gitTERA/Pulsys-modelos`, independiente de los resultados. Los archivos de gran tamaño siguen en el equipo.

El APK vigente de prueba es `$evidence/Pulsys-1.0.1-2-G5.apk` con firma de desarrollo, 1.0.1+2 y SHA-256 `5181e68c27474ffbf1ac059f0979f3ebde3ece9f12494b948e6879eaf3af6de7`. Para recorrer el diario con datos sintéticos, en una instalación de prueba vacía abrir Local profile y seleccionar Routine. No se activan voz ni modelos. Los APK anteriores se conservan como referencias de las mediciones. El registro de los hitos de G5 está en Git y en su informe.

[G5](reviews/G5-validacion.md) pasó la barrera local con 4 pruebas Python, 388 Rust y 3 omitidas, 256 Flutter y 8 pruebas Python adicionales de rendimiento. 77 avisos de tamaño, cero excesos y cero errores. Se verificaron las integraciones, actualización y persistencia sin conexión en emuladores Android x86_64 API 26 y 37. El perfil de fotogramas varía con la carga del PC. Quedan sin probar el rendimiento de hardware físico, TalkBack, iOS y VoiceOver. [Recorrido del APK](reviews/G5-android/recorrido-37.mp4), comparaciones de [History](reviews/G5-android/historial.mp4), [Profile](reviews/G5-android/perfil-37.mp4) y [Pulse](reviews/G5-android/pulso-37.mp4).

Salva pidió revisar en G4 y repetir en G5 la fluidez y estabilidad con la app en un AVD de prueba. Comparar gestos, botones, Atrás, filtros y desplazamiento, mapa corporal, pulso, diálogos, teclado, toques repetidos, inversión a mitad de transición y recorrido libre. Comprobar foco, posición de desplazamiento, cápsula, barra inferior y blancos táctiles al pulsar, mantener, soltar, cancelar y cambiar de estado. Conservar reflujo por teclado, áreas seguras, ampliación de texto y movimiento reducido. Reproducir y corregir la causa, repetir lo afectado y registrar clips antes y después y tiempos de fotograma en profile si el entorno lo permite. Distinguir emulación de hardware.

Se corrigió el salto reproducido de 148 dp del editor de pulso y se repitieron los recorridos afectados. Hay fotogramas que superan el presupuesto a 60 Hz. En API 26, el porcentaje de fotogramas del editor que superaron el presupuesto por fase bajó de 22,93 % a 12,35 %. En API 37 subió de 5,36 % a 8,73 %. La carga del anfitrión varió. No extrapolar a teléfonos.

### Resultados de G6 y condiciones de continuidad

- Los [17 GGUF originales](experiments/g6/results/) y el [anexo](experiments/g6_candidates/results/) se conservan separados. Los 16 candidatos añadidos tuvieron pruebas con pesos reales usando datos sintéticos. Se autorizó la descarga de los pesos públicos necesarios para esos ensayos en `Pulsys-modelos/nuevos`, sin aceptar condiciones en nombre de Salva. Sin entrenamiento ni gastos. Mantener fuera de Git los pesos, las transcripciones y los archivos individuales del banco externo.
- En los 23 perfiles de diálogo de CPU, el mejor recuento con historia propia fue 62/122 acciones correctas, igual que las reglas. Para ayuda con todas sus señales y persona, el mejor alcanzó 12/25. Con respaldo, 14 ayudas se pierden antes de cualquier consulta. El programa experimental puede atribuir una afirmación al hablante aunque la cita sea de su hermana. Un modelo más rápido no resuelve el fallo.
- Qwen3 0,6B Q4 no cumplió el criterio conjunto de mejora. En el AVD, el menor p95 de cuatro configuraciones fue de 54,00 s para el ejecutor. En PC se verificaron cargas simultáneas con agentes, CPU y la RX 9070 XT. El segundo barrido llegó a 204,04 casos estructuralmente válidos/min con seis modelos y un máximo de seis solicitudes Vulkan en vuelo. Se ajustó por caudal y margen del escritorio. No se cambiaron controladores. Mantener separadas las latencias aisladas.
- Salva eligió como dirección de investigación la opción B, con un modelo que propone y una política determinista que decide. No se ha portado el diálogo experimental a la app. Si se autoriza otro estudio, contrastar sugerencias de fragmentos con revisión expresa frente al formulario. No activar un modo automático ni usar los resultados como validación clínica.
- Comparación principal en `b416130159c2e044bc8dc978b34fe9dc50c57d53`, cuatro lotes en AVD en `4198df64497e103ea738aca95b8e94086f8bfa3f`, mediciones y comprobantes finales en `5f618ade08666f014ea23d6b34383db0af6269a7`, G6.8 en `244f7f3409af97307e29069d6fdc4afe90d089e5`. Para recuperar los demás hitos y el SHA de cierre, consultar `git log --oneline -- reviews/G6-evaluacion-ia.md`, `git rev-parse HEAD` y `git ls-remote --heads origin refs/heads/flutter-migration`.
- Validación del 19-dic con la base inicial. Formato global y control local completo correctos. En G6 pasaron 268 pruebas y 407 de los anexos con 13 subpruebas. `python -X utf8 -B -m experiments.g6_candidates.published` verificó 177 huellas en una extracción de Git aislada. El recálculo público utiliza las decisiones archivadas y comprobantes de los bancos externos.

El otro hilo de Salva confirmó el traslado de los pesos anteriores a gitTERA. Confrontó 43 archivos por SHA-256, 19 GGUF y los 17 registros de catálogo, y comunicó 10,36 GB liberados en C y 3,27 GB en D. Para las pruebas se usa la copia verificada de destino, con `G6/externo` para el catálogo y `gguf` para exportaciones. No intervenir en los originales, cachés ni archivos de otros proyectos.

### Decisiones pendientes

1. Mantener la versión manual o autorizar un estudio separado de sugerencias revisables. La integración definitiva de IA, voz y conversación requiere otra decisión.
2. Aceptar o ajustar el diseño después de revisar [la comparación visual](reviews/G4-diseno.md) y el APK.
3. Para completar [G3](reviews/G3-integracion-datos.md), disponer del contrato vigente y de un entorno de prueba autorizado con datos sintéticos. Permanecen pendientes las pruebas en hardware, TalkBack, iOS y VoiceOver. Una solicitud de ayuda guardada localmente nunca equivale a un acuse de Tierra.

## Referencia de entrada

La descripción siguiente se recibió antes de G0. Conserva el contexto histórico. Para retomar rigen el estado de arriba y el último informe del encargo.

**13 de diciembre de 2026 · Etapa 3.5 · Base local `flutter-migration` en `8610f7a`.** El trabajo de preparación sigue en el árbol local sin commit. Leer [AGENTS.md](AGENTS.md), [validación local](docs/calidad-local.md) e [informe de la etapa 3.5](reviews/etapa3-5-calidad-local.md). Confirmar las rutas y cambios actuales antes de editar.

## Qué se puede usar

- Flutter es el host móvil elegido. El recorrido completo es pulso manual, confirmación, corrección, reintento, historial efectivo, tendencia y zonas mediante Rust y SQLite. Today, History y Recommendations ya existen.
- La selección de tripulante, ayuda urgente, otros siete indicadores, escenarios DEMO, asistente y voz requieren trabajo. Los experimentos locales del asistente están separados del producto. Conservar los cambios ajenos.
- [Arquitectura](docs/estructura-flutter.md) y [revisión previa](reviews/etapa3-paginas-recheck2-astra.md). El plan inicial es histórico en los puntos sustituidos por la arquitectura. Instalar limpio y comprobar actualizaciones entre versiones de Pulsys.
- Los ensayos documentados en emuladores Android x86_64 cubren las API 26 y 37 sin red. Falta demostrar la persistencia de la misma lectura tras matar el proceso y actualizar, API 26 arm64 con poca RAM, TalkBack, iPhone físico y VoiceOver. La reapertura del adaptador en el mismo proceso cubre otra garantía.

## Próximo trabajo recomendado

1. Usar el inventario del informe para separar por responsabilidad el formulario, los mensajes y el historial de pulso. Mantener contrato, claves de accesibilidad, resultado observable y referencias visuales. Evitar un componente genérico antes del segundo uso real.
2. Aislar pasos de la prueba larga de integración conservando una ruta completa y los casos de recuperación. Priorizar luego las validaciones móviles que permita el equipo.
3. Con esa base, planificar el siguiente indicador y la ayuda urgente de la etapa 4. Confirmar nombres, DTO, errores, fuentes y criterios de cierre antes de repartir código.

## Relevo actual

> Antes de retomar, leer las instrucciones de Salva, AGENTS.md, el encabezado de ESTADO.md y el último informe. Verificar la rama, la revisión, los archivos nuevos y el SHA remoto. Conservar los experimentos y documentos ajenos que ya estaban sin seguimiento. Cualquier trabajo posterior a G6 sobre integración definitiva de inteligencia artificial, voz o conversación requiere una decisión nueva de Salva. En este encargo está autorizado el commit y push normal por hito a origin/flutter-migration con [skip ci] y verificación del SHA remoto. Las pruebas se ejecutan localmente.
