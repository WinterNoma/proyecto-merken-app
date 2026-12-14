# Pulsys · Relevo de la migración

## Encargo vigente G0–G6

**G5 en curso · G0–G2 y G4 HECHOS, G3 PARCIAL.** [Plan maestro](docs/plan-maestro-pulsys.md) y [matriz de partida](reviews/G0-auditoria.md). Inicio 13-dic-2026, 23:27 Chile. Base fija `8610f7a631cdf65731e80e35eaf4649e21e5ad2f` en `flutter-migration`. Conservados los cambios de preparación 3.5. El dueño pidió después un commit y push por hito completado a esta rama. El desarrollo y las pruebas siguen siendo locales, sin despliegues ni operaciones con servicios de salud. Detenerse al terminar la evaluación experimental G6.

[G3](reviews/G3-integracion-datos.md) se verificó en origen `27b0cfc9a2656d55673f5f3597e5bfa587e0d1f8`. 388 Rust (3 omitidas), 206 Flutter y 1 integración Android 26. El APK recuperó a Demo Avery y su recibo tras cierre real sin red. Pendientes el contrato de servicio vigente y su entorno autorizado. Sin tráfico de producto ni recepción ficticia.

[G4](reviews/G4-diseno.md) en `f455facd2d0764758b381525058ba1a5a61d9d98`, 239 Flutter y 2 integraciones en API 26. [G5](reviews/G5-validacion.md) en curso. G5.1 en `9bd3c59538a7eb8fd1ace1b1421614276b0bdc26` y G5.9 en `c76d5f6549c4b0c55bb120dd24b53e75ee090822`. G5.10 en `cd92361f3cd09b1fae077cee9d0c517e96c2752d`. APK local `F:/Pulsys-local/8610f7a/Pulsys-1.0.1-2-demo.apk`, 1.0.1+2 de pruebas. Calidad integrada correcta con 4 pruebas Python de calidad, 388 Rust (3 omitidas), 249 Flutter y 8 Python de instrumentación aparte. Revisados los cambios de navegación, publicación del historial, recuperación de pulso, movimiento ambiental y análisis de rendimiento. En API 26 se comprobó el salto de versión en la variante de cualificación y, en el APK final, la persistencia tras cierre real, gestos, inversiones, posiciones y teclado sin red. G5.7 HECHO en API 26, [evidencia](reviews/G5-validacion.md) en `c46a5b43fa288987c31c9928913329bd5e556a82`. La [comparación grabada](reviews/G5-android/historial.mp4) muestra el salto al salir sin guardar y la vuelta a la fila correcta con 30 lecturas. Se conservan el filtro 6 h y la posición tras pasar por Today. Pasó Atrás de Android desde Today. G5.3–5 en `55d1117766d536521632f2a64bb74c4b026dcc14`, comprobados en API 37 con el salto directo 1.0.0+1 → APK de entrega sin cambiar la instalación, con nota y hora tras cierre de proceso y sin red. G5.8 en `9bff0b81eef2178a43fb88a9d3d6f086c9619a2a`. En API 37 pasaron texto al doble, movimiento reducido y las series de 30 y 2.000 lecturas. Los tiempos de ráster variaron con la carga de Windows. Se descartó el cambio experimental de fondo tras verificar los 48 destinos y 952 fotogramas. G5.2 y G5.6 HECHOS. Cuatro integraciones offline por dispositivo, ocho ejecuciones correctas. En Recommendations se identifica el aviso por su nodo accesible, se rechazó la mutación oculta y se verificaron ambos AVD tras restaurar las fuentes. Falta el cierre de la revisión conjunta G5.11 antes de G6. La aceptación estética corresponde a Salva. El dueño autorizó commit y push normal a `origin/flutter-migration` por cada hito, siempre con `[skip ci]`, comprobación de SHA por `git ls-remote` y sin lanzar Actions.

Salva pidió revisar en G4 y repetir en G5 la fluidez y estabilidad con la app en un AVD de prueba. Comparar gestos, botones, Atrás, filtros y desplazamiento, mapa corporal, pulso, diálogos, teclado, toques repetidos, inversión a mitad de transición y recorrido libre. Comprobar foco, posición de desplazamiento, cápsula, barra inferior y blancos táctiles al pulsar, mantener, soltar, cancelar y cambiar de estado. Conservar reflujo por teclado, áreas seguras, ampliación de texto y movimiento reducido. Reproducir y corregir la causa, repetir lo afectado y registrar clips antes y después y tiempos de fotograma en profile si el entorno lo permite. Distinguir emulación de hardware.

El recorrido rápido de partida pasó con 4 pruebas Python, 17 Rust y 18 Flutter. El formato Rust global falló en los dos archivos ya identificados. Evidencia y copia de los APK previos en `F:\Pulsys-local\8610f7a`. El historial siguiente describe la entrega recibida y queda subordinado al nuevo plan.

## Referencia de entrada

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

## Mensaje de arranque opcional

> Retoma Pulsys en la carpeta nasa.spaceapps. Lee AGENTS.md, ESTADO.md y el informe de la etapa 3.5. Contrasta la base y el árbol local sin perder cambios previos. Prepara el siguiente cambio de la etapa 3.5 con un alcance acotado y pruebas de comportamiento. Usa validación exclusivamente local y hasta 100 subagentes concurrentes en todo el árbol según trabajo útil. Registra los resultados y pendientes en un informe y actualiza este relevo. No hagas commit ni publiques.
