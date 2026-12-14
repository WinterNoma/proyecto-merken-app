# Pulsys · Relevo de la migración

## Encargo vigente G0–G6

**G6 en curso · G0–G2 y G4–G5 HECHOS · G3 PARCIAL.** [Plan maestro](docs/plan-maestro-pulsys.md) y [matriz de partida](reviews/G0-auditoria.md). Inicio 13-dic-2026, 23:27 Chile. Base fija `8610f7a631cdf65731e80e35eaf4649e21e5ad2f` en `flutter-migration`. Conservados los cambios de preparación 3.5. El dueño pidió después un commit y push por hito completado a esta rama. El desarrollo y las pruebas siguen siendo locales, sin despliegues ni operaciones con servicios de salud. Detenerse al terminar la evaluación experimental G6.

| Entrega | Estado verificado en `origin/flutter-migration` |
|---|---|
| [G0](reviews/G0-auditoria.md) | HECHO. Inventario, 32 comandos del host anterior y barrera local. `da7e886870807954b4bf4202da619d7bc86d154f` |
| [G1](reviews/G1-saneamiento.md) | HECHO. Formato global y separación de responsabilidades. `771cc1ea361895cd9293991556428ba955e74422` |
| [G2](reviews/G2-funcionalidades.md) | HECHO en alcance local. Indicadores, síntomas, eventos y ayuda local, filtros, correcciones, DEMO, exportación y recomendaciones deterministas. `0fe19287f3bf624be834808b957f487fe27f3e7e` |
| [G3](reviews/G3-integracion-datos.md) | PARCIAL. Tripulación, telemetría y reanudación con fuentes marcadas como simuladas. Falta el contrato vigente y un entorno autorizado de prueba. Sin recepción por Tierra. `27b0cfc9a2656d55673f5f3597e5bfa587e0d1f8` |
| [G4](reviews/G4-diseno.md) | HECHO técnicamente. Híbrido móvil, 14 zonas, ampliación de texto y revisión de gestos. Aceptación estética de Salva pendiente. `f455facd2d0764758b381525058ba1a5a61d9d98` |

[G5](reviews/G5-validacion.md) pasó la barrera local con 4 pruebas Python, 388 Rust y 3 omitidas, 256 Flutter y 8 pruebas Python adicionales de rendimiento. 77 avisos de tamaño, cero excesos y cero errores. Se verificaron las integraciones, actualización y persistencia sin conexión en Android 26 y 37 x86_64. El perfil de fotogramas varía con la carga del PC. Quedan sin probar el rendimiento de hardware físico, TalkBack, iOS y VoiceOver. [Recorrido del APK](reviews/G5-android/recorrido-37.mp4), comparaciones de [History](reviews/G5-android/historial.mp4), [Profile](reviews/G5-android/perfil-37.mp4) y [Pulse](reviews/G5-android/pulso-37.mp4).

El APK vigente de prueba es `F:/Pulsys-local/8610f7a/Pulsys-1.0.1-2-G5.apk` con firma de desarrollo, 1.0.1+2 y SHA-256 `5181e68c27474ffbf1ac059f0979f3ebde3ece9f12494b948e6879eaf3af6de7`. Para recorrer el diario con datos sintéticos, en una instalación de prueba vacía abrir Local profile y seleccionar Routine. No se activan voz ni modelos. Los APK anteriores se conservan como referencias de las mediciones. El registro de los hitos de G5 está en Git y en su informe.

G6.1–3 en `bc2199431bdc84bad31fa4137fed0da48e567965`, banco G6.5 en `203dcaa949bc05ad7b230fc07a53cf163a689879`, instrumentación en `df90b6b22b0cb21142e37802e403855a2d9fcdfe`, comparación de registros en `dc6af4b0621100e39d5fd1ebd4a52270a3ccdbce`. [G6.4 y G6.6–7](reviews/G6-evaluacion-ia.md) en `c6c34d8a9ec4220c7675b99b87a7166275a71058`. Qwen3 0.6B Q4 no supera el criterio. En español redujo los aciertos de hechos en N en 36,36 puntos y de intenciones en I en 17,86. El host con Q4 en recorrido propio mostró ayuda en 14/25 turnos esperados, más 9 falsas. No perder las reservas sobre reglas, R7 y el intérprete Rust. Comparación principal en `b416130159c2e044bc8dc978b34fe9dc50c57d53`. Repetición sin pesos desde un archivo Git aislado, 148 pruebas y métricas idénticas. La primera captura Android de Q4 cerró 20/20 por plazo, pico de 900,38 MiB con cuatro hilos. Construidas y verificadas las variantes. Publicado el lote de Android en `368e8ecc3529938788cddcbf2a2aa6b20bca17e0`. El diagnóstico `51c4370e15ea9248a6cf604a31bc490558d28081` identifica 14 ayudas de 25 que el respaldo ya omite en español antes de poder consultar al modelo. Se cerraron cuatro lotes Android sin red en un AVD de 2 CPU virtuales y se comprobó la salida del emulador. Con 2 hilos y 2.048 tokens, 19 finales normales de 20, un JSON truncado, p95 de 54,00 s y pico del ejecutor de 703,32 MiB. La ayuda de E01.1 solo apareció al reproducir la respuesta PC original. R7 se ejecutó fuera de Android. NO VERIFICADO en dispositivo físico. Los cuatro lotes constan en `4198df64497e103ea738aca95b8e94086f8bfa3f`. En Windows, aun igualando hilos y contexto, se mantuvo la diferencia de ayuda de E01.1 frente al AVD. Se verificó la compilación aislada para ARM64 sin ejecutarla. Los tiempos de extremo a extremo y la compilación de ARM64 están en `43488eadc54111edc59e43fac8ec7558b6c81f74`.

