# G4 · Diseño y accesibilidad de Pulsys

**PARCIAL · En desarrollo sobre `27b0cfc9a2656d55673f5f3597e5bfa587e0d1f8`.** Se conservan la marca PULSYS, las acciones del diario y los resultados de Rust. La vista de micrófono es un efecto explicativo local. La entrada de datos sigue siendo manual.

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
