# Pulsys · Plan de entrega local G0–G6

Inicio 13-dic-2026 en Chile. Base fija `8610f7a631cdf65731e80e35eaf4649e21e5ad2f` de `flutter-migration`, incluida la preparación 3.5 recibida sin commit. [Estado](../ESTADO.md) y [controles](calidad-local.md). El dueño autorizó posteriormente commit y push por hito a esta rama. Se usa `[skip ci]` para mantener las pruebas locales. Sin despliegues, credenciales ni tráfico de producto. Prevalecen el encargo actual, la arquitectura Flutter y el híbrido sin rocas.

| Orden y responsable | Dependencia y cierre observable | Registro |
|---|---|---|
| G0 · Astra integra auditorías de Flutter, catálogo, datos y API | Inventario de recorridos y 32 comandos contrastado con Git y la preparación previa. Contratos y pruebas acordados. | [Auditoría](../reviews/G0-auditoria.md) |
| G1 · Sol por módulo, Astra integra | Desde G0. Formato global, deuda por responsabilidad y tipos de registros. Pulso, corrección, reintento, zonas e historial conservan pruebas y apariencia. | [Saneamiento](../reviews/G1-saneamiento.md) |
| G2 · Datos Rust, adaptador, UI y pruebas por separado | Desde G1. Catálogo, recibos, alertas, eventos, DEMO y exportación offline. Verificar SQLite, FFI y consumo real con identidad de la lectura. | [Funcionalidades](../reviews/G2-funcionalidades.md) |
| G3 · Datos externos y tripulación | Desde G2. Contratos comprobables, escenarios ficticios identificados, historial y cadena por persona. Fallos sin pérdida ni falsa recepción. Registrar qué requiere backend. | [Datos](../reviews/G3-integracion-datos.md) |
| G4 · Dirección Astra y propuestas independientes | Tras fijar recorridos. Revisar imágenes y movimiento, componer el híbrido, inspeccionar capturas en cuatro anchos y a 2×. La aceptación estética corresponde a Salva. | [Diseño](../reviews/G4-diseno.md) |
| G5 · Integración y revisión independiente | Desde G4. Validación completa, APK de demostración, pruebas en AVD, reinicio y actualización, mediciones y limitaciones de hardware. | [Validación](../reviews/G5-validacion.md) |
| G6 · Banco independiente y ejecución aislada | Después de G5. Recuperar v0–v2 y contrato de extracción, contrastar reglas y modelos locales con datos ficticios, medir errores y costes. Detenerse ante la decisión de IA, voz y conversación. | [Evaluación](../reviews/G6-evaluacion-ia.md) |

## Ampliación de G6

En la ampliación de G6 del 14-dic-2026 Salva encargó investigar y después probar en paralelo todos los candidatos propuestos. Reutilizar las 17 mediciones congeladas. Mantener aparte el control del separador de Gemma, el banco sintético de Hugging Face y las 16 incorporaciones, incluidas las seis variantes de decisión. Separar la intención, la extracción y la política. Se permiten únicamente los pesos públicos necesarios en `Pulsys-modelos/nuevos` de gitTERA. No aceptar condiciones por el dueño, pagar, utilizar datos reales, entrenar ni integrar. Paralelizar la preparación y las pruebas cualitativas. Medir una ejecución por dispositivo cada vez y declarar incompatibilidades, recursos y límites. Verificar procedencia, idiomas, plantillas, restricciones de licencia y compatibilidad. Separar viabilidad documental, prueba ejecutada y límites. La detención sigue en G6.9.

## Fluidez y estabilidad en G4 y G5

Salva pidió revisar en G4 y repetir en G5 la fluidez y estabilidad con la app en un AVD de prueba. Comparar gestos, botones, Atrás, filtros y desplazamiento, mapa corporal, pulso, diálogos, teclado, toques repetidos, inversión a mitad de transición y recorrido libre. Comprobar foco, posición de desplazamiento, cápsula, barra inferior y blancos táctiles al pulsar, mantener, soltar, cancelar y cambiar de estado. Conservar reflujo por teclado, áreas seguras, ampliación de texto y movimiento reducido. Reproducir y corregir la causa, repetir lo afectado y registrar clips antes y después y tiempos de fotograma en profile si el entorno lo permite. Distinguir emulación de hardware.

Astra reserva el estado, informes, manifiestos, locks, generadores y compilaciones compartidas. Asigna rutas exclusivas por oleada. El autor prueba lo afectado y un revisor independiente busca contraejemplos. Persistencia, FFI y reglas clínicas requieren dos dictámenes independientes. Cada P1 o P2 deja el hito abierto. Registrar comandos, huellas y límites por entorno. Las restricciones de hardware y del backend se documentan sin frenar las tareas independientes.