En la ampliación de G6 del 14-dic-2026 Salva encargó investigar y después probar en paralelo todos los candidatos propuestos. Reutilizar las 17 mediciones congeladas. Mantener aparte el control del separador de Gemma, el banco sintético de Hugging Face y las 16 incorporaciones, incluidas las seis variantes de decisión. Separar la intención, la extracción y la política. Se permiten únicamente los pesos públicos necesarios en `Pulsys-modelos/nuevos` de gitTERA. No aceptar condiciones por el dueño, pagar, utilizar datos reales, entrenar ni integrar. Paralelizar la preparación y las pruebas cualitativas. Medir una ejecución por dispositivo cada vez y declarar incompatibilidades, recursos y límites.

El otro hilo de Salva confirmó el traslado de los pesos anteriores a gitTERA. Confrontó 43 archivos por SHA-256, 19 GGUF y los 17 registros de catálogo, y comunicó 10,36 GB liberados en C y 3,27 GB en D. Para las pruebas se usa la copia verificada de destino, con `G6/externo` para el catálogo y `gguf` para exportaciones. No intervenir en los originales, cachés ni archivos de otros proyectos.

Se ejecutaron y reprodujeron los 17 GGUF de la comparación inicial. Ninguno supera el criterio conjunto N e I. Protocolo del anexo e inventario de 38 sesiones en `7d1fab164b7e444165ca45f1dcf558cfd04200ab`. Réplica de Gemma en `72e00c17c37c64994bbe7d23164da313760e6bd3`. Recuperó todos los objetos cortados por el separador con el mismo prompt, con 52/122 acciones correctas en español antes y después. En los 80 contrastes externos, Qwen3 1,7B Q4 acertó 18/32 mixtos antes de validar y 0 después. Separadas las pérdidas por citas y los conflictos de atribución en `d8664ceafe3fe880bdb0777c2fd9ef5c442b5d1a`. Verificados 67 archivos para los 16 candidatos nuevos, todos con prueba cualitativa. Preparados y revisados los adaptadores y el motor complementario. En curso las mediciones individuales de intención, alcance y extracción. El contraste de Laya muestra una discrepancia entre 732 veredictos al cambiar de motor. Quedan la síntesis y recomendación de G6.8–9. Los P1 de R7 impiden su adopción. El cierre corresponde a la decisión de Salva en G6.9, sin activar IA ni voz.

El dueño autorizó commit y push normal a `origin/flutter-migration` por cada hito, siempre con `[skip ci]`, comprobación de SHA por `git ls-remote` y sin lanzar Actions.

Salva pidió revisar en G4 y repetir en G5 la fluidez y estabilidad con la app en un AVD de prueba. Comparar gestos, botones, Atrás, filtros y desplazamiento, mapa corporal, pulso, diálogos, teclado, toques repetidos, inversión a mitad de transición y recorrido libre. Comprobar foco, posición de desplazamiento, cápsula, barra inferior y blancos táctiles al pulsar, mantener, soltar, cancelar y cambiar de estado. Conservar reflujo por teclado, áreas seguras, ampliación de texto y movimiento reducido. Reproducir y corregir la causa, repetir lo afectado y registrar clips antes y después y tiempos de fotograma en profile si el entorno lo permite. Distinguir emulación de hardware.

El recorrido rápido de partida pasó con 4 pruebas Python, 17 Rust y 18 Flutter. El formato Rust global falló en los dos archivos ya identificados. Evidencia y copia de los APK previos en `F:\Pulsys-local\8610f7a`. El historial siguiente describe la entrega recibida y queda subordinado al nuevo plan.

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
