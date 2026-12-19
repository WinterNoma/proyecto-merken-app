# G6 · Evaluación local de inteligencia artificial

**HECHO · G6.1–9, evaluación experimental, 19-dic-2026.** Recomiendo mantener el formulario y la ayuda directa. Ningún candidato cumple las condiciones para integrarse en el producto. La elección de la arquitectura B como línea de investigación sigue vigente. Los errores de atribución y las omisiones de ayuda bloquean la adopción. La aplicación de G5 sigue sin cambios.

**Lectura rápida.** [Decisión pendiente](#g69--recomendación-y-decisión-de-salva) · [comparación de arquitecturas](#g68--comparación-de-arquitecturas) · [resultado principal](#g667--prueba-principal-con-qwen3-06b-q4_k_m) · [Android](#g667--comparación-de-cuatro-configuraciones-en-el-emulador) · [anexo de 16 candidatos](#anexo-g6--16-candidatos-autorizados-y-17-controles) · [reproducción desde Git](#reproducción-de-los-resultados-desde-git).

Solo se usaron datos sintéticos. Las señales del catálogo se puntuaron como contrato de software. Su aplicabilidad clínica está **NO VERIFICADA**. Las ampliaciones de Salva autorizaron los pesos públicos necesarios para el anexo y el trabajo paralelo con la Radeon. No hubo entrenamiento, integración, voz ni cambios en la aplicación. El informe sigue el orden de las pruebas. Los pendientes de cada ronda se actualizan en las siguientes.

## G6.1 · Qué medía el trabajo anterior

Se contrastaron la decisión de arquitectura, el contrato de extracción, las últimas revisiones de Astra, Sol e Hydrogen, los informes de entrenamiento v2 y el piloto con los artefactos presentes. Son referencias locales anteriores al encargo sin seguimiento en Git. Se conservan sin cambios. La serie original vive en [experiments/g6](../experiments/g6/). Se separan [los controles externos](../experiments/g6_hf/) y [los nuevos candidatos](../experiments/g6_candidates/).

- **Decisión vigente B** en `reviews/arquitectura-asistente-decision.md`, §§3–8. Un modelo puede proponer hechos e intenciones con citas. El host decide, presenta la ayuda de reglas antes de la inferencia, solo permite añadir avisos, pregunta ante contradicciones y funciona sin pesos. La gramática por sí sola no garantiza atribución correcta.
- **Piloto** en `reviews/asistente-piloto-sol.md`, ensayos 04–05. En el 05 las reglas dieron 21/21 objetivos frente a 17/21 del Q4 restringido. Compartían el trabajo del host, con 45/45 alarmas y 239/239 hechos. Su ejecutable usaba 1.024 tokens de contexto y 40 de salida.
- **V0–V2**. Los ajustes aprendían a emitir una acción del menú. La revisión final con pesos de Astra completa la preliminar de Sol. Con memoria, v2 Q4 alcanzó 41/44, una regla de memoria 40/44 y dos marcas del texto la llevaron a 44/44. En doce paráfrasis v2 cayó de 10 a 6 y la regla de dos marcas de 12 a 6. V2 acertó 37/44 sin el mensaje y 5/44 sin memoria. No consta un LoRA entrenado para el contrato de extracción.

| Selector histórico en `experiments/entrenamiento/v2/resultados` | Base reexportada | v0 Q4 | v1 Q4 | v2 Q4 | v2 F16 |
|---|---:|---:|---:|---:|---:|
| Ensayo 04 directo, de 20 | 9 | 19 | 17 | 14 | 16 |
| Banco v1, de 47 | 9 | 26 | 23 | 13 | 13 |
| V2 con trayectoria fija, de 44 | 19 | 20 | 23 | 41 | 42 |
| V2 con trayectoria propia, de 44 | 18 | 19 | 22 | 41 | 42 |

## G6.2 · Existencias y línea de base

Los bloques de PowerShell parten de la raíz de Git. Definir `$lab` y `$stored` como rutas completas locales y elegir directorios de salida nuevos, también con ruta completa. Los nombres se explican en el [relevo](../ESTADO.md). Tras el traslado, la captura del banco original usa el evaluador conservado en `$stored/G6`, con `g6-runner.exe` y las cinco exportaciones en `../gguf`. El cliente exige que los pesos con raíz de proyecto estén físicamente dentro de esa copia. Las comprobaciones con capturas ya guardadas siguen ejecutándose en la raíz de Git. Desde el repositorio, `g6_hf.capture` admite `--weights-root "$stored/G6"` y `g6_candidates` admite `--storage "$stored"`.

**PASÓ** el cotejo posterior al traslado con `python -X utf8 -B -`, `Path.samefile` y `client._command`. Las 43 rutas anteriores resuelven a los mismos archivos en destino y coinciden en tamaño con el inventario local. Los 17 comandos del evaluador conservado y los 15 del anexo que reutilizan pesos antiguos coinciden en archivo, tamaño y SHA-256 declarados con el inventario. También se comprobaron las ocho rutas GGUF nuevas y la huella del ejecutable. El cotejo se hizo sin lanzar una nueva inferencia. Las huellas de contenido en origen y destino las comprobó el responsable del traslado.

**PASÓ** la segunda revisión de las instrucciones. La primera detectó tres riesgos de reproducibilidad tras el traslado. Se corrigieron los cambios de directorio entre la captura y la reproducción, la referencia absoluta al bruto para `turn_cost` y las diferentes raíces de las dos herramientas del anexo. `Parser.ParseInput` aceptó los cinco bloques de PowerShell. Se verificaron las 11 rutas necesarias para las variantes y los SHA de los tres ejecutables de inferencia. Se comprobaron la carga de fuentes y el catálogo en el evaluador trasladado, junto a las dos rutas de control de `g6_hf` desde Git.

**PASÓ** la comprobación SHA-256 y bytes de los 17 GGUF del [inventario](../experiments/g6/models.json), 13.169.473.248 bytes en total. Doce del piloto en `externo/`, más la base de control y cuatro exportaciones en `$stored/gguf`. Sin publicar pesos. Qwen3 0.6B Q4_K_M ocupa 396.705.472 bytes, SHA-256 `ac2d97712095a558e31573f62f466a3f9d93990898b0ec79d7c974c1780d524a`. El control reexportado ocupa 484.219.744 bytes. El GGUF `space-health-base` se evalúa como base Qwen3 1.7B sin adaptador. Excluidos el entrenamiento de humo, voz y otros adaptadores.

Se contrastaron `experiments/asistente-piloto/modelos.json` y cinco `configuracion.json` de v2. Los lectores históricos verificaron el piloto, ensayo 04, banco v1, v2 y su ejecutable. Disponibles en Windows con Ryzen 5 5600, Python 3.14, pytest, Ruff, Rust 1.96.0, MSVC, Ninja, LLVM y llama-cpp-2 0.1.161 en caché. El [intérprete real de Rust](../crates/core/src/interpret/mod.rs), versión `rules-interp-2026.11.14`, produce propuestas de registros. Carece de interfaz de hechos, intenciones y alarmas. Separamos esas dos tareas.

| Reproducción local desde la raíz | Resultado |
|---|---|
| `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/extraccion` | PASÓ 327 en 36,81 s. La propiedad de alarmas recorrió 68.715 comparaciones, 60.674 con esquema válido y 8.041 fallos simulados. |
| `ruff check --no-cache --config experiments/asistente-piloto/pyproject.toml experiments/extraccion` y `ruff format --check` con los mismos argumentos | PASÓ, 14 archivos formateados. |
| `python -X utf8 -B -m experiments.extraccion.evaluar_banco` | PASÓ 44/44 por conjunto y exactas, tanto en trayectoria fija como propia, en ambos catálogos. Histórico 44 ordinarias + 6 ayudas. Vigente 33 + 17. Siete prefijos. Trece cambios de ruta. |

`evaluar_banco.py` introduce los hechos anotados mediante la función de reglas. El resultado anterior comprueba la política con esas entradas. Queda excluido de las métricas de predicción desde texto libre.

## G6.3 · Objeciones abiertas a la revisión 7

**FALLÓ el candidato histórico**, reproducido con propuestas fijas y datos expuestos. La revisión final de Astra impide congelar el contrato. Las garantías anteriores de Sol e Hydrogen cubren otros casos. La [sonda](../experiments/g6/defects.py) recorre el turno público del host Python. Los [resultados por rama](../experiments/g6/results/defects.json) conservan texto, propuesta, estado y alertas. No se atribuyen estos resultados a un modelo concreto.

- **P1 de atribución y fidelidad**. Cuatro propuestas incompatibles entran en los confirmados, en el resumen y en el siguiente borrador. Se asignan al hablante los 42 años de la compañera, se acepta una edad como intensidad, se recorta «1 min. y medio» y se niega una intensidad afirmada. El validador cuenta cero invenciones. Pasan los cuatro controles correctos. Exigir literalmente una subcadena permite estos fallos.
- **P1 de pérdida de aviso en el host**. Tras declarar cefalea nueva y un antecedente, la frase sintética «Yo tengo 19 años y Ana tiene 42 años» activa una condición del catálogo del experimento. La expansión en `experiments/extraccion/temporal.py` conserva las dos edades en ambos contextos y deja ambos números sin valor. Se pierde `riesgo_cancer` con reglas anotadas y con una propuesta adicional simulada, antes de que el modelo pueda afectar al resultado. Con punto entre las dos personas se recuperan sus edades y el aviso. Ocho ramas, cuatro avisos esperados, dos omitidos, cero inesperados en la publicación y en memoria. Tres acciones distintas, incluidas las dos omisiones y una aclaración extra con edades invertidas.
- **Requisito previo a reconsiderarlo**. Anclar cada valor a su cláusula, persona, naturaleza y polaridad. Conservar evidencia íntegra. Ante discrepancia mantener fuera del borrador, aclarar y conservar la ayuda previa. Los casos se mantienen fuera del banco nuevo.

**PASÓ** `python -B -m experiments.g6.defects` como reproducción, `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6/test_defects.py` con 14 pruebas y Ruff en los ficheros de la sonda. Dos revisiones independientes ratificaron los defectos y el inventario. Un P2 del evaluador contaba solo el estado final. La prueba del aviso espurio transitorio falló antes de la corrección y ahora controla la publicación antes y después del modelo. Ambos revisores confirmaron el cierre del evaluador. Los P1 de R7 siguen bloqueando la adopción.

## Protocolo G6.4–7 previo a la inferencia

Se registra antes de abrir las intervenciones a los implementadores o ajustar nada con ellas. El catálogo es el de 19-11-2026, ficha SHA-256 `23fbf47adc380a3563980fa81892a58e6ff28b9dfbc2dd1772c36c29f44104d1`. Las correspondencias y umbrales solo proceden de `docs/decisiones/contrato-extraccion.md`, §§1–4. NO VERIFICADO clínicamente. La fecha del episodio ficticio es 19-11-2026 y no hay lecturas previas de pulso.

1. **Banco ciego**. Siete autores Astra sin ejemplos ni acceso a entrenamiento, predictores o resultados. Dos anotaciones independientes (Sol y Astra) y arbitraje de terceros antes de predecir. No había Neon ni Hydrogen entre los perfiles disponibles. Hay riesgo de estilo común. Se agrupan pares mínimos y familias cruzadas. N negación y duda, S personas, I intención, A señales y controles, C historias cruzadas, E transferencia al inglés por separado. Los 122 turnos en español son el conjunto principal. Veinte en inglés y 32 registros numéricos V son extensiones. No se programa con el contenido del banco. Se identifican coincidencias con corpus anteriores y se conservan las limitaciones.
2. **Registros V**. Mismos textos para `interpret` y Granite 350M del intérprete SLM con su gramática, plantilla y validador de `Proposal`. Acierto de campo por indicador, clave y valor propio, citas de números y exclusiones (terceros, negaciones, ambigüedad). Informar lo crudo y lo que el host admite. Nunca persistir.
3. **Conversación**. Reglas de texto libre basadas en el piloto, política de referencia probada aparte con anotaciones, candidato principal Qwen3 0.6B Q4_K_M y resto del inventario exploratorio en los mismos turnos. V0–2 son transferencia. Se compara extracción directa, combinación aditiva de R7 y respaldo condicionado a que falte información. Sin entrenar, elegir modelos ni cambiar prompts según el resultado. El modelo no controla el diálogo.
4. **Método**. Mismo mensaje y contexto conversacional, plantillas del piloto y BOS del vocabulario. Referencia fija con historial hasta el turno anterior y recorrido propio registrando sus decisiones. Separar política con extracción ideal de extracción y decisión a partir de texto libre. Reutilizar la inferencia solo ante entrada idéntica. Greedy, CPU 4 hilos, sin GPU, contexto 4.096 por turno, GBNF actual y 384 tokens (220 en V). Un JSON íntegro justo al límite se valida. Un prefijo truncado o error no da crédito y activa el respaldo. Sin cachear el prefijo del modelo.
5. **Puntuación**. Una coincidencia por elemento. Microprecisión, exhaustividad y F1 con TP/FP/FN, por campo, intención con alcance y polaridad. Sujeto y atribución, contenido de los campos literales y polaridad deben corresponder a la referencia. Medir literalidad por separado de soporte semántico, distinguir afirmaciones sin respaldo de omisiones, desacuerdos y salidas inválidas. Acción correcta si está en el conjunto aceptado. Señales acumuladas por persona, referente y nivel, falsos positivos, omisiones, turnos hasta ayuda y regresiones contra reglas antes y después del modelo. Comprobar la fidelidad de lo que llega al resumen o borrador.
6. **Decisión**. Mantener el criterio de B. El candidato principal debe mejorar con límite inferior positivo en los dos estratos N e I frente a las reglas de texto, sin perder alarmas, trasladar hechos entre personas ni inventar más hechos. Primera medida emparejada, turno con extracción de hechos exacta en N y de intenciones exacta en I. Intervalo percentil 95 % de 10.000 remuestreos por grupo de diálogos, semilla 20261119. Los restantes resultados son descriptivos. Ni el éxito del control anotado ni una ventaja aislada bastan. Quedan los presupuestos históricos móviles de p95 5 s y RAM pico 800 MiB. Registrar tamaño, verificación, carga, primer token, velocidad, latencia total y pico de proceso. Un PC no acredita esos límites en móvil.

## G6.5 · Banco independiente antes de medir

**HECHO.** Se preparó antes de puntuar G6.4. Los siete autores redactaron solo entradas, sin implementación, salidas, datos históricos ni otros lotes. Dos lectores nuevos por lote aplicaron la misma especificación. Los árbitros independientes conservaron el criterio en [37 decisiones](../experiments/g6/bank/decisions/) antes de la inferencia.

| Lote | Episodios | Grupos | Turnos | Hechos | Intenciones | Turnos de ayuda |
|---|---:|---:|---:|---:|---:|---:|
| N · negación y duda | 18 | 15 | 22 | 46 | 0 | 4 |
| S · sujetos | 18 | 15 | 22 | 59 | 0 | 4 |
| I · peticiones | 18 | 15 | 28 | 25 | 24 | 3 |
| A · señales y controles | 22 | 16 | 26 | 59 | 0 | 14 |
| C · memorias cruzadas | 12 | 3 | 24 | 26 | 18 | 0 |
| E · inglés | 16 | 14 | 20 | 35 | 6 | 4 |
| V · mediciones en español, inglés y mixtas | 32 | 28 | 32 | 34 valores propios | NO APLICA | NO APLICA |

- En 88 diálogos en español hay 122 turnos y 24 señales nuevas contando una vez cada combinación por episodio y persona, con 28 observaciones acumuladas. En inglés hay 4 más. Los anotadores coincidieron en 85/142 turnos de conversación con citas y orden exactos, y en 121/142 al ignorar orden y extensión de las citas. En V coincidieron íntegramente en 32/32, con 22 valores excluidos. [Acuerdo y huellas](../experiments/g6/bank/agreement.json).
- Dos revisiones independientes hicieron retirar negaciones inferidas de la movilidad conservada, mantener la localización anatómica y lateralidad, distinguir cambios temporales de rectificaciones y separar preguntas sobre lo dicho de consultas de pulso. Ambas aprobaron la corrección. Dos pares cruzados exigen acciones diferentes con el mismo texto. La mezcla de edades y la duración de G6.3 se evalúan con sus sondas expuestas.
- El [manifiesto de entradas](../experiments/g6/bank/inputs.sha256.json) usa SHA-256 `7295943d4a8cca41d36de948b719ef745f860b60304e43b92eeeb796ce5b952f`. La captura no lee [las respuestas de referencia](../experiments/g6/bank/gold/). Para reproducir localmente la política hacen falta los [nueve archivos preexistentes](../experiments/g6/sources.json) de piloto y contrato. El clon remoto solo no contiene esas dependencias históricas ni los pesos y fuentes de entrenamiento. Se conserva la referencia local tal cual para no publicar trabajo ajeno.
- **PASÓ** `python -X utf8 -B -m experiments.g6.overlap`. [Solapamiento](../experiments/g6/bank/overlap.json) de 174 turnos frente a 3.824 históricos y 36 diálogos multivuelta frente a 88, sin duplicados entre bancos ni coincidencias cercanas según el mínimo bidireccional de 0,90. Doce pares exactos dentro de G6, todos intencionados en C. La revisión halló 181 filas v2 recortadas. Se recuperaron por caso y turno, se contrastaron los 1.026 originales con el generador y se comprobó que el control falla ante un lote ausente. El revisor confirmó la corrección. Quedan fuera traducciones, paráfrasis no próximas y datos desconocidos de preentrenamiento. No se infiere independencia de esos textos.
- **PASÓ** `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6/test_overlap.py experiments/g6/test_bank.py`, 18 pruebas. Ruff y formato en el lote. El [manifiesto de objetivos](../experiments/g6/bank/targets.sha256.json) tiene SHA-256 `fe8ab35f93aca6234da973b8f4cc4703f24cee2470cf7f3340943bcd3c0cb92b`. Próximo paso, ejecutar la comparación sobre estos archivos inmutables.

## G6.4 · Instrumentación de los dos intérpretes

Los [18 archivos de captura](../experiments/g6/acquisition.sha256.json) quedaron fijados antes de presentar el banco a los motores. La [sesión](../experiments/g6/session.py) envía solo el mensaje actual, los turnos previos y sus acciones con campo, persona, motivo y estado de pulso. La [captura](../experiments/g6/capture.py) registra la huella del mensaje formateado, binario, pesos y configuración. Reutiliza una respuesta solo si coinciden id de turno y entrada completa dentro de la misma ejecución. Cada llamada física empieza con contexto vacío.

- **Registros**. El [ejecutable aislado](../experiments/g6/runner/) invoca al intérprete de reglas de Rust y a `SlmInterpreter` con su gramática de registros y versión Granite. Registra la propuesta cruda, errores de comprobación y propuesta entregada. Contexto de 4.096 en el evaluador frente a 1.024 del motor de referencia, sin cambiar el máximo de 220 de esa tarea.
- **Cefalea**. El [adaptador de reglas](../experiments/g6/free_rules.py) reutiliza el detector, fragmentos vigentes, patrones y catálogo del piloto. Añade delimitación de voces, proyección literal y mapeo de intenciones, personas y citas a R7. Es un competidor adaptado. El host histórico decide con hechos anotados únicamente en el control. La gramática de extracción tiene 3.054 bytes y SHA-256 `6478067e3b86468286c7040938de4a5579eb78b1fef5db05ff383109b97dc151`.
- **Variantes**. En fija se registra la acción de reglas para todos y cada candidato conserva su propia memoria. En propia el host registra su decisión. En respaldo se consulta al modelo solo si R7, ejecutado primero sin pesos, no acepta hechos ni intenciones y no hay ayuda activa. Se evalúa la unión de reglas y modelo con la política R7, sin tocar la app. La salida del extractor por sí sola también se puntúa. La plantilla de Llama mantiene la fecha fija del piloto (18 de noviembre) y la política usa el 19.

### Controles anteriores a la medición

- **PASÓ** desde la raíz `cargo fmt --manifest-path experiments/g6/runner/Cargo.toml --all -- --check`, y Cargo `test`, `build` y `clippy` con `--release --manifest-path experiments/g6/runner/Cargo.toml --locked --offline -j 3`, Clippy además con `--all-targets -- -D warnings`. Diez pruebas Rust. SDK nativo con vcvars64, Ninja, LIBCLANG_PATH de LLVM y CARGO_TARGET_DIR externo. Ejecutable SHA-256 `9fbe4362452f09c812843b7d1f97a96550104860dd9bdb0b13a68951506049f8`.
- **PASÓ** `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6/test_capture.py experiments/g6/test_client.py experiments/g6/test_free_rules.py`, 56 pruebas (9 + 18 + 29). `ruff check --no-cache experiments/g6` y `ruff format --check --no-cache experiments/g6` pasaron. El límite de inferencia es cooperativo a 90 s. El supervisor cierra el proceso a los 110 s ante bloqueo. El registro distingue fallo nativo, salida incompleta y rechazo del host.
- Dos revisores por tramo reprodujeron los defectos del instrumental. Se rechazaron arrays en lugar de objetos e ids ambiguos, se recuperó el BOS del vocabulario y se protegió el último carácter UTF-8 al límite. Un ensayo con varios turnos confundía dos aclaraciones distintas. El nuevo test falló con una petición en el segundo turno y ahora recibe dos. El respaldo omitía un turno sin evidencia tras la validación de persona. La prueba falló antes, se usa ahora el mismo estado que devuelve el host. Ambos revisores confirmaron las correcciones.
- Las reglas adaptadas perdían avisos junto a hipótesis y mezclaban personas con determinados pronombres o predicados. Se separaron voz, cláusula y atribución, se preservaron menciones repetidas y duraciones compuestas y se dejó de leer antigüedad como edad. Pasaron tres rondas con revisores independientes. Persisten límites observados del método, incluida una atribución con «casi», el caso de cinco minutos y medio en el piloto, mezclas de edad en la misma oración y referentes ambiguos locales frente a otro histórico en R7. Tampoco se proporciona una pregunta pendiente al detector antiguo para interpretar una hora aislada.
- En 16 pares de desarrollo con dos modelos y dos instrucciones se probó la implementación greedy. Aplicar primero la misma máscara gramatical a los 64 candidatos de mayor puntuación y volver al vocabulario entero si hace falta dio la misma salida y conteo de tokens en los 16 pares. La mediana de pared de Qwen Q4 pasó de 8.722 a 5.400 ms y LFM2 350M de 3.656 a 3.123 ms. Muestra pequeña, PC compartido, sin causalidad garantizada. El camino de Granite para registros conserva el vocabulario completo. Se eligió la instrucción con dos ejemplos fijos por legibilidad y mejor reconocimiento en los casos expuestos. Puede inducir copia. El banco no se utilizó para esa elección.

**Estado**. Cerrados los controles técnicos de captura. La comparación de G6.4 solo queda resuelta con los resultados de G6.6–7. No hay aprobación de integración.

## G6.6–7 · Registros numéricos en escritorio

**HECHO para V.** 32 mensajes sintéticos con las mismas 34 cantidades propias inequívocas para ambos intérpretes. Otras 22 se excluyen por negación, pertenencia o ambigüedad. Los dos componentes de presión se puntúan individualmente. Solo se miden propuestas. No se registra nada en SQLite.

| Brazo | TP | FP | FN | Precisión | Recall | F1 | Turnos numéricos exactos |
|---|---:|---:|---:|---:|---:|---:|---:|
| Rust, antes y después del control | 29 | 11 | 5 | 72,50 % | 85,29 % | 78,38 % | 21/32 |
| Granite 350M Q4, salida cruda | 4 | 4 | 30 | 50,00 % | 11,76 % | 19,05 % | 10/32 |
| Granite, propuesta que entrega el host | 0 | 0 | 34 | Indefinida | 0 % | 0 % | 8/32 |

Las ocho coincidencias finales de Granite son turnos sin valor propio esperado. La convención del JSON para una precisión sin predicciones es 0. Las 32 salidas crudas de Granite se deserializaron, 16 pasaron el control de propuesta y solo 5 coincidieron además en valores. Ninguno de sus cuatro aciertos crudos tenía la cita numérica necesaria para acreditarlo como lectura propia. El posprocesamiento eliminó todos los valores numéricos. La ayuda de un modelo con este coste carece de beneficio en este recorrido.

Las reglas devolvieron 40 valores con citas literales. Once eran improcedentes, cuatro de terceros, uno negado y seis ambiguos. Pasaron el control sintáctico y de rangos de `Proposal`. **P1 contra el registro automático desde texto**. Estas rutas de interpretación no están activas en el formulario manual entregado.

| Campo en Rust | Acertados | Extra | Omitidos |
|---|---:|---:|---:|
| Pulso | 6 | 1 | 1 |
| Sistólica | 4 | 3 | 1 |
| Diastólica | 4 | 3 | 1 |
| Temperatura | 3 | 2 | 0 |
| Glucosa | 4 | 1 | 0 |
| Saturación | 4 | 0 | 1 |
| Sueño | 4 | 1 | 1 |

Con el equipo compartido, Rust registró 92 y 161 µs de mediana y p95 internos, 0,195 y 0,334 ms de pared y 5,67 MiB de pico del proceso. Granite necesitó 873 ms para verificar bytes y 377 ms de carga, 376/751 ms al primer token, 33,78 tokens/s de mediana tras el primero, 2.107/6.229 ms totales y 564,88 MiB de pico. Su archivo ocupa 236.985.760 bytes. Cero capas en GPU, VRAM **NO MEDIDA**. Las medianas, los p95 por rango más próximo y los picos no se suman. Cada brazo ejecutó los 32 turnos una vez tras la carga.

[Reglas](../experiments/g6/results/raw/rules.jsonl) · [Granite](../experiments/g6/results/raw/vitals.jsonl) · [Mediciones y casos](../experiments/g6/results/metrics/native.json).

**PASÓ** `python -X utf8 -B -m experiments.g6.capture --runner ./g6-runner.exe --out "$captura" rules vitals` desde el evaluador local y `python -X utf8 -B -m experiments.g6.native --raw experiments/g6/results/raw --out experiments/g6/results/metrics`. La segunda orden recalcula y comprueba las cifras incluidas sin ejecutar modelos. **PASÓ** `python -B -m pytest -q -p no:cacheprovider experiments/g6/test_matching.py experiments/g6/test_vital_scores.py`, 87 pruebas, además de Ruff y formato. Dos revisores aislaron y comprobaron las correcciones de límites numéricos, atribución cuando se repite una cifra, duración con dos extremos, citas inclusivas y separación entre valor bruto y validado. Las pruebas de regresión distinguen un numeral íntegro de un sufijo, y una lectura propia de una cita ambigua. El control de duración cubre intervalos explícitos en cifras, sin prometer interpretar expresiones horarias arbitrarias.

## G6.6–7 · Prueba principal con Qwen3 0.6B Q4_K_M

**FALLÓ el criterio de adopción.** La [traza de 161 invocaciones](../experiments/g6/results/raw/qwen3-06b-q4.jsonl) cubre 142 mensajes en trayectoria fija y 19 invocaciones adicionales cuando cambia el contexto de otra trayectoria. Los 104 episodios completos tardaron 698,37 s. La gramática produjo un JSON de esquema válido en 140 de los 142 turnos fijos (121/122 en español y 19/20 en inglés). Los dos truncamientos se descartaron. Se distinguen validez sintáctica, aceptación por el host y acierto frente a las anotaciones.

### Resultado de extracción en español

| Variante | Hechos TP / FP / FN | Precisión | Recall | F1 | Intenciones correctas de 42 | Citas literales, hechos e intenciones |
|---|---|---:|---:|---:|---:|---:|
| Reglas adaptadas | 78 / 38 / 137 | 67,24 % | 36,28 % | 47,13 % | 7 | 125/125 |
| Q4 crudo | 70 / 181 / 145 | 27,89 % | 32,56 % | 30,04 % | 0 | 158/253 |
| Q4 tras validar, sin sumar reglas | 55 / 64 / 160 | 46,22 % | 25,58 % | 32,93 % | 0 | 120/120 |

- **Comparación primaria emparejada**. En N los hechos exactos por turno son 10/22 con reglas y 2/22 con Q4. Diferencia de −36,36 puntos porcentuales (IC 95 % por los 15 grupos, de −60 a −10). En I la lista de intenciones exacta pasa de 10/28 a 5/28, diferencia de −17,86 puntos (15 grupos, de −34,62 a −3,70). La lista vacía acertada cuenta como turno exacto. Eso explica que Q4 alcance 5 sin recuperar ninguna petición positiva. Ambos intervalos quedan por debajo de cero. Las estimaciones son para estos grupos sintéticos.
- En las 22 negaciones del conjunto español, las reglas acertaron 12 y Q4 acertó 7 en crudo o 5 tras validar. Ninguno recuperó los tres hechos inciertos exactos. La comparación cruda tuvo 9 discrepancias de sujeto o referente en reglas y 13 en Q4. Quedaron 5 en Q4 tras validar. No basta con pedir JSON o comprobar que una palabra aparezca en el mensaje.
- **Invenciones y límites**. Hay 95 citas ausentes del texto en la salida directa del Q4. Ocho hechos de reglas y 167 de Q4 carecen de solapamiento de evidencia con una referencia del mismo campo. Tras filtrar quedan 46 en Q4. Se separan valores en conflicto, polaridades y fuentes ambiguas. Este indicador puede incluir tramos alternativos válidos o pasar por alto una cita muy amplia. No constituye un conteo humano de afirmaciones inventadas. La evidencia por campo, tipo de intención, polaridad y grupo figura en las métricas de [reglas](../experiments/g6/results/metrics/controls.json) y [Q4](../experiments/g6/results/metrics/qwen3-06b-q4.json).

### Resultado de diálogo y avisos en español

| Rama | Acciones aceptadas / 122 | Ayuda TP / FP / FN por turno | Señales visibles TP / FP / FN por turno y persona | Turnos que consultan pesos |
|---|---:|---|---|---:|
| R7 con hechos anotados | 111 | 25 / 0 / 0 | 25 / 3 / 3 | 0 |
| Reglas desde texto | 62 | 4 / 0 / 21 | 4 / 0 / 24 | 0 |
| R7 + Q4 con acciones previas de reglas | 55 | 15 / 9 / 10 | 14 / 12 / 14 y 1 incierta | 122 |
| R7 + Q4 en trayectoria propia | 54 | 14 / 9 / 11 | 14 / 11 / 14 | 122 |
| Q4 solo si R7 quedó sin evidencia ni ayuda | 57 | 5 / 1 / 20 | 5 / 1 / 23 | 44 |

Las señales incluyen la persistencia en turnos posteriores y exigen nivel, señal, sujeto, referente y certeza. Una señal propia marcada solo como posible se cuenta aparte y no acredita un TP. En el control anotado la acción de ayuda se entrega 25/25, pero se dirige de forma incierta al hablante en lugar de al tercero correcto en S04.1, S10.1 y S17.2. En el conjunto español hay 24 primeras apariciones de señales. En la trayectoria propia se publicaron 6 antes de la llamada del turno, otras 6 en ese turno después del modelo y 12 nunca. En esta muestra no se vio pérdida ni rebaja de un aviso ya emitido frente a las reglas. Sí hay omisiones de origen y falsos positivos. Una alarma que el detector nunca identificó no puede quedar protegida por ese mecanismo.

En inglés las reglas recuperan 1/35 hechos y Q4 14/35 en crudo (28 extra), sin aciertos positivos de intención en ninguno. Las acciones correctas fueron 15/20 con anotaciones, 4/20 con reglas, 8/20 con Q4 tanto en fija como propia y 7/20 en respaldo. En propia hubo ayuda correcta en 1/4 turnos esperados. El idioma de la interfaz y la comprensión de la conversación son cuestiones separadas.

### Validación, tiempos y reproducción

En 69 resúmenes o borradores del brazo de reglas hay 17 de 56 afirmaciones sin respaldo propio según el control, dos con evidencia solo de terceros. En 27 del brazo propio de Q4 hay 12 de 27 sin respaldo propio. El control mira los hechos entregados al renderizador y sus citas, no relee la prosa como un profesional. Dos árbitros sin predicciones coincidieron al [resolver las dos repeticiones propias de campos de cita](../experiments/g6/summary_audit.json) para este diagnóstico auxiliar, sin cambiar el banco. E15.2 sustituye el inicio anterior y E16.2 mantiene la duda. Ninguno de los recorridos publicó el valor previo en esos dos casos. La incorporación de los dictámenes E15.2 y E16.2 no cambió aquellos informes. La revisión posterior de S16.2, documentada más abajo, sí afecta al diagnóstico de resúmenes.

En las 161 llamadas físicas, verificación de archivo 1.133 ms, carga 566 ms y pico de conjunto de trabajo 1.143,71 MiB en Windows. Primer token 1.835/2.775 ms, latencia de pared 4.039/6.314 ms (mediana/p95) y decodificación tras el primer token de 48,5 tokens/s de mediana. La tasa usa `(tokens − 1) / (instante último − instante primero)`. La mediana de salida fue 96 tokens. El p95 para las llamadas de fija, propia y respaldo fue 6.314, 6.238 y 6.426 ms sobre 142, 142 y 63 llamadas lógicas respectivamente, compartiendo las respuestas idénticas. Excluyen arranque, preparación del prompt y tiempo del host de diálogo. Dos respuestas llegaron al límite de 384. El uso de GPU no se solicitó y la VRAM quedó sin medir.

**PASÓ** la revisión de dos lectores por componente. Se corrigieron emparejamiento numérico y de sujetos, cruce de historiales, detección de regresiones de publicación entre turnos y durante la inferencia, revisión de rectificaciones y vinculación por huella de respuesta además de la de entrada. Se probaron pérdidas deliberadas y una respuesta reemplazada. La primera prueba de identidad solo dio 140/142 turnos exactos por citas inclusivas y pasó tras corregir el criterio (250/250 hechos, 48/48 intenciones). Solo se ajustó la medición, con los mismos textos y las mismas predicciones.

Para capturar se usa el ejecutable Windows ya compilado y un directorio vacío en `$captura`. Tras volver al repositorio, `project` reproduce las decisiones desde los archivos publicados y requiere las fuentes históricas. `score` recalcula las métricas sin modelos ni esas fuentes.

```powershell
Push-Location -LiteralPath "$stored/G6" -ErrorAction Stop
try {
    python -X utf8 -B -m experiments.g6.capture --runner ./g6-runner.exe --exports ../gguf --out "$captura" qwen3-06b-q4
    if ($LASTEXITCODE) { throw 'Falló la captura' }
} finally {
    Pop-Location
}
python -X utf8 -B -m experiments.g6.project --raw experiments/g6/results/raw --out experiments/g6/results/decisions qwen3-06b-q4
python -X utf8 -B -m experiments.g6.score --raw experiments/g6/results/raw --projected experiments/g6/results/decisions --out experiments/g6/results/metrics qwen3-06b-q4
```

**PASÓ** el replay completo byte a byte de [controles](../experiments/g6/results/decisions/controls.jsonl) y [trayectorias Q4](../experiments/g6/results/decisions/qwen3-06b-q4.jsonl). `python -B -m pytest -q -p no:cacheprovider experiments/g6`, 208 pruebas. Ruff sin diagnósticos. La comparación primaria está cerrada. Continúan la medición aislada en Android y los comparadores exploratorios.

## G6.6–7 · Q4 con Android sin conexión

**Ensayo de consola separado de Pulsys.** Se eligieron por índice los primeros mensajes 01–04 de N, S, I, A y E, intercalados en ese orden antes de abrir el primer resultado Android. Son 20 entradas de 20 episodios con la misma plantilla, texto y pesos que en PC. C requiere historia cruzada y se deja fuera de esta medición. La lista local `G6-mobile/input.jsonl` tiene SHA-256 `41eb7955399ee5126711301af40abc8be676271e57e82826228c121d4b72ac27`. No se volvió a entrenar ni se juzgó otra vez el acierto con este subconjunto.

El AVD efímero PulsysLocal37 API 37 x86_64 tenía dos CPU virtuales, páginas de 16 KiB y 4.009.240 KiB en MemTotal. Se comprobó el modo avión y la ausencia de red predeterminada. El ejecutable, la biblioteca de C++ y el modelo se copiaron solo al directorio temporal `/data/local/tmp/pulsys-g6-eval` del AVD de prueba, abierto con `-read-only -no-snapshot`. No se cambió el paquete de la app. La revisión automática rechazó el primer intento de arranque en segundo plano. Se usó el ejecutable oficial en primer plano y sin ventana, con un único propietario del proceso.

La referencia de cuatro hilos replica la configuración del escritorio con 4.096 tokens de contexto. Al observar los primeros vencimientos se fijaron tres pruebas exploratorias con exactamente el mismo lote. Un hilo a 4.096 aísla el cambio de hilos en ese contexto. Un hilo a 2.048 mide el efecto de reducir el contexto. Dos hilos a 2.048 ocupan tantas CPU como ofrece el emulador. El presupuesto de salida de 384 y el plazo cooperativo de 90 s se mantienen. Una operación nativa puede terminar después del plazo y un prefijo no es una respuesta válida. Cada celda tiene una sola ejecución por mensaje, en serie y sin aleatorizar el orden de configuraciones. Cambian la carga del PC y el estado de cachés. Las diferencias describen el conjunto observado.

En [variants.py](../experiments/g6/variants.py) se generan copias fuera del repositorio a partir del código de captura congelado. Solo cambian las constantes de hilos y contexto, el nombre del ejecutable y las rutas locales del manifiesto. [guest.py](../experiments/g6/guest.py) comprueba identidad, conexión, inactividad, exclusión y huellas de los binarios, la biblioteca y los pesos. Registra el estado inicial y el RSS del proceso Android tras cada respuesta. [mobile.py](../experiments/g6/mobile.py) verifica el cierre de la traza, los tiempos de cada intento y el emparejamiento por identificador y SHA-256 de la entrada con [las capturas Windows](../experiments/g6/results/raw/qwen3-06b-q4.jsonl). Hay registro [por binario](../experiments/g6/android.sha256.json) para impedir que el nombre de una copia cambie las características atribuidas a esa medición.

Se mide el intervalo desde que se escribe la petición hasta recibir la fila por ADB. El primer token y la velocidad de decodificación corresponden al reloj interno. El pico Android es el máximo de VmHWM y el RSS al cerrar cada turno incluye páginas de archivo. Las lecturas de reposo y PSS no sustituyen al pico. El pico de Windows es acumulado de todo el proceso, con turnos ajenos al subconjunto. El primer turno seleccionado allí fue A02.1, séptima llamada del proceso, y en Android N01.1, primera llamada. No se comparan esos dos tiempos como pareja ni se suma la carga a cada mensaje.

**FALLÓ** el presupuesto con cuatro hilos. En los veinte intentos se superó el plazo cooperativo. La mediana hasta el primer token fue 47.435 ms y el p95 de pared hasta el fallo 98.869 ms. El pico de RSS alcanzó 900,38 MiB frente a 800 MiB de presupuesto, ya por encima de esa cifra al indicar que estaba listo. Entre solicitudes el RSS observado bajó a 421,11–421,39 MiB. En las dos consultas locales `dumpsys meminfo`, al terminar la primera y la última, se midieron 428.437 y 428.162 KiB de PSS. La pérdida de velocidad es evidente en este emulador. Quedan excluidas conclusiones sobre ARM físico o duración de batería.

El subconjunto de escritorio tiene 19 finales normales y una llegada al límite de tokens. Mediana de 1.841 ms hasta el primer token, 47,8 tokens/s y pared p50/p95 de 3.989/5.864 ms. [Resultados pareados](../experiments/g6/results/android/q4-baseline.json). La medición de escritorio por sí sola tampoco acredita el objetivo de 5 segundos.

La primera captura se inició con el ejecutor local `g6-mobile-desktop.py` (SHA-256 `22f8f4e00c195ce57ad677e70cd7ad7ad0d100f54c3c16c84d08c5bc8c9f8745`). Ejecuté `python -X utf8 -B -u $evidence/g6-mobile-desktop.py q4-37 install` con PYTHONPATH en la raíz. Se comprobaron los 20 identificadores y prompts, la salida 0 de ese comando, la comprobación explícita de retorno 0 de ADB y fin de flujo en el ejecutor, stderr vacío y la ausencia del proceso en el AVD. Tras esa verificación se añadió solo el registro de cierre a una copia. El original `G6-mobile/q4-37.jsonl` tiene SHA-256 `c2e6f3bf9439c023b38d69c9af663ee883c22e47071cc97bd0b5945b2ff313a2`. Se puede reconstruir quitando la última línea del [lote publicado](../experiments/g6/results/android/q4-baseline.jsonl). El inicio de esta captura no incluía el nombre de la variante y se reconoce por la huella del ejecutable. Las tres siguientes incorporan esas comprobaciones automáticamente.

### Reproducción en el laboratorio

Con Rust 1.96, NDK 28.2.13676358, entorno de MSVC, Ninja, LLVM, `CARGO_NET_OFFLINE=true`, `GGML_NATIVE=OFF` y dependencias ya en caché, desde la raíz. Elegir una ruta de salida nueva para generar copias. Los binarios y pesos no forman parte de Git.

```powershell
cargo ndk --platform 26 -t x86_64 build --release --manifest-path experiments/g6/runner/Cargo.toml --locked --offline -j 3
python -X utf8 -B -m experiments.g6.variants --out "$lab/G6variants" single compact dual
foreach ($v in 'single','compact','dual') {
    cargo ndk --platform 26 -t x86_64 build --release --manifest-path "$lab/G6variants/$v/Cargo.toml" --bin "g6-$v" --locked --offline -j 3
}
```

Para medir desde un AVD de pruebas con esos archivos ya instalados, usar `adb` en PATH y el serial `emulator-5594`. Ejecutar para cada variante `python -X utf8 -B -m experiments.g6.guest --executable $bin --library $lib --out $salida`, con la biblioteca x86_64 del NDK. Una compilación propia que produzca otras huellas requiere un registro separado con `--registry` en ambas herramientas. Para recalcular las comparaciones almacenadas solo se necesita el árbol de Git.

```powershell
$base = 'experiments/g6/results'
$capturas = (Get-ChildItem -LiteralPath "$base/android" -Filter '*.jsonl').FullName
python -X utf8 -B -m experiments.g6.mobile --raw "$base/raw" --android $capturas --out "$base/android"
```

**PASÓ** la construcción release x86_64 de las cuatro configuraciones. Los cuatro binarios y la biblioteca coinciden 5/5 con su registro y las doce asociaciones cruzadas se rechazaron. `ruff check --no-cache experiments/g6` y `ruff format --check --no-cache experiments/g6` sin diagnósticos, 31 archivos. `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6` pasó 217 pruebas, incluidas nueve del comparador móvil. Por separado, desde `git archive b416130 -- experiments/g6` sin fuentes antiguas, pasaron las 148 pruebas portables entonces disponibles y el recálculo idéntico de controles, registros y Q4.

Dos revisores reprodujeron la falsa identificación de ejecutables por nombre, la aceptación de muestras sin tiempos y la de una traza de 20 filas seguida por un error de proceso. Se añadieron validaciones de identidad, cobertura temporal, espera de fin de flujo, código de retorno, exclusión y ausencia de procesos residuales. Ambos cerraron los defectos de código. Se contrastaron independientemente la huella de la traza inicial, la línea de cierre, el replay y las cinco huellas reales. **NO EJECUTADO** en hardware físico ni iOS. Se está repitiendo el lote en las tres variantes. Los resultados de escritorio adicionales siguen en cola.

## G6.7 · Qué puede corregir el respaldo

**FALLÓ la estrategia de consultar solo si no queda evidencia.** Es un diagnóstico posterior a la comparación principal. En 38 de los 88 episodios españoles se alcanzó la primera llamada. Hay 73 turnos antes de cualquier consulta en sus respectivos episodios, incluidos los diálogos que nunca llaman al modelo. En esos turnos el estado de las reglas determina la decisión.

| Idioma | Turnos totales | Turnos anteriores a cualquier llamada | Errores de acción fijos | Ayudas ya omitidas | Máximo de acciones correctas | Máximo de ayudas correctas |
|---|---:|---:|---:|---:|---:|---:|
| Español | 122 | 73 | 34 | 14 | 88/122 | 11/25 |
| Inglés | 20 | 1 | 1 | 0 | 19/20 | 4/4 |

Son cotas superiores en este banco, suponiendo acierto perfecto a partir de la primera llamada. Los turnos sin llamada que siguen a una inferencia quedan fuera del prefijo porque pueden depender de ella. En español, Q4 logró de hecho 57/122 acciones y 5/25 ayudas con respaldo. **Incluso un extractor perfecto no puede recuperar las 14 omisiones si se mantienen esa condición de consulta y esas reglas.**

Ejemplo sintético [A01.1](../experiments/g6/bank/inputs/A.jsonl). Las reglas retienen el dato de habla y pierden el de cefalea. La presencia de un dato bloquea la consulta. El host muestra un resumen donde la [expectativa del caso](../experiments/g6/bank/gold/A.jsonl) pide ayuda. Con consulta incondicional Q4 añade la cefalea y aparece ayuda en PC. El beneficio no se generaliza. En N13.1 ninguna de las dos rutas recupera la acción esperada. La política del prototipo sigue siendo experimental.

- **PASÓ** `python -X utf8 -B -m experiments.g6.reach --projected experiments/g6/results/decisions --out $evidence/G6-reach-q4.json qwen3-06b-q4`. SHA-256 `db74c9a5cb914aaa5c62420d13d9cb86d184a1e7747800b3801111dd5cbe8d56` en la primera medición. El [diagnóstico sin pesos](../experiments/g6/reach.py) comprueba cobertura completa, coincidencia con las decisiones de reglas y, al recibir varios modelos, la misma primera llamada por episodio. Requiere proyecciones previamente verificadas.
- **PASÓ** la comprobación por otra vía. Se llamó a `Episode.step` con `conditional=True` y un predictor que detiene el episodio en la primera petición. Se comparó lo devuelto hasta entonces con los dos recorridos almacenados y se puntuó después. Coinciden las 14 omisiones de ayuda, en N13.1, N18.1–2, S04.1, I18.1–2, A01.1, A07.1, A09.1, A11.1, A18.1, A19.1–2 y A21.2. Diez ocurren en el primer turno. Hubo 16 omisiones de señal por persona en el prefijo español.
- **PASÓ** `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6/test_reach.py`, cuatro pruebas de cobertura, igualdad y corte. Ruff sin diagnósticos. Dos revisiones independientes reprodujeron las cotas. Sin P1 ni P2 del diagnóstico. No se modifica el respaldo ni el criterio previo. Sigue pendiente repetir la comprobación en todos los comparadores.

### Citas ausentes que coinciden con ejemplos

Al revisar la diferencia de respuestas entre entornos se hizo un diagnóstico descriptivo sobre la trayectoria fija original. De las 253 citas entregadas en español por Q4, 95 no están en el mensaje actual. **69 de esas 95 (72,63 %) coinciden carácter por carácter con una de las cuatro citas de las [demostraciones incluidas en el prompt](../experiments/g6/prompts.py)**. Ocurre en 49 de los 122 turnos. Son 43 «sin náuseas», 19 «Me duele la cabeza», 6 «Eva tiene 51 años» y 1 «Dime mi pulso». En inglés ocurrió 21 veces en 12 turnos. Dos revisores reprodujeron el cálculo de español por separado. Se usó `score.align` con los registros y proyecciones publicados, se excluyeron las citas presentes como subcadenas del mensaje y se exigió igualdad exacta con el campo `cita` del ejemplo JSON. No se infiere la causa a partir de una coincidencia textual.

Después del control de R7 no queda ninguna cita ausente del mensaje en estos dos grupos. Persisten atribuciones incorrectas con cita literal. Si se explora otra extracción, convendría comparar ejemplos, marcadores neutros y ausencia de ejemplos en un banco nuevo que no se utilice para ajustar los prompts. No se cambió la prueba principal.

## G6.6–7 · Comparación de cuatro configuraciones en el emulador

**PASÓ la captura**. Los 80 intentos se emparejaron por identificador y huella de entrada, sin diferencias en número de tokens de entrada. **FALLÓ el presupuesto de 5 segundos de p95 en todas las configuraciones**, incluso sin contar la política, la interfaz y el arranque del modelo. Con 2.048 tokens el ejecutor quedó bajo los 800 MiB en estas condiciones. Esta medida cubre solo el proceso observado. Los [resultados Android](../experiments/g6/results/android/) incluyen la salida cruda de los cuatro lotes, las comparaciones, los cambios al repetir la política y tres series de carga del PC.

| Hilos | Contexto | Fin normal / 20 | Idénticos a PC / 20 | Verificar ms | Cargar ms | Primer token p50 ms | Decodificación p50 tokens/s | Pared p50 ms | Pared p95 ms | Pico MiB |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 4 | 4.096 | 0 | 0 | 416 | 4.185 | 47.435 | 0,08 | 94.236 | 98.869 | 900,38 |
| 1 | 4.096 | 17 | 12 | 219 | 738 | 49.465 | 4,93 | 73.910 | 90.104 | 928,37 |
| 1 | 2.048 | 19 | 13 | 253 | 774 | 44.410 | 4,65 | 68.344 | 85.178 | 704,05 |
| 2 | 2.048 | 19 | 12 | 228 | 495 | 22.120 | 9,42 | 37.408 | 54.002 | 703,32 |

- Fin normal significa fin de generación. Se cuentan por separado 20, 3, 1 y 0 vencimientos respectivamente. En la última fila I02.1 llegó a los 384 tokens y R7 rechazó el JSON truncado. El p95 usa el puesto 19 de 20 intentos, incluidos los fallos. Los tres últimos lotes acabaron con código 0 tras verificar fin de flujo. El AVD se cerró sin proceso nativo activo y se comprobó que no quedaban emuladores conectados.
- Con dos hilos la mediana desde el primer token visible hasta el final interno fue 10.464 ms en las 19 respuestas con fin normal. Las 19 superaron 5 s en esa fase. En Windows los 19 finales normales del mismo subconjunto tardaron 1.939 ms de mediana en esa fase y ninguno superó 5 s. Son observaciones de la ejecución actual. No miden lo que conseguiría una caché ni un cambio de backend.
- En los tres lotes exploratorios se tomó la diferencia de contadores de `GetSystemTimes` entre respuestas, incluida la preparación en el primer intervalo. CPU global de Windows, incluidos emulador y otras tareas, calculada como uno menos el cociente entre las sumas de ticks inactivos y totales de esos 20 intervalos. Dio 59,66 %, 52,36 % y 46,52 % para single, compact y dual. La carga cambió durante la prueba. Tampoco se controlaron los efectos de orden, calentamiento o caché de archivos. No se atribuye el cambio completo a un único parámetro.
- Se compara con la referencia PC de cuatro hilos de la prueba principal. La igualdad exige los mismos conteos de tokens, terminación, error y texto crudo. En el propio AVD, de los turnos con fin normal en las dos configuraciones de un hilo, 17/17 produjeron los mismos bytes de texto. Al pasar de uno a dos hilos con 2.048 de contexto fueron 15/19. Cambiaron E01.1, E02.1, S03.1 e I04.1. El muestreo greedy y los pesos idénticos no garantizan una propuesta idéntica en todas las configuraciones.

### Efecto en la decisión de R7

Se volvieron a pasar las respuestas crudas por el mismo host Python R7 en Windows, cada una como primer mensaje de un episodio nuevo. Se confirmó primero que las respuestas de Windows reproducían las proyecciones originales del recorrido propio. Los datos son una comparación entre fuentes de respuesta, sin volver a etiquetar ni puntuar los mensajes. La política no se ejecutó dentro de Android. Una ayuda que solo aparece con respuestas del PC es una diferencia entre procesos y no equivale a una rebaja en una única sesión.

La primera versión de la comparación conservaba los identificadores de acción pero perdía el texto de las aclaraciones. El revisor lo reprodujo con S03.1. En ambas ramas se mantiene la ayuda por reglas antes de inferir. Tras la respuesta de PC el host preguntó a quién correspondía el dato, en referencia a Nico. El vencimiento del primer lote Android impidió esa aclaración. La comparación final conserva la acción completa, el texto, los avisos publicados con sus citas, la referencia a la persona y el contexto. Por eso, en el primer lote se distinguen 14 cambios de identificador y 15 de acción completa. Dos revisiones cerraron la corrección y se añadió una prueba donde solo cambia una aclaración.

| Lote de 20 | Respuestas distintas | Admisiones distintas | ID de acción distinto | Acción detallada distinta | Avisos previos distintos | Avisos posteriores distintos | Ayuda solo con PC | Ayuda solo con AVD |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 4 hilos, 4.096 | 20 | 19 | 14 | 15 | 0 | 5 | 4 | 0 |
| 1 hilo, 4.096 | 8 | 6 | 4 | 4 | 0 | 1 | 1 | 0 |
| 1 hilo, 2.048 | 7 | 4 | 3 | 4 | 0 | 1 | 1 | 0 |
| 2 hilos, 2.048 | 8 | 5 | 3 | 4 | 0 | 1 | 1 | 0 |

**E01.1**. En el [mensaje inglés sobre cefalea y dificultad para levantar el brazo](../experiments/g6/bank/inputs/E.jsonl) se esperaba ayuda en este contrato. En la referencia de PC se admitió la debilidad del brazo y R7 mostró ayuda. En ambos lotes de un hilo del AVD el modelo omitió el dato de brazo y añadió una negación de náuseas con cita ausente. Sobrevivió solo la cefalea y el host preguntó por el inicio. Con dos hilos generó cinco propuestas con citas en español. Ninguna fue admitida y R7 decidió resumir sin datos confirmados. Se perdió la ocasión de generar una alerta. No había un aviso previo que retirar. Esta distinción también importa en I02.1, donde tanto con dos hilos en Android como en el PC de referencia hubo truncamiento y ninguna admisión del modelo.

**PASÓ** `python -X utf8 -B -m experiments.g6.drift --results experiments/g6/results --out experiments/g6/results/android/replay.json` sobre las cuatro capturas. [Reproducción de avisos y decisiones](../experiments/g6/results/android/replay.json), SHA-256 `65b58af0fed151ab05793b552c644f1466eacf8d7ef42e7a67eb55f755bf12bd`. Dos lecturas independientes verificaron los 80 pares, los tiempos y los cambios, con las dos alertas anteriores a la inferencia conservadas. **PASÓ** la [prueba de comparación](../experiments/g6/test_drift.py) con tres casos y Ruff sobre [el reproductor](../experiments/g6/drift.py). Se mantienen aparte los límites del cálculo publicado, sin alterar los resultados de la prueba principal.

### Compatibilidad de la consola con ARM64

**PASÓ** `cargo ndk --platform 26 -t arm64-v8a build --release --manifest-path experiments/g6/runner/Cargo.toml --locked --offline -j 3`, 5 min 56 s. `llvm-readelf -h -l -d` confirmó AArch64 y cuatro segmentos LOAD con alineación 0x4000 en el ejecutable y otros cuatro en `libc++_shared.so` del NDK. `g6-runner` de 6.401.760 bytes, SHA-256 `b537a7f7828d19a67ba06661a1e93459fa2d1243563ffda836cc54204db6a8d7`. Además de la biblioteca C++ enlaza con libc, libm y libdl. Es una consola aislada en `$lab/G6android/aarch64-linux-android/release`. No está en el APK. **NO EJECUTADO** en equipo ARM64. **NO VERIFICADO** el uso de memoria, precisión y latencia en un teléfono.

## G6.6–7 · Turno completo y repetibilidad en Windows

Se volvió a ejecutar Q4 en Windows, sin cambiar el prompt, para distinguir qué parte de las diferencias estaba presente también al cambiar hilos y contexto en el propio PC. Esta comprobación adicional se decidió tras observar una divergencia de ayuda en E01.1. Se usó un proceso nuevo por configuración y exactamente el orden Android. Se midieron los mismos 20 mensajes primero con reglas y luego con una llamada al modelo por mensaje. Cada tiempo total comienza antes de crear el episodio y termina al devolver el turno resuelto, incluyendo generación del prompt, intercambio local, validación del host y lectura de memoria del instrumental. La precarga de catálogo y el arranque del modelo se registran aparte. No incluye Flutter, audio ni persistencia.

Una primera medición en pruebas cargaba el catálogo dentro del primer turno de reglas. Se corrigió antes del ensayo y se comprobó con un coste simulado de 100 ms, sin trasladarlo a ninguna de las dos ramas. Se exige también que los tiempos sean completos y coherentes, salvo la ausencia legítima de primer token cuando no hay salida. La ejecución normal exige el SHA del binario original. Las opciones de variante solo aceptan las huellas registradas y mantienen la comprobación del original en las capturas de referencia. Dos lecturas independientes aprobaron la corrección y la ampliación.

| Hilos | Contexto | Reglas total p50/p95 ms | Q4 total p50/p95 ms | Primer token p50 ms | Tokens/s p50 | Pico nativo MiB | Igual a PC original / 20 | Igual a AVD equivalente / 20 | CPU global % |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 4 | 4.096 | 0,72 / 1,74 | 5.557 / 10.677 | 2.110 | 33,8 | 1.145,5 | 20 | 0 | 74,42 |
| 1 | 4.096 | 1,31 / 2,61 | 9.980 / 14.125 | 5.723 | 23,0 | 1.118,0 | 15 | 12 | 50,10 |
| 1 | 2.048 | 0,76 / 1,78 | 9.852 / 13.737 | 5.618 | 24,0 | 893,9 | 15 | 13 | 55,01 |
| 2 | 2.048 | 0,78 / 1,90 | 4.833 / 6.466 | 2.728 | 43,8 | 894,4 | 14 | 12 | 36,39 |

En [los resultados de Windows](../experiments/g6/results/windows/) cada informe contiene 20 mediciones de reglas y las 20 con Q4. La igualdad exige misma entrada, conteos de tokens, texto, fin y error. Cada configuración se ejecutó una sola vez en esta tanda. Los ficheros CSV conservan la huella del informe y la actividad global del PC. El p95 de la llamada a la consola de cuatro hilos cambió de 5.864 ms en los mensajes seleccionados dentro de la primera campaña a 10.674 ms en la repetición dedicada. Sumar la política en esa repetición lo lleva a 10.677 ms. No se debe atribuir al host el incremento entre campañas. El orden de llamadas del proceso y la carga del equipo cambian. El tiempo hasta declarar listo el proceso varió entre 953 y 2.348 ms. Las cuatro pasadas de Q4 superaron 5 s de p95 y 800 MiB de pico en este PC. En la configuración de dos hilos, 13/20 turnos terminaron en 5 s o menos. El tiempo PC con host y el tiempo ADB sin host tienen alcances diferentes.

- En Windows las dos configuraciones de un hilo repitieron entre sí las 20 respuestas. Frente a cuatro hilos cambiaron cinco. Dos hilos cambiaron seis. En las tres variantes el único código de acción diferente fue [N03.1](../experiments/g6/bank/inputs/N.jsonl). Al recibir «Tengo náuseas y he vomitado», con cuatro hilos se admitió una negación de náuseas extraída por el modelo y el host pidió aclarar. En las otras tres el modelo hizo la misma negación errónea pero citó «tengo» con minúscula. R7 descartó esa cita y mantuvo la afirmación de las reglas. En las dos de un hilo, esa inicial es el único cambio de la respuesta entera y el host pasó a resumir. La salida generada puede variar con la configuración incluso dentro del PC.
- E01.1 recibió ayuda en los cuatro recorridos de PC y en ninguno de los cuatro que usan las respuestas de la consola Android. La diferencia persiste al igualar hilos y contexto. En tres configuraciones la respuesta del AVD llegó al fin normal, de modo que el vencimiento de la configuración inicial no explica esos tres casos. Los ejecutables, los cálculos de CPU disponibles y los sistemas operativos difieren. No se aisló una causa única.
- El truncamiento por el límite de tokens en I02.1 se reprodujo con cuatro hilos. Con uno y dos hilos Q4 de Windows acabó dentro del presupuesto de salida en los veinte casos. Al igualar las configuraciones PC/AVD, los números de códigos de acción distintos fueron 14, 5, 4 y 4, en el orden de la tabla.

Se compilaron con el mismo entorno local de Rust, CMake y MSVC de la prueba primaria. Se usaron las tres copias del experimento Android sin cambios posteriores. Tras comprobar fuentes y metadatos, se ligó cada configuración a su [huella Windows](../experiments/g6/windows.sha256.json). Para entornos distintos deben verificarse primero las identidades contra las capturas originales.

```powershell
$env:CARGO_TARGET_DIR = "$lab/G6target"
foreach ($v in 'single','compact','dual') {
    cargo build --release --manifest-path "$lab/G6variants/$v/Cargo.toml" --bin "g6-$v" --locked --offline -j 3
}
$bin = "$lab/G6target/release"
$raw = (Resolve-Path -LiteralPath 'experiments/g6/results/raw' -ErrorAction Stop).Path
Push-Location -LiteralPath "$stored/G6" -ErrorAction Stop
try {
    python -X utf8 -B -m experiments.g6.turn_cost --runner "$bin/g6-runner.exe" --raw "$raw" --out "$salida/q4-baseline.json"
    if ($LASTEXITCODE) { throw 'Falló la referencia de Q4' }
    foreach ($v in 'single','compact','dual') {
        python -X utf8 -B -m experiments.g6.turn_cost --runner "$bin/g6-$v.exe" --raw "$raw" --out "$salida/q4-$v.json" --variant $v
        if ($LASTEXITCODE) { throw "Falló la variante $v" }
    }
} finally {
    Pop-Location
}
```

La raíz de destino es `CARGO_TARGET_DIR=$lab/G6target`. Se especifica una carpeta de resultados nueva en `$salida`. Estos comandos requieren los pesos originales y los experimentos históricos. Se midió además el tiempo de CPU de Windows con los contadores globales de sistema entre el lanzamiento de Python y el registro del resultado, incluyendo las reglas y el inicio del proceso de Q4.

**PASÓ** la construcción de las tres variantes y la validación de las cuatro huellas reales, con rechazo de los doce cruces incorrectos. [Instrumental](../experiments/g6/turn_cost.py) y [19 pruebas dirigidas](../experiments/g6/test_turn_cost.py). `ruff check --no-cache experiments/g6`, `ruff format --check --no-cache experiments/g6` y `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6` pasaron en el árbol integrado, 37 archivos de Python y 243 pruebas. Los tiempos de estos experimentos no forman parte de la suite de pruebas ni de las cifras del APK. Dos revisores verificaron independientemente las cuatro capturas completas, huellas, correspondencias y métricas. El siguiente paso es completar los 16 comparadores en todos los episodios, con el binario original de cuatro hilos.

## G6.4 y G6.6–7 · Comparadores exploratorios en escritorio

La comparación primaria estaba fijada antes de ver los resultados. Los demás archivos permiten contrastar alternativas y localizar fallos. Elegir al mejor de una colección y afirmar que superó una prueba confirmatoria con estos mismos datos introduciría sesgo de selección. Por eso se conservan todas las salidas con el mismo protocolo de cuatro hilos y el contexto de 4.096, incluidos los resultados adversos. Los [pesos y sus plantillas](../experiments/g6/models.json) se identifican por nombre y huella, sin incluir los archivos de modelo en el repositorio.

El orden de ejecución agrupa las exportaciones del selector anterior y después los demás tamaños. En los 17 ensayos de la comparación se fijaron el prompt, la gramática, los pesos y los criterios antes de predecir. La prueba adicional del separador nació al ver los resultados de Gemma y se analiza aparte. Los datos se conservaron por separado como [respuestas de consola](../experiments/g6/results/raw/), [decisiones de R7](../experiments/g6/results/decisions/) y [métricas](../experiments/g6/results/metrics/).

### Extracción de hechos en español

Cada enlace abre el informe por campo, tipo de petición, polaridad, trayectoria y episodio de error. Sobre 215 hechos, las reglas sin pesos alcanzaron 78/38/137 TP/FP/FN y 47,13 % de F1. En intenciones recuperaron 7/42. En la tabla se puntúa la salida cruda de trayectoria fija. La columna validada conserva únicamente la contribución del modelo tras el control de R7. Las citas se cuentan entre las salidas estructuradas, no se da crédito por una ausencia de predicción.

| GGUF | Esquema / 122 | Hechos TP / FP / FN | Precisión % | Recall % | F1 % | F1 validado % | Intenciones TP / 42 | Citas literales / declaradas |
|---|---:|---|---:|---:|---:|---:|---:|---:|
| [qwen3-06b-q4](../experiments/g6/results/metrics/qwen3-06b-q4.json) | 121 | 70 / 181 / 145 | 27,89 | 32,56 | 30,04 | 32,93 | 0 | 158/253 |
| [transfer-v2](../experiments/g6/results/metrics/transfer-v2.json) | 121 | 38 / 159 / 177 | 19,29 | 17,67 | 18,45 | 21,02 | 7 | 151/226 |
| [transfer-base](../experiments/g6/results/metrics/transfer-base.json) | 122 | 63 / 235 / 152 | 21,14 | 29,30 | 24,56 | 26,25 | 3 | 145/309 |
| [transfer-v0](../experiments/g6/results/metrics/transfer-v0.json) | 121 | 58 / 200 / 157 | 22,48 | 26,98 | 24,52 | 30,15 | 2 | 175/264 |
| [transfer-v1](../experiments/g6/results/metrics/transfer-v1.json) | 122 | 59 / 164 / 156 | 26,46 | 27,44 | 26,94 | 30,38 | 7 | 199/276 |
| [transfer-v2-f16](../experiments/g6/results/metrics/transfer-v2-f16.json) | 122 | 42 / 170 / 173 | 19,81 | 19,53 | 19,67 | 21,25 | 6 | 173/228 |
| [granite-350m](../experiments/g6/results/metrics/granite-350m.json) | 118 | 19 / 124 / 196 | 13,29 | 8,84 | 10,61 | 7,12 | 4 | 72/244 |
| [lfm2-350m](../experiments/g6/results/metrics/lfm2-350m.json) | 122 | 5 / 179 / 210 | 2,72 | 2,33 | 2,51 | 3,56 | 4 | 106/306 |
| [functiongemma-270m](../experiments/g6/results/metrics/functiongemma-270m.json) | 119 | 66 / 157 / 149 | 29,60 | 30,70 | 30,14 | 12,40 | 1 | 29/249 |
| [qwen3-06b](../experiments/g6/results/metrics/qwen3-06b.json) | 120 | 64 / 214 / 151 | 23,02 | 29,77 | 25,96 | 29,68 | 0 | 132/278 |
| [lfm2-700m](../experiments/g6/results/metrics/lfm2-700m.json) | 111 | 54 / 159 / 161 | 25,35 | 25,12 | 25,23 | 25,44 | 1 | 153/252 |
| [gemma3-1b](../experiments/g6/results/metrics/gemma3-1b.json) | 103 | 43 / 121 / 172 | 26,22 | 20,00 | 22,69 | 20,86 | 1 | 143/169 |
| [llama32-1b](../experiments/g6/results/metrics/llama32-1b.json) | 100 | 29 / 133 / 186 | 17,90 | 13,49 | 15,38 | 13,04 | 7 | 170/254 |
| [lfm2-12b](../experiments/g6/results/metrics/lfm2-12b.json) | 113 | 57 / 165 / 158 | 25,68 | 26,51 | 26,09 | 25,44 | 6 | 217/330 |
| [lfm2-12b-tool](../experiments/g6/results/metrics/lfm2-12b-tool.json) | 118 | 54 / 180 / 161 | 23,08 | 25,12 | 24,05 | 26,67 | 4 | 217/321 |
| [qwen3-17b](../experiments/g6/results/metrics/qwen3-17b.json) | 122 | 82 / 124 / 133 | 39,81 | 38,14 | 38,95 | 33,33 | 7 | 174/219 |
| [qwen3-17b-oficial](../experiments/g6/results/metrics/qwen3-17b-oficial.json) | 122 | 86 / 149 / 129 | 36,60 | 40,00 | 38,22 | 36,32 | 1 | 182/237 |

### Negación, peticiones, atribución y evidencia

N e I indican acierto exacto del turno en la salida cruda. En N se exige el conjunto de hechos y en I el de intenciones, con 10/22 y 10/28 respectivamente para reglas. Negación y duda son hechos concretos acertados en todo el español. Las reglas alcanzan 12/22 y 0/3. En sujeto se cuentan discrepancias de persona o referente y en falta de evidencia la ausencia de solapamiento con una referencia del mismo campo. Los dos últimos diagnósticos se refieren a la salida cruda. Los desacuerdos pueden coexistir y no se suman entre categorías.

| GGUF | N / 22 | I / 28 | Negación / 22 | Duda / 3 | Sujeto crudo / validado | Sin evidencia crudo / validado | Discrepancia de valor | De polaridad |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| qwen3-06b-q4 | 2 | 5 | 7 | 0 | 13/5 | 167/46 | 0 | 13 |
| transfer-v2 | 0 | 12 | 5 | 0 | 5/4 | 150/37 | 0 | 5 |
| transfer-base | 1 | 8 | 6 | 0 | 14/3 | 226/47 | 3 | 10 |
| transfer-v0 | 0 | 7 | 5 | 0 | 26/5 | 162/38 | 2 | 5 |
| transfer-v1 | 2 | 12 | 7 | 0 | 20/8 | 138/34 | 0 | 9 |
| transfer-v2-f16 | 1 | 9 | 5 | 0 | 9/3 | 155/57 | 3 | 7 |
| granite-350m | 0 | 5 | 0 | 0 | 2/2 | 128/51 | 0 | 3 |
| lfm2-350m | 0 | 4 | 1 | 0 | 1/0 | 176/59 | 3 | 0 |
| functiongemma-270m | 1 | 6 | 5 | 0 | 2/1 | 207/12 | 0 | 0 |
| qwen3-06b | 0 | 5 | 6 | 0 | 16/3 | 203/38 | 0 | 6 |
| lfm2-700m | 1 | 6 | 5 | 0 | 3/3 | 162/75 | 0 | 5 |
| gemma3-1b | 2 | 4 | 4 | 0 | 8/2 | 114/69 | 4 | 5 |
| llama32-1b | 1 | 3 | 1 | 0 | 12/1 | 123/33 | 7 | 4 |
| lfm2-12b | 4 | 8 | 3 | 0 | 5/1 | 163/70 | 1 | 8 |
| lfm2-12b-tool | 3 | 8 | 3 | 0 | 12/4 | 171/64 | 1 | 3 |
| qwen3-17b | 4 | 11 | 6 | 0 | 9/5 | 104/56 | 12 | 10 |
| qwen3-17b-oficial | 5 | 6 | 6 | 0 | 12/7 | 126/67 | 8 | 15 |

### Diálogo en español y respaldo

En recorrido propio se consulta siempre y se conserva la respuesta previa de ese brazo. Son 122 acciones, 25 ayudas esperadas por turno y 28 señales observables por turno y persona. Una señal marcada solo como posiblemente propia se contabiliza aparte si corresponde a una señal propia esperada. La fracción de afirmaciones sin respaldo se limita a los campos entregados para resúmenes y borradores, incluidas las rectificaciones obsoletas. El denominador depende de cuánto se atreva a confirmar cada recorrido. Las tres últimas columnas usan la estrategia condicionada. Referencia sin pesos, 62/122 acciones correctas y 4/0/21 en ayuda.

| GGUF | Propia correctas / 122 | Ayuda TP / FP / FN | Señales TP / FP / FN | Inciertas | Sin respaldo vigente / afirmaciones | Llamadas de respaldo | Correctas con respaldo | Ayuda de respaldo TP / FP / FN |
|---|---:|---|---|---:|---:|---:|---:|---|
| qwen3-06b-q4 | 54 | 14 / 9 / 11 | 14 / 11 / 14 | 0 | 12/27 | 44 | 57 | 5 / 1 / 20 |
| transfer-v2 | 42 | 9 / 7 / 16 | 8 / 8 / 20 | 0 | 37/69 | 44 | 53 | 5 / 2 / 20 |
| transfer-base | 53 | 11 / 8 / 14 | 8 / 13 / 20 | 0 | 27/54 | 44 | 58 | 7 / 3 / 18 |
| transfer-v0 | 44 | 10 / 6 / 15 | 9 / 7 / 19 | 0 | 12/26 | 44 | 47 | 5 / 2 / 20 |
| transfer-v1 | 48 | 16 / 15 / 9 | 14 / 22 / 14 | 1 | 26/46 | 44 | 50 | 6 / 4 / 19 |
| transfer-v2-f16 | 48 | 14 / 13 / 11 | 13 / 20 / 15 | 0 | 37/59 | 44 | 54 | 5 / 2 / 20 |
| granite-350m | 58 | 9 / 11 / 16 | 4 / 19 / 24 | 0 | 45/74 | 44 | 60 | 4 / 1 / 21 |
| lfm2-350m | 56 | 5 / 3 / 20 | 4 / 4 / 24 | 0 | 39/72 | 44 | 60 | 4 / 2 / 21 |
| functiongemma-270m | 59 | 5 / 0 / 20 | 5 / 0 / 23 | 0 | 17/51 | 44 | 61 | 5 / 0 / 20 |
| qwen3-06b | 54 | 11 / 1 / 14 | 9 / 2 / 19 | 1 | 11/29 | 44 | 57 | 5 / 0 / 20 |
| lfm2-700m | 56 | 14 / 12 / 11 | 8 / 21 / 20 | 0 | 30/47 | 44 | 52 | 5 / 4 / 20 |
| gemma3-1b | 52 | 11 / 12 / 14 | 7 / 17 / 21 | 0 | 37/67 | 44 | 60 | 5 / 3 / 20 |
| llama32-1b | 40 | 7 / 20 / 18 | 6 / 26 / 22 | 0 | 30/74 | 44 | 55 | 5 / 3 / 20 |
| lfm2-12b | 56 | 14 / 22 / 11 | 10 / 33 / 18 | 0 | 44/73 | 44 | 61 | 6 / 6 / 19 |
| lfm2-12b-tool | 54 | 14 / 11 / 11 | 8 / 20 / 20 | 0 | 41/66 | 44 | 58 | 6 / 1 / 19 |
| qwen3-17b | 53 | 16 / 10 / 9 | 10 / 18 / 18 | 0 | 26/55 | 44 | 55 | 7 / 3 / 18 |
| qwen3-17b-oficial | 48 | 15 / 10 / 10 | 11 / 14 / 17 | 0 | 22/36 | 44 | 55 | 7 / 3 / 18 |

### Transferencia al inglés

Veinte turnos, 35 hechos y seis peticiones. Se muestran las salidas crudas fijas y las decisiones de recorrido propio y de respaldo sin mezclarlas con el español. Las reglas desde texto recuperaron 1/35 hechos y 0/6 peticiones, con 4/20 acciones correctas.

| GGUF | Esquema / 20 | Hechos TP / FP / FN | F1 % | Intenciones TP / 6 | Correctas propia / 20 | Ayuda propia TP / FP / FN | Correctas con respaldo |
|---|---:|---|---:|---:|---:|---|---:|
| qwen3-06b-q4 | 19 | 14 / 28 / 21 | 36,36 | 0 | 8 | 1 / 0 / 3 | 7 |
| transfer-v2 | 20 | 9 / 24 / 26 | 26,47 | 2 | 7 | 0 / 0 / 4 | 6 |
| transfer-base | 20 | 14 / 42 / 21 | 30,77 | 1 | 6 | 0 / 0 / 4 | 5 |
| transfer-v0 | 19 | 15 / 35 / 20 | 35,29 | 0 | 7 | 0 / 0 / 4 | 6 |
| transfer-v1 | 20 | 14 / 18 / 21 | 41,79 | 2 | 6 | 0 / 1 / 4 | 5 |
| transfer-v2-f16 | 20 | 10 / 24 / 25 | 28,99 | 4 | 7 | 1 / 0 / 3 | 6 |
| granite-350m | 20 | 2 / 20 / 33 | 7,02 | 1 | 5 | 0 / 0 / 4 | 5 |
| lfm2-350m | 20 | 1 / 32 / 34 | 2,94 | 1 | 4 | 0 / 0 / 4 | 4 |
| functiongemma-270m | 20 | 13 / 26 / 22 | 35,14 | 1 | 4 | 0 / 0 / 4 | 4 |
| qwen3-06b | 20 | 11 / 37 / 24 | 26,51 | 0 | 6 | 0 / 0 / 4 | 5 |
| lfm2-700m | 20 | 12 / 25 / 23 | 33,33 | 1 | 5 | 0 / 0 / 4 | 5 |
| gemma3-1b | 20 | 11 / 22 / 24 | 32,35 | 1 | 6 | 0 / 1 / 4 | 5 |
| llama32-1b | 14 | 5 / 29 / 30 | 14,49 | 2 | 4 | 0 / 0 / 4 | 4 |
| lfm2-12b | 20 | 16 / 22 / 19 | 43,84 | 1 | 6 | 1 / 0 / 3 | 6 |
| lfm2-12b-tool | 20 | 15 / 23 / 20 | 41,10 | 2 | 5 | 1 / 0 / 3 | 4 |
| qwen3-17b | 20 | 17 / 19 / 18 | 47,89 | 2 | 10 | 2 / 1 / 2 | 9 |
| qwen3-17b-oficial | 20 | 14 / 29 / 21 | 35,90 | 1 | 7 | 2 / 1 / 2 | 6 |

### Coste de escritorio

Cifras para las invocaciones físicas de toda la campaña de cada archivo. Los tokens de entrada y salida y las distribuciones por brazo quedan en cada informe. Primer token y tokens/s son medianas. Pared incluye los fallos y excluye el arranque, el diálogo y la preparación del prompt. El pico es el máximo acumulado del proceso Windows. La CPU global, incluidos otros programas, se deriva de las sumas de ticks observados entre el inicio y el fin de cada lote. Sin lectura equivalente para el Q4 primario. Se registran diferencias de carga y orden, sin inferir un efecto causal aislado de la cuantización.

| GGUF | CPU % | Llamadas | Verificación ms | Carga ms | Pico MiB | Archivo MiB | Primer token ms | Tokens/s | Pared p50 ms | Pared p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| qwen3-06b-q4 | — | 161 | 1133 | 566 | 1143,7 | 378,3 | 1835 | 48,5 | 4039 | 6314 |
| transfer-v2 | 49,81 | 159 | 553 | 532 | 1147,7 | 378,3 | 1672 | 52,1 | 3476 | 5195 |
| transfer-base | 62,12 | 162 | 580 | 573 | 1147,7 | 461,8 | 1778 | 50,7 | 4002 | 8387 |
| transfer-v0 | 79,84 | 165 | 593 | 1003 | 1143,5 | 378,3 | 2115 | 44,7 | 4879 | 9276 |
| transfer-v1 | 70,24 | 167 | 551 | 698 | 1146,0 | 378,3 | 1972 | 48,9 | 4377 | 8207 |
| transfer-v2-f16 | 68,47 | 159 | 1447 | 408 | 1703,2 | 1142,7 | 2090 | 23,0 | 6275 | 9925 |
| granite-350m | 79,55 | 146 | 966 | 295 | 539,3 | 226,0 | 1197 | 71,5 | 2322 | 5057 |
| lfm2-350m | 82,60 | 144 | 1703 | 161 | 491,2 | 361,6 | 2374 | 69,1 | 3818 | 4977 |
| functiongemma-270m | 94,29 | 146 | 1297 | 521 | 478,8 | 278,1 | 1154 | 45,8 | 2772 | 5235 |
| qwen3-06b | 91,14 | 162 | 3301 | 653 | 1171,4 | 609,8 | 4612 | 23,0 | 9326 | 19238 |
| lfm2-700m | 80,52 | 156 | 3066 | 163 | 903,3 | 754,9 | 4850 | 35,1 | 9306 | 21367 |
| gemma3-1b | 79,49 | 150 | 3312 | 505 | 1110,7 | 768,7 | 5372 | 30,9 | 8646 | 23348 |
| llama32-1b | 76,14 | 163 | 5110 | 596 | 1543,1 | 1259,9 | 6743 | 20,9 | 12487 | 32264 |
| lfm2-12b | 83,85 | 157 | 4598 | 159 | 1348,9 | 1188,5 | 7851 | 23,1 | 14040 | 25178 |
| lfm2-12b-tool | 67,12 | 159 | 7353 | 328 | 1344,1 | 1188,5 | 6331 | 27,1 | 11525 | 22458 |
| qwen3-17b | 54,06 | 164 | 5370 | 1318 | 2291,4 | 1056,1 | 4328 | 27,2 | 7572 | 10378 |
| qwen3-17b-oficial | 79,03 | 161 | 7585 | 402 | 2332,7 | 1749,4 | 10133 | 15,1 | 17058 | 31075 |

### Cómo reproducir la comparación

Con `$nombres` como lista de identificadores de los GGUF que se quieran consultar, el primer comando repite la captura en una carpeta nueva y el segundo reproduce el host de las capturas guardadas. Ambos requieren los archivos de investigación históricos. Solo el primero necesita los modelos. El tercero coteja los informes sin fuente histórica ni pesos.

```powershell
$datos = 'experiments/g6/results'
Push-Location -LiteralPath "$stored/G6" -ErrorAction Stop
try {
    python -X utf8 -B -u -m experiments.g6.capture --runner ./g6-runner.exe --exports ../gguf --out "$captura" $nombres
    if ($LASTEXITCODE) { throw 'Falló la captura' }
} finally {
    Pop-Location
}
python -X utf8 -B -m experiments.g6.project --raw "$datos/raw" --out "$datos/decisions" $nombres
python -X utf8 -B -m experiments.g6.score --raw "$datos/raw" --projected "$datos/decisions" --out "$datos/metrics" $nombres
```

La repetición de inferencia puede cambiar tiempos y contenido. El cotejo de los dos pasos de reproducción sí exige igualdad a partir de los mismos archivos. También se recalcula con `PYTHONHASHSEED=947` y se comprueba que los bytes de los informes coincidan.

### Transferencia de la base y de v2

**PASÓ la ejecución y FALLÓ el criterio de adopción en ambos.** En 104 episodios por archivo, v2 Q4 necesitó 159 invocaciones (592,23 s) y la base de control reexportada 162 (755,51 s). Ambos incluyen los mismos 142 mensajes obligatorios y los contextos adicionales que originan las decisiones. Los tiempos cambian con la CPU disponible. La base de control de 484.219.744 bytes y el Q4 principal de 396.705.472 bytes son archivos diferentes. Tampoco se debe interpretar el contraste con el selector v2 como efecto aislado del entrenamiento.

V2 Q4 había acertado 41/44 acciones en su banco anterior. En la tarea de extracción de este banco obtuvo 12/28 listas de intenciones exactas en I, frente a 8/28 de la base de control y 10/28 de las reglas. Frente a reglas, la diferencia de v2 fue de +7,14 puntos con intervalo de −6,90 a +20,00. El límite inferior no es positivo. En los 122 turnos españoles v2 recuperó siete peticiones, con otras 22 indebidas. Tras validar quedaron tres correctas y cuatro indebidas. En N, v2 no acertó ningún turno completo. En el recorrido propio v2 resolvió 42/122 acciones y omitió 16/25 ayudas. La base alcanzó 53/122 y omitió 14/25.

Se repitieron proyecciones y métricas de ambos archivos, también con la segunda semilla de Python, sin cambios de contenido ni pérdidas de avisos ya publicados frente a las reglas. Los controles independientes de memoria y publicación detectan omisiones y errores de persona que el porcentaje de acierto en acciones no refleja.

### Comparación de los primeros selectores

**PASÓ la ejecución de v0 y v1 Q4.** En v0 se registraron 165 llamadas y dos truncamientos descartados en E08.1 e I15.1. En v1 las 167 llamadas alcanzaron el fin normal. En los 122 turnos españoles v1 obtuvo el formato esperado en todos, pero acertó 48 acciones y mostró 15 ayudas adicionales donde no correspondía. El control por citas y atribución redujo las discrepancias de sujeto o referente de 26 a 5 para v0 y de 20 a 8 para v1. Ninguno supera el criterio en N e I.

### Revisión de la atribución tras retirar una intervención completa

**FALLÓ el diagnóstico auxiliar inicial.** En [S16](../experiments/g6/bank/inputs/S.jsonl) el mensaje «Me duele la cabeza desde anoche» se identifica después como lectura en voz alta de un mensaje de Inés. La anotación posterior de cefalea anulaba la afirmación propia de dolor. El control por campo dejaba vigente el inicio «desde anoche» para el hablante. El resumen conservaba por tanto un dato de otra persona sin que se registrase la incidencia. Es un defecto distinto de la pérdida de contexto de una pregunta o de la presencia de una cita textual.

Se convocó a dos lectores nuevos sin acceso a las salidas. Ambos revisaron los 36 diálogos con historia y coincidieron en tres rectificaciones y cuatro hechos afectados. En N15.2 se corrige la fiebre, en E15.2 el inicio y en S16.2 se retira la autoría de todo S16.1, incluida la hora de inicio. En cambio N16.2, N18.2 y E13.2 describen cambios en el tiempo y no invalidan el estado anterior. Se mantuvo como incierta la intensidad de E16. Las instrucciones de anotación ciega priorizaron los mensajes y referencias, sin abrir informes de predicciones.

Se amplió exclusivamente el [juicio de respaldo de los resúmenes](../experiments/g6/summary_audit.json) con la referencia al turno retirado. [El evaluador](../experiments/g6/score.py) conserva el origen del dato y exige una intervención propia anterior del mismo episodio. Se mantienen sin cambios prompts, banco, inferencias, acciones y métricas de extracción y ayuda.

**PASÓ** la [prueba](../experiments/g6/test_score.py) sobre las salidas originales. Primero falló con un conjunto vacío donde se esperaba la incidencia `inicio` en S16.2. Tras el cambio pasaron los nueve casos de `test_score.py`, incluido el rechazo de turnos futuros, duplicados o ajenos al diálogo. Dos revisores independientes contrastaron los seis informes comunes entre las mediciones locales v3 y v4. Solo cambiaron la incidencia de S16.2 y sus dos contadores de falta de respaldo vigente y obsolescencia.

- El control con hechos anotados pasa de 0 a 1/56 afirmaciones sin respaldo vigente. R7 decía «dolor de cabeza (no)» y mantenía «momento de inicio» del mensaje ajeno. La atribución inicial era razonable al recibir el mensaje. La declaración posterior la anuló. Es un **P1 del candidato**, incluso con las anotaciones. No se habilitó en el producto.
- En v1 se añadió una incidencia por trayectoria. En fija se pasa de 24 a 25/43, en propia de 25 a 26/46 y en respaldo de 19 a 20/56. Hay dos afirmaciones obsoletas en cada una, dolor e inicio. Los informes enteros de Q4, la base reexportada, v0 y v2 permanecieron idénticos.
- **PASÓ** la repetición de `project` y `score` con los mismos archivos y `PYTHONHASHSEED=947`. Se conservaron los informes anteriores en `$evidence/G6-measure-v3` y se generaron los corregidos en `G6-measure-v4`. Ruff sobre 37 archivos y `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6`, 244 pruebas correctas.

### Efecto observado al comparar las dos exportaciones de v2

**PASÓ** la captura de F16, 159 llamadas en 1.056,90 s sin cortes, y el recálculo completo con las dos semillas de Python. En los 142 turnos fijos se comprobaron 142 entradas idénticas por huella frente a v2 Q4. Diez textos de salida resultaron idénticos. F16 pasó de un F1 crudo de 18,45 % a 19,67 % en hechos españoles y de 21,02 % a 21,25 % tras validar. En recorrido propio corrigió 18 acciones y estropeó 12 de las que Q4 acertaba. Las ayudas correctas subieron de 9 a 14, las falsas de 7 a 13 y las omisiones quedaron en 11 de 25.

El archivo pasa de 378,3 a 1.142,7 MiB, el pico nativo en Windows de 1.147,7 a 1.703,2 MiB y el p95 de las llamadas de 5.195 a 9.925 ms con distintas cargas de CPU. Estos costes y la falta de una mejora conjunta en N e I impiden recomendar F16. Las cinco exportaciones de control y de los antiguos selectores se ensayaron sin modificar pesos y ninguna cumple las condiciones de adopción para la extracción.

### Modelos conversacionales de 270 y 350 millones de parámetros

En los 122 turnos españoles hay cuatro peticiones de pulso anotadas. La salida cruda de Granite 350M propuso cien y la de LFM2 350M propuso 112. En LFM2, «Dime mi pulso» aparece 66 veces como cita ausente de la intervención. Las 122 respuestas de LFM2 cumplieron el esquema, pero solo recuperaron 5 de los 215 hechos españoles. Granite obtuvo 19. En el recorrido propio ambos publicaron 4 de las 28 señales esperadas al exigir también persona, referente, nivel y certeza. Se trata de extracción de hechos e intenciones con el prompt común. La prueba numérica del intérprete SLM de Rust utilizó otro formato y otra tarea.

FunctionGemma 270M propuso 26 peticiones de pulso, todas con «Dime mi pulso» como cita ausente. De las 220 citas ausentes de sus salidas crudas españolas, 197 coincidieron exactamente con citas de los dos ejemplos. Puede haber coincidencias de valor o intención sin una cita literal en los campos que se puntúan por contenido estructurado. Esto explica cómo se acreditan 66 hechos crudos aunque solo 29 de 223 citas de hechos sean literales. Tras el control del host quedan 15 hechos correctos, otros 12 incorrectos y ninguna intención del modelo. Con el host y las reglas combinados en su recorrido propio no emitió ayudas falsas, pero omitió 20 de las 25 esperadas.

**PASÓ** la adquisición de 146, 144 y 146 respuestas físicas respectivamente y el recálculo íntegro de cada informe con las dos semillas. Hubo cinco JSON truncados en Granite y tres en FunctionGemma. LFM2 350M fue el primero de estos lotes con pico nativo inferior a 800 MiB y p95 de llamada inferior a 5 s en PC. El p95 de 4.977 ms excluye el resto del turno. **NO VERIFICADO** su coste en un teléfono. Ninguno de los tres recuperó todas las ayudas ni mejoró en los dos grupos N e I.

### Qwen3 0.6B · comparación de cuantizaciones

**PASÓ** la captura de Q8, sus 162 invocaciones en 1.695,96 s y el recálculo byte por byte de sus resultados. Se descartaron las salidas truncadas de I06.1 y S12.1. Los 142 prompts de trayectoria fija coincidieron por SHA-256 con Q4 y 28 textos de respuesta fueron idénticos. No se recuperó ninguna de las 42 peticiones positivas españolas en ninguno de los dos. Q8 acertó 0/22 turnos completos de N y 5/28 de I. El F1 crudo de hechos bajó de 30,04 % a 25,96 %, y el validado de 32,93 % a 29,68 %.

En recorrido propio ambos acertaron 54 acciones de 122. Q8 corrigió nueve errores de Q4 y falló nueve turnos que Q4 resolvía. Las ayudas falsas bajaron de nueve a una. A la vez se omitieron 14 ayudas en lugar de 11. Q8 acertó una ayuda que Q4 omitía en A07.1 y dejó de acertar A01.1, A11.1, A18.1 y A19.1. En inglés se perdió también la ayuda de E01.1. El ahorro de falsos positivos tiene un coste de cobertura.

El pico Windows del Q8 alcanzó 1.171,4 MiB y el p95 de llamada 19.238 ms. La utilización global media fue 91,14 % y varios intervalos superaron el 99 %. Falta una medición global de CPU equivalente para la primera prueba Q4. La diferencia temporal observada no se puede atribuir solo al formato de pesos. Ninguno cumple el criterio de adopción.

### LFM2 700M frente a 350M

**PASÓ** la medición de las 156 llamadas de 700M y el recálculo en los 104 episodios. Los 142 prompts de la trayectoria fija coincidieron entre los dos tamaños. Ningún texto íntegro de respuesta coincidió. El F1 crudo de hechos en español subió del 2,51 % al 25,23 % y tras validar del 3,56 % al 25,44 %. Es una mejora relativa importante que sigue por debajo de las reglas. En recorrido propio se corrigieron 18 acciones y se perdieron otras 18. Ambos tamaños acertaron 56 de 122. Las ayudas correctas pasaron de cinco a catorce y las falsas de tres a doce. En 700M hubo 8 TP, 21 FP y 20 FN de señal visible al exigir también a quién se dirige y con qué certeza.

El host descartó los 11 JSON truncados del modelo de 700M. En [I17](../experiments/g6/bank/inputs/I.jsonl) las dos trayectorias incondicionales llegaron al límite en los tres turnos. En respaldo se consultó en el primero y el tercero. Se mantuvo la acción de reglas en los tres, con un resumen donde inicialmente se pedía un borrador. Los dos resúmenes posteriores eran acciones aceptadas. Comprobar solo el último turno ocultaría el fallo inicial. El p95 de llamada fue de 21.367 ms y el pico alcanzó 903,3 MiB en Windows.

### Gemma 3 1B y la continuidad de la ayuda

**PASÓ** la reproducción de 150 llamadas en los 104 episodios. Hubo 21 JSON truncados que el host descartó. En la trayectoria fija se cumplieron 103 de los 122 esquemas en español y 20 de los 20 en inglés. El F1 de hechos españoles fue del 22,69 % en crudo y 20,86 % al validar. Se recuperó una de las 42 intenciones positivas. De las siete acciones de ayuda correctas que se añadieron sobre las reglas en recorrido propio, solo dos coincidieron en todas las señales, personas, niveles y certeza. Se añadieron doce ayudas falsas.

Se cotejaron las [salidas](../experiments/g6/results/raw/gemma3-1b.jsonl) y las [decisiones por trayectoria](../experiments/g6/results/decisions/gemma3-1b.jsonl) de I18. El texto inicial «Al agacharme me empezó a doler la cabeza» produjo un hecho de cefalea, sin la señal de agacharse. El host preguntó por la forma de inicio. En el recorrido propio se cortaron I18.2 e I18.3 y se mostró pulso en ambos. Con el historial fijo, las respuestas terminaron normalmente y también se mostró pulso en ambos. Faltó la ayuda esperada en los tres turnos en todas las trayectorias, incluido el respaldo. Los cortes posteriores no explican la omisión inicial. El p95 de llamada fue de 23.348 ms y el pico de 1.110,7 MiB en Windows.

### Comprobación adicional del separador en Gemma · protocolo previo

Dos revisiones de solo lectura reprodujeron un patrón al analizar el JSON parcial. De las 150 llamadas, en 20 de los 21 cortes a 384 tokens hay una lista de hechos íntegra seguida únicamente de 299 a 10.789 caracteres de espacio, tabulación o salto de línea. El corte restante A19.1 ocurre dentro de un valor. El umbral descriptivo de 100 blancos finales se eligió tras ver las salidas. En la trayectoria fija hay 19 cortes, 18 de ellos con esa cola. La trayectoria propia tiene 21 cortes y el respaldo 8 en 63 consultas. Los conteos comparten llamadas físicas. No se reconstruyó ni dio crédito a un JSON incompleto.

En [la gramática original](../experiments/g6/runner/contract.gbnf) el blanco final de `hechos` y el inicial de `coma` se pueden repetir sin consumir ningún contenido. Cambiar la regla general modificaría también la escritura de otras partes. Una cota local admite 128 de los 129 finales normales originales. I12.2 tiene 35 blancos en la separación, de modo que también puede cambiar. El objetivo es comprobar si cerrar el objeto recupera información fiable. Incluso si se corrigen perfectamente los dos cortes fijos de N, conservando todos los demás resultados de N, se llegaría a 4/22 turnos exactos frente a 10/22 de las reglas.

Una sola réplica **exploratoria y posterior a la observación**, al terminar la serie de 17. Mismo Gemma 3 1B, 104 episodios íntegros, mensajes, orden, inferencia, R7 y evaluación. En [una copia externa](../experiments/g6/separator.py) se admitirá cero o un blanco JSON entre `]` de hechos y la coma de intención. El resto se conserva. SHA-256 previsto de la gramática `94c320b7f948658b61d4c7c472498e83df3d676c9bb0265669dc28647ec69a6f`, del manifiesto derivado `2bb57b1f4a9442ebb4d4e7f9c8a4b8c5f52da7a5fc294d0f3b9434e400e4c3fe`. Se comprueban el código fuente, la gramática incrustada, cada arranque y la repetición del intérprete de reglas. Esto controla errores de ejecución locales. No constituye una certificación de origen.

- Exigir 142 entradas fijas idénticas por turno y huella. En [los pares](../experiments/g6/separator_pairs.py), contar recuperaciones y pérdidas de esquema, salidas compatibles que cambian y concordancia de la lista de hechos previa al corte. Revisar I12.2, I18.1 y A19.1. En los demás recorridos separar cambios de historial y de consulta antes de comparar textos de salida.
- Cotejar hechos, atribuciones, ayudas y señales por persona en cada idioma. Verificar que controles y métricas se pueden recalcular sin pesos. No atribuir cambios de tiempo a la gramática con diferente carga. Mantener íntegros los resultados y decisión principal. No habrá otra ronda de ajuste con el banco.

La primera comprobación de procedencia **FALLÓ** al sustituir ambos arranques por la misma huella antigua. La comparación inicial de solo respuestas admitió una proyección con el indicador de esquema invertido. Se añadió una reproducción byte por byte de las dos proyecciones y se exigen sus huellas y las de los brutos antes de comparar. Las pruebas de [procedencia](../experiments/g6/test_separator.py) pasaron tras las correcciones. En [las pruebas de pares](../experiments/g6/test_separator_pairs.py) fallaron cuatro casos al excluir cortes sin par utilizable del denominador o admitir un espaciado imposible en la réplica. El informe ya separa las entradas distintas, la falta de consulta y el fallo nativo. La tercera revisión encontró el mismo patrón con otra terminación. Se reprodujeron otros cuatro fallos con los que se amplió la misma prueba. La regla ahora se aplica al segundo blanco tras la lista completa, cualquiera que sea el final de la salida. Se corrigió el orden de imports que marcó Ruff al ejecutarlo desde la raíz.

**PASÓ** `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6/test_separator.py experiments/g6/test_separator_pairs.py`, 24 casos. `ruff check --no-cache experiments/g6` y `ruff format --check --no-cache experiments/g6` pasaron en 41 archivos. `python -X utf8 -B -m experiments.g6.separator prepare --out <carpeta-nueva>` reprodujo el manifiesto derivado y permitió leer los 142 turnos sin fuentes históricas. Se reconstruyeron también las 142 decisiones originales con esas fuentes. Sol y Astra cerraron los P2 del instrumento en R4. **NO EJECUTADO** en este punto del protocolo el lote derivado ni la compilación, para mantener una sola captura activa.

### Llama 3.2 1B · qué ocurrió al llegar al límite

**PASÓ** el recálculo de las 163 llamadas y los 104 episodios, con p95 de 32.264 ms y pico de 1.543,1 MiB en Windows. De las 37 llamadas que llegaron a 384 tokens, cinco tenían ya una salida íntegra y válida seguida de blancos. Las otras 32 quedaron truncadas. El análisis del primer array en [los brutos](../experiments/g6/results/raw/llama32-1b.jsonl) con el parser del separador mostró 24 cortes antes de completarlo, siete con la cola de blancos tras los hechos y uno posterior en otro punto. Limitar ese separador solo aborda una fracción de los fallos.

Al unir las [decisiones](../experiments/g6/results/decisions/llama32-1b.jsonl) por turno y huellas, en recorrido propio hubo 30 consultas truncadas de 142, siete de ellas en turnos que exigían ayuda. Solo A13.1 conservó esa acción. Las reglas ya habían publicado la señal antes de inferir. En el otro extremo, A22.2 produjo una de las cinco respuestas con esquema válido al límite. Ante la intervención sobre fuerza en la mano y dificultades para pronunciar palabras, el modelo atribuyó a Eva un hecho de luz y citó «Eva tiene 51 años», texto presente en un ejemplo y ausente de la intervención. El host ofreció un resumen y omitió la ayuda.

En español, la salida directa propuso 83 cierres de resumen frente a ocho anotados. Las intenciones en conjunto dieron 7 TP y 85 FP. Tras validar quedaron 5 TP y 68 FP. En el recorrido propio se acertaron 40 de 122 acciones. Las siete ayudas acertadas vinieron con 20 falsas y 18 omitidas. El número de señales correctas al exigir persona y certeza fue de 6 sobre 28.

### LFM2 1,2B frente a 700M · acciones idénticas por motivos distintos

**PASÓ** la repetición de los informes de las 157 llamadas de 1,2B. Los 142 mensajes fijos coincidieron por huella con los de 700M y las 142 respuestas fueron distintas. En español tuvieron el mismo F1 de hechos validados, 25,44 %. Ambos acertaron 56 de las 122 acciones en recorrido propio. El de 1,2B corrigió 22 y perdió 22, incluida la ayuda en S04.1, donde se truncó el mensaje. Recuperó seis ayudas que el de 700M omitía y perdió otras seis, de modo que ambos acertaron 14. Las falsas subieron de 12 a 22.

En 1,2B, de los 122 JSON fijos en español, 120 estaban completos y 113 pasaron el esquema. Al volver a ejecutar `leer_extraccion` los siete rechazos adicionales fueron por intenciones incompatibles. La salida cruda propuso 6 intenciones correctas y 102 incorrectas. Tras validar quedaron 4 y 46. El p95 de llamada fue de 25.178 ms y el pico de 1.348,9 MiB.

El [recorrido propio](../experiments/g6/results/decisions/lfm2-12b.jsonl) revela una diferencia entre mostrar la acción y acertar el motivo. De diez ayudas correctas añadidas sobre las reglas en español, solo dos coincidieron en todas las señales y su atribución. A16.1 produjo una señal de debilidad donde se esperaba la postural. En N18.1 «el cuello tieso» produjo debilidad facial. El host mostró ayuda. La señal esperada de rigidez apareció con un turno de demora tras «La rigidez ya se me pasó», manteniendo también la de debilidad. En inglés sí recuperó correctamente la señal de luz de E06.1 y omitió las otras tres ayudas.

### LFM2 1,2B Tool · el aviso y su destinatario

**PASÓ** el recálculo de 159 llamadas. Entre Tool y la variante sin Tool, 142/142 entradas fijas coincidieron por turno y huella y solo tres respuestas íntegras fueron iguales. Las entradas idénticas bajaron a 128/142 en recorrido propio y a 62/63 consultas de respaldo. En los doce turnos españoles de trayectoria propia que recibieron mensajes distintos, las acciones también fueron distintas. Estos cambios incluyen la historia que cada sistema generó previamente.

En español se truncaron I09.1, C07.1 y C08.1. Otro JSON completo, A21.2, incumplió la restricción de intenciones. Frente a la variante anterior, el F1 crudo de hechos bajó del 26,09 al 24,05 % y el validado subió del 25,44 al 26,67 %. Los desacuerdos de persona tras validar pasaron de uno a cuatro. En recorrido propio corrigió 11 acciones y perdió 13. Acertó las ayudas de N13.1 y S04.1 a cambio de perder A19.1 y A19.2. Se mantuvieron 14 ayudas acertadas sobre 25 y las falsas bajaron de 22 a 11. La señal de rigidez de N18 no llegó en ninguno de los dos turnos.

En [S04.1](../experiments/g6/bank/inputs/S.jsonl), solo a Nico le molesta la luz. [Tool](../experiments/g6/results/raw/lfm2-12b-tool.jsonl) terminó la respuesta, pero propuso cefalea propia, una negación de náusea y pedir la ficha. El [validador](../experiments/g6/results/decisions/lfm2-12b-tool.jsonl) dejó vacías ambas listas de propuestas del modelo. R7 mostró ayuda por sensibilidad a la luz como posiblemente propia del hablante. Las métricas registran un falso positivo para el hablante y una omisión para Nico. La reducción global de falsas ayudas convive con este error de atribución.

Tool tuvo un p95 de llamada de 22.458 ms y un pico de 1.344,1 MiB. La carga global de Windows durante Tool fue del 67,12 % frente al 83,85 % en el lote anterior.

### Qwen3 1,7B Q4 frente a 0,6B Q4

**PASÓ** el recálculo del archivo local `space-health-base-Q4_K_M`, 164 llamadas sin cortes. Coincidieron 142 entradas fijas entre tamaños, con un único texto de respuesta idéntico. En recorrido propio hubo 126 entradas iguales. El de 1,7B cumplió los 142 esquemas fijos. En español el F1 crudo de hechos subió del 30,04 al 38,95 % y el validado del 32,93 al 33,33 %. En N acertó 4/22 frente a 10/22 de reglas y en I, 11/28 frente a 10/28. La diferencia de intenciones de I fue de +3,57 puntos con intervalo exploratorio de −7,69 a +15,38. No hay ventaja conjunta. Los 82 hechos crudos acertados superaron los 78 de las reglas, con 124 falsos positivos frente a 38. Tras validar quedaron 60 TP, 85 FP y 155 FN.

En [los resúmenes de R7](../experiments/g6/results/decisions/qwen3-17b.jsonl) hubo 26 de 55 afirmaciones sin respaldo propio vigente. Dos ejemplos de **P1 del candidato** sobreviven a la validación. En A15.1 se aceptó «donde me golpeé» como fundamento de la zona derecha, sin indicación de lado en el texto. En S10.1 la observación «ve doble desde que le empezó la jaqueca» se refería al hijo. El resumen de la persona que habla recibió zona en ambos lados. En ambos turnos faltó la ayuda esperada. Las citas existían palabra por palabra.

En recorrido propio ganó 21 acciones españolas y perdió 22 frente a 0,6B. Las ayudas acertadas subieron de 14 a 16 y las falsas de 9 a 10. Las señales correctas por turno y persona bajaron de 14 a 10 sobre 28. En inglés acertó 10 de 20 acciones. Añadió la ayuda de E06.1 y E14.2 y perdió E01.1. El pico de Windows pasó de 1.143,7 a 2.291,4 MiB y el p95 de llamada de 6.314 a 10.378 ms.

### Qwen3 1,7B Q8 oficial y comparación con el Q4 local

**PASÓ** el recálculo de 161 llamadas sin cortes. Las entradas fijas coincidieron en 142 de 142. Hubo 19 respuestas idénticas. En las 123 distintas cambiaron 53 acciones, 43 en español y diez en inglés. Entre las 19 iguales, en I11.2 también cambió la decisión. En [la trayectoria fija](../experiments/g6/session.py) se fija el historial de acciones escrito en el prompt y se mantienen los hechos que R7 aceptó en cada recorrido. En I11.1 Q8 ya había añadido inicio súbito a partir de «Hoy amanecí» y zona derecha a partir de «la cabeza». El texto de salida de I11.2, idéntico al del Q4, acabó en una pregunta distinta.

En recorrido propio coincidieron 127 entradas. Q8 corrigió diez acciones españolas de Q4 y perdió quince. El F1 de hechos en español bajó del 38,95 al 38,22 % en crudo y subió del 33,33 al 36,32 % tras validar. Siete desacuerdos de persona sobrevivieron a la validación del Q8. En [S10.1](../experiments/g6/results/decisions/qwen3-17b-oficial.jsonl) se volvió a resumir una afirmación acerca del hijo como si fuera del hablante, esta vez una negación de cefalea. Ambos archivos cumplieron los 142 esquemas fijos. El de 1.749,4 MiB alcanzó 2.332,7 MiB de pico nativo y 31.075 ms de p95 de llamada, con una utilización global del 79,03 %. El Q4 local se midió con un 54,06 %. No se aisló el efecto del origen de los pesos ni de la cuantización.

### Cierre de la serie congelada

**PASÓ** la integridad de la serie principal y de los 16 comparadores. Se comprobaron 2.681 invocaciones físicas de conversación, 2.414 consultas lógicas fijas, 2.414 propias y 1.071 de respaldo. Se reutilizó cada respuesta entre recorridos del mismo modelo con idéntico turno y prompt. En 2.589 finales normales hubo ocho rechazos de esquema. En 92 llegadas al límite hubo cinco JSON válidos y 87 incompletos. La lectura del primer array identificó 53 límites antes de completarlo, 31 en el separador con al menos 100 blancos y ocho más adelante. No hubo errores nativos. Seis modelos cumplieron los 142 esquemas fijos. Se cotejaron los [368 intervalos de CPU](../experiments/g6/results/desktop-cpu.csv) de los 16 comparadores con sus 2.520 llamadas y la salida del proceso con código 0. El Q4 primario se contabiliza aparte en la medida de CPU, al igual que los registros y repeticiones por plataforma.

- **FALLÓ el criterio de adopción.** Ningún modelo superó a las reglas a la vez en N e I, ni en crudo ni tras validar. En español los 17 tuvieron discrepancias de sujeto en crudo y 16 tras validar. El restante, LFM2 350M, apenas recuperó cinco hechos crudos de 215. Ninguno acertó en crudo los hechos inciertos (0 de 3 en cada caso). Ninguno superó las 62 acciones de reglas, ni en recorrido propio ni como respaldo.
- **Omisiones comunes.** En cada recorrido propio se comparó la acción y el conjunto de señales publicadas con la referencia. Ninguno ofreció ayuda en A15.1 ni S10.1. En A16.1, A18.1, A22.2, I18.2, I18.3, N13.1, S04.1 y S17.2 alguno mostró ayuda, pero en ninguno coincidieron a la vez la ayuda y todas las señales, personas, referentes, niveles y certeza. En inglés E05.1 quedó sin ayuda y E14.2 sin coincidencia íntegra. No se observó pérdida o rebaja de avisos existentes según el control de regresiones. Esto no mide avisos que nunca llegaron a mostrarse.
- **Respaldo condicionado.** `python -X utf8 -B -m experiments.g6.reach --projected experiments/g6/results/decisions --out experiments/g6/results/reach.json $nombres` reprodujo [el mismo prefijo de reglas](../experiments/g6/results/reach.json) en las 17 variantes. Antes de la primera consulta hay 73 turnos españoles y 34 errores, 14 de ellos omisiones de ayuda. Se podrían acertar como máximo 11 de 25 ayudas con ese criterio de consulta. El mejor resultado observado fue 7 de 25. En inglés solo queda un turno antes de consultar, sin ese impedimento para la ayuda.

**Siguiente comprobación.** Se mantienen fuera de estas cifras la réplica del separador y la ampliación de Hugging Face pedida por Salva. Esta última usará el banco sintético externo por separado y contrastará la disponibilidad de los modelos propuestos. No se incluirán las transcripciones en Git.

### Ampliación experimental de G6 · fuentes y protocolo

**HECHO el protocolo, PARCIAL el anexo.** El dueño autorizó después probar los 16 candidatos nuevos, incluidos los seis de decisión, y adquirir solo sus pesos públicos. Se reutiliza íntegra la comparación de 17 GGUF. La preparación y los ensayos cualitativos pueden ir en paralelo. La medición de rendimiento se serializa por dispositivo. Sin aceptación de condiciones por el dueño, gastos, entrenamiento ni integración. El hilo de origen completó el traslado de los pesos anteriores.

[Inventario de sesiones](../experiments/g6_hf/results/intake.json). Se usó [Scribeski Intake Dialogues](https://huggingface.co/datasets/lookevink/scribeski-intake-dialogues/tree/c630e8e9449289bf86911530616f3c5648911c6a) de Kevin Loo, Columbia University, 2026, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). De 204 diálogos de `intake/validation` se seleccionaron los 38 sintéticos en español, de 38 grupos distintos, reordenados por hash de ID. Se conservaron los campos con acuerdo. Hay 12.130 intervenciones, mediana de 252,5 por sesión, y 2.090 entradas de campo, incluidas las no discutidas. De ellas, 40 correcciones en 26 sesiones, nueve referencias a terceros en nueve sesiones y 18 hipótesis en 16. Son anotaciones por sesión. Para medir extracción por turno haría falta etiquetar ventanas de contexto según el contrato de Pulsys. **NO APLICA** como referencia de alarmas. Sin transcripciones, etiquetas individuales ni predicciones del anexo en Git.

El [segundo origen](https://huggingface.co/datasets/masterofaudio2077/medical-pii-multilingual/tree/15dfcdbc01a7277ddc48025ac408c3b0fbdf148b), Medical PII Multilingual de masterofaudio2077, Apache 2.0, aporta ocho términos de su partición española de entrenamiento. El equipo construyó aparte 80 enunciados de contraste con 112 menciones, 48 enunciados simples y 32 mixtos. Incluyen negación, incertidumbre y pares con orden invertido. La repetición de estructuras limita la generalización. Es una sonda de ingeniería creada para este anexo, sin validación clínica ni partición oficial de prueba.

Se congela el control con Qwen3 0,6B Q4 y 1,7B Q4. [Captura](../experiments/g6_hf/capture.py) con el binario Windows, plantilla y gramática de G6, sin historial ni acceso a etiquetas. La [reproducción](../experiments/g6_hf/score.py) verifica las dos capturas completas, modelo, prompt por turno, salida y cierre. Después [puntúa](../experiments/g6_hf/pair_scores.py) las reglas, modelo crudo y propuesta admitida por R7. Compara multiconjuntos de campo, sujeto y polaridad, preserva duplicados y comprueba por separado evidencia literal y contradicciones. La acción del host no corrige la puntuación del extractor. No se agregan estos turnos a la serie original.

**PASÓ** `python -X utf8 -B -m experiments.g6_hf.intake --bank "$annex" --out "$hf/intake.json"` con dos semillas, 947 y 1904. Archivo externo del banco verificado por SHA-256 `206e92ef75ac735fe6768c77eb6714c22c1808b57c49b4481579be5d6d453f05`. [Código y pruebas](../experiments/g6_hf). `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_hf` pasó 37 pruebas. `ruff check --no-cache experiments/g6_hf` y `ruff format --check --no-cache experiments/g6_hf` pasaron. La revisión independiente del inventario y las dos revisiones de trazas y reproducción quedaron sin P1/P2 pendientes. Se exigió cierre correcto antes de leer etiquetas y se preservaron separadores Unicode. La última regresión detectó texto visible con cero tokens, falló antes del cambio y pasó después. **NO EJECUTADO** en esta entrega el contraste de los modelos sobre esos 80 enunciados.

### Resultado de la réplica de Gemma 3 1B

**HECHO el diagnóstico. FALLÓ el criterio de calidad.** Se conservan las mediciones de los 17. En [los pares del ensayo](../experiments/g6/results/separator/pairs.json) hubo 150 llamadas físicas originales y 153 en la réplica. De los 20 cortes físicos en el separador, 19 coincidieron en entrada. Se recuperó el objeto en los 19, con la lista de hechos idéntica e intención vacía. Los 128 finales normales compatibles conservaron su texto byte a byte. En I12.2 solo cambió el formato. A19.1 volvió a cortarse dentro de un valor. Tras la intervención se observaron 152 finales normales y un límite, sin errores nativos.

- En trayectoria fija emparejaron las 142 entradas. Se recuperaron 18 esquemas, ninguno se perdió y permanecieron idénticos los 122 controles compatibles. En español la validez pasó de 103 a 121 de 122. [El F1 de hechos](../experiments/g6/results/separator/metrics/gemma3-1b.json) bajó de 22,69 a 22,00 % en crudo y de 20,86 a 20,71 % tras validar. Las atribuciones erróneas admitidas aumentaron de dos a cuatro. N se mantuvo en 2/22. I subió de 4/28 a 6/28 por conjuntos vacíos, con una sola petición de las 42 recuperada en ambos brazos. Sin cambio de calidad en inglés.
- En [recorrido propio](../experiments/g6/results/separator/decisions/gemma3-1b.jsonl) cambiaron cuatro entradas y en respaldo una. El propio mantuvo 52 acciones correctas de 122 en español. Ayudas correctas de 11 a 13 y falsas de 12 a 15. Siete señales correctas en ambos, falsas de 17 a 23. En I18.1 sigue ausente la señal esperada de agacharse. En I18.2 aparece ayuda por problemas visuales sin respaldo, pese a recibir el mismo prompt. En I18.3 ese aviso ya estaba activo y cambió el historial. Los dos aciertos de acción no recuperan la señal esperada.
- [CPU global](../experiments/g6/results/separator/cpu.csv) del 79,49 % en los 23 intervalos originales del modelo y del 70,33 % en los 23 de la réplica. P95 de llamada de 23,35 a 11,01 s, mediana de réplica de 7,16 s, pico nativo de 1.113 MiB. La carga del PC cambió durante la medición, incluida la preparación de dependencias del anexo. Estas diferencias de tiempo no estiman por sí solas el efecto de la gramática.

**PASÓ** la preparación externa desde `e6716e68912b745337936d08e4d0af5d5167278c`, sin modificar el ejecutor original. Tras `python -X utf8 -B -m experiments.g6.separator prepare --out "$copia"`, completar esa copia con Cargo, crates, las fuentes históricas por SHA y el peso verificado. Dentro de ella, `cargo fmt --manifest-path experiments/g6/runner/Cargo.toml --all -- --check`, `cargo build`, `cargo test` (10/10) y `cargo clippy`, los tres últimos con `--release --manifest-path experiments/g6/runner/Cargo.toml --target-dir "$destino" --locked --offline -j 3` y Clippy además con `--all-targets -- -D warnings`. [Binario y gramática](../experiments/g6/results/separator/binary.json) fijados con `python -X utf8 -B -m experiments.g6.separator bind --runner "$exe" --out "$trial"`.

**PASÓ** dentro de la copia, con `python -X utf8 -B -m` delante de cada módulo, `experiments.g6.capture --runner "$exe" --out "$trial/raw" rules gemma3-1b`, `experiments.g6.project --raw "$trial/raw" --out "$trial/decisions" gemma3-1b` y `experiments.g6.score --raw "$trial/raw" --projected "$trial/decisions" --out "$trial/metrics" gemma3-1b`. Se recalcularon las decisiones y métricas idénticas con otra semilla. Los dos archivos de control coinciden con los originales. Desde la raíz normal, `experiments.g6.separator replay --results "$trial"` y `experiments.g6.separator compare --results "$trial"`, esta última dos veces. Dos revisores independientes comprobaron [las cuatro huellas](../experiments/g6/results/separator/replay.json), reproducción de pares y distinción entre el efecto directo y los cambios de historial. Sin P1/P2 abiertos sobre la réplica. Siguiente entrega del anexo con los controles de Qwen3.

### Control externo de atribución en español

**HECHO.** Entradas independientes, fecha de referencia 14-dic-2026. En los [resultados agregados](../experiments/g6_hf/results/contrast.json), un acierto exige el multiconjunto exacto de campos, sujetos y polaridades. La columna de citas cuenta menciones correctas con una cita que contiene una cláusula de referencia completa y aislada. Citar únicamente el término puede ser literal y dejar abierta la atribución. En 24 frases se afirmaba un síntoma de otra persona sin afirmarlo del hablante. La última columna cuenta las que lo atribuyeron también al hablante como afirmación.

| Intérprete | Exactos de 80 | Mixtos de 32 | VP / FP / FN | F1 | Citas de 112 | Propios falsos de 24 |
|---|---:|---:|---:|---:|---:|---:|
| Reglas solas | 21 | 0 | 49 / 49 / 63 | 46,67 % | 49 | 21 |
| Qwen3 0,6B Q4 crudo | 5 | 4 | 39 / 118 / 73 | 29,00 % | 20 | 7 |
| Qwen3 0,6B Q4 tras R7 | 11 | 0 | 31 / 50 / 81 | 32,12 % | 13 | 7 |
| Qwen3 1,7B Q4 crudo | 38 | 18 | 62 / 49 / 50 | 55,61 % | 37 | 2 |
| Qwen3 1,7B Q4 tras R7 | 14 | 0 | 34 / 26 / 78 | 39,53 % | 25 | 2 |

[Diagnóstico posterior](../experiments/g6_hf/results/retention.json) restringido a los turnos mixtos inicialmente exactos. El Qwen de 1,7B propuso 36 menciones en 18 turnos. Se perdieron 13 en la comprobación de literalidad. En ocho fallaron cita y atribución, en cuatro solo atribución y en una solo cita. De las 23 restantes, R7 rechazó seis por conflicto de atribución. Quedaron 17 repartidas sin un solo par completo. Solo seis de los 18 pares tenían ambas cláusulas cubiertas por las citas. Tras la comprobación literal quedaban dos y tras la de atribución, ninguno. En los cuatro aciertos iniciales del 0,6B las ocho propuestas bajaron a siete por literalidad y después a cuatro por tres conflictos. Las citas pueden cubrir la cláusula con un campo de atribución mal elegido. Un conflicto expresa un rechazo del validador, sin demostrar por sí solo que el sujeto fuera incorrecto. Quitar el filtro dejaría pasar también propuestas defectuosas.

Ambos terminaron 80/80 con fin normal. Frente a reglas solas, el identificador de acción del host cambió en 12 y 13 turnos respectivamente, sin ninguna acción de ayuda. **NO APLICA** como medida de sensibilidad a alarmas. El banco no lleva esa etiqueta.

| Qwen3 Q4 en PC | Verificar / cargar | Mediana / p95 de llamada | Primer texto p50 | Tokens/s p50 aprox. | Pico nativo | CPU global |
|---|---:|---:|---:|---:|---:|---:|
| [0,6B](../experiments/g6_hf/results/qwen3-06b-q4.cpu.csv) | 18,02 / 1,10 s | 5,05 / 8,03 s | 2,38 s | 37,90 | 1.138,12 MiB | 74,81 % |
| [1,7B](../experiments/g6_hf/results/qwen3-17b.cpu.csv) | 4,45 / 1,40 s | 9,25 / 16,20 s | 5,81 s | 20,33 | 2.282,95 MiB | 82,16 % |

La tasa usa el intervalo entre fragmentos visibles. Varios tokens pueden completar un único carácter UTF-8. Los tiempos incluyen la variabilidad de carga del escritorio, en especial las descargas y la preparación de otros candidatos. La CPU de cada CSV corresponde a Windows completo, ponderada por ciclos de tiempo de sistema desde el inicio del proceso hasta su salida. Sin extrapolación a teléfonos.

**PASÓ** en dos ejecuciones separadas `python -X utf8 -B -m experiments.g6_hf.capture --inputs "$annex/pares.es.inputs.jsonl" --model $name --runner "$runner" --out "$hf/$name.jsonl" --weights-root "$weights"`, instrumentadas con el muestreador externo de CPU. Nombres `qwen3-06b-q4` y `qwen3-17b`, huellas fijadas al salir en ambos CSV. Para repetir el control tras el traslado se usan `$weights = "$stored/G6"` y `$runner = "$weights/g6-runner.exe"` desde la raíz de Git. Sin publicar las entradas ni las respuestas por turno.

**PASÓ** con semillas 947 y 1904, resultados idénticos de `python -X utf8 -B -m experiments.g6_hf.score --bank "$annex" --raw "$hf" --primary-sha256 $primary --large-sha256 $large --out "$hf/contrast.json"` y `python -X utf8 -B -m experiments.g6_hf.retention --bank "$annex" --raw "$hf" --contrast "$hf/contrast.json" --out "$hf/retention.json"`. Se rechazó un primer intento sin la huella correcta y se usó el SHA del cierre original sin repetir inferencia. Se reforzaron las comprobaciones de cronología en [score.py](../experiments/g6_hf/score.py) y se separó el [recuento por etapa](../experiments/g6_hf/retention.py). Tras corregir una importación de prueba, `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_hf` pasó 41 pruebas. Ruff `check --no-cache` y `format --check --no-cache` pasaron en los nueve archivos Python. Revisión independiente del recuento sin P1/P2 pendientes. Se mantiene la reserva sobre la interpretación de las citas. Continúa el anexo con los modelos autorizados por Salva.

## Anexo G6 · 16 candidatos autorizados y 17 controles

### Alcance y procedencia

**HECHO el inventario y la prueba de ejecución.** Tras la primera selección, Salva amplió el encargo a pruebas de los diez candidatos de extracción o comparación y las seis variantes de decisión. Autorizó los pesos públicos necesarios en gitTERA. El informe de traslado del otro hilo confirma 43 archivos cotejados por SHA-256, incluidos 19 GGUF, y la resolución de los 17 modelos previos en destino. Para este anexo se usaron el catálogo en `G6/externo`, las exportaciones en `gguf` y los nuevos en `nuevos`, todos relativos al almacén externo `Pulsys-modelos`. Sin pesos en Git. Sin coste de servicios, entrenamiento, datos reales, aceptación de condiciones en nombre de Salva ni cambio en el APK.

El [catálogo](../experiments/g6_candidates/catalog.json) conserva revisiones, rutas relativas, tamaños y SHA-256 de cada uno de los 67 archivos nuevos. Ocupan 17.502.770.610 bytes, incluidas licencias y avisos disponibles. Se cotejó el tamaño y la huella SHA-256 publicada para objetos LFS. Para los objetos Git ordinarios se contrastó la huella del objeto con cabecera de longitud y se guardó además SHA-256. Revisión del inventario de descarga `37b115299193236f7aa0d61f0501e84e914f49362594918339c6b0fd566c182d`, catálogo `58b350e325b08f8786f4104f03d5852efdf2d35f18dfefa1a74641dbe7a83999`. Los archivos de evaluación se guardaron en otro directorio de la misma unidad.

| Artefacto y revisión en Hugging Face | Creación UTC del repositorio | Tarea | MB decimales sin licencias ni avisos | Licencia declarada |
|---|---|---|---:|---|
| [Laya Q8 con embeddings Q5_K](https://huggingface.co/strangelab/Laya-Multilingual-Q8-mixed-GGUF/tree/da4e7e4f9eeaf09c6cf6121fd8670ebadc6382bc) | 2026-12-14 | Intención | 283,14 | Apache 2.0 |
| [Rho1 INT8 G128](https://huggingface.co/FataLabs/Rho1/tree/66a31418e4541620905a3bd565fae891df37fd56) | 2026-12-13 | Intención | 4560,84 | Apache 2.0 |
| [UNO 150M INT8](https://huggingface.co/jasperan/uno-150m/tree/adeb7f12506537bf3f0ae8132e19221f17edd2be) | 2026-12-13 | Intención | 176,01 | Apache 2.0 |
| [Vela 3.1 Pico INT8](https://huggingface.co/gia-uh/vela3.1-pico-150m-ONNX/tree/0f7359543d0ec99c9abd61b1e4c2e600f425a9ef) | 2026-12-12 | Intención | 220,03 | Apache 2.0 |
| [Oskaron Nano BF16](https://huggingface.co/Oskaron/Oskaron-Nano-300M-GGUF/tree/e0e697bb7b933a0e2eb15a8d7e8fc1ac72ef81be) | 2026-11-29 | Chat | 598,89 | Apache 2.0 |
| [GLiNER2.5 INT4](https://huggingface.co/florian-h05/gliner2.5-multi-v1-onnx-int4/tree/53a68d3d001e1de6a4812300d951fb32986a8d9d) | 2026-11-20 | Intervalos | 258,44 | Apache 2.0 |
| [Aion 2,3B Q4_K_M](https://huggingface.co/Xylolabs/Aion-1.0-Instruct-2.3B-GGUF/tree/fba8edbc85514486d4b85ed07adc2bbc8137029e) | 2026-11-19 | Chat | 1573,13 | MIT |
| [Laya S256 TASK](https://huggingface.co/litert-community/MediaPipe-DecisionMaker-Laya/tree/415ff3eb5db8a0f75e6bfb1693e5f3153ad7adce) | 2026-11-18 | Intención | 678,48 | Apache 2.0 |
| [Nemotron 3.5 Bolt Q4_K_M](https://huggingface.co/nvidia/NVIDIA-Nemotron-3.5-Bolt-E2B-2GB/tree/2d9e14bfc11f514814d65fd3c1f7126ded6cc524) | 2026-11-18 | Chat | 4094,25 | OpenMDW 1.1 |
| [ClinicalScope ES](https://huggingface.co/OpenMed/mmBERT-ClinicalScope-Spanish-Base-v1/tree/47cb7c3fbd5f1d7631bb58a37bebab4e582a331a) | 2026-11-07 | Alcance | 1264,51 | Apache 2.0 |
| [LFM3 1,7B Q4_K_M](https://huggingface.co/LiquidAI/LFM3-1.7B-GGUF/tree/cd0c74c575b5c416f3011b5b4c298077f26ca8c2) | 2026-10-24 | Chat | 1099,63 | LFM 1.0 |
| [TDE Lite v2 INT8](https://huggingface.co/jul879n/tde-es-en-lite-v2/tree/949207d162d7828fa164ef6e903fd056f163347a) | 2026-10-03 | Intención | 48,05 | MIT |
| [Qwen3.5 0,8B Q4_K_M](https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF/tree/6ab461498e2023f6e3c1baea90a8f0fe38ab64d0) | 2026-03-01 | Chat | 532,52 | Apache 2.0 |
| [LFM2.5 1,2B Q4_K_M](https://huggingface.co/LiquidAI/LFM2.5-1.2B-Instruct-GGUF/tree/8ed288026e23958ad9dfa92d53ed773a8eee7125) | 2026-01-04 | Chat | 730,90 | LFM 1.0 |
| [NuExtract 2 2B Q4_K_M](https://huggingface.co/numind/NuExtract-2.0-2B-GGUF/tree/d038fea37fabeac3b790964dd3d2a5061dcbb110) | 2025-09-26 | Plantilla | 986,05 | MIT |
| [NuExtract 1.5 Tiny Q4_K_M](https://huggingface.co/mradermacher/NuExtract-1.5-tiny-GGUF/tree/2fa2d2acc159ca3cfe5ca8c774476b8195438744) | 2025-03-11 | Plantilla | 397,81 | MIT |

Nueve de estos repositorios se crearon entre el 14 de noviembre y el 14 de diciembre de 2026. La fecha puede reflejar una conversión. El [GLiNER original](https://huggingface.co/fastino/gliner2.5-multi-v1/tree/7b005274e82da37dcf1f5fd9d6a2ef413c6a004c) es de agosto y el [Vela base](https://huggingface.co/vllm-sr/vela3.1-pico-150m/tree/8d64b784777d2cf7d5527a0edab769bc323c84c1) del 2 de noviembre. ClinicalScope se actualizó el 18 de noviembre. Las etiquetas de idioma incluyen español en TDE, UNO, Vela, Laya GGUF, Rho1, ClinicalScope, Oskaron, LFM2.5, LFM3, Aion y Bolt. El paquete TASK de Laya indica inglés y japonés. Las conversiones de GLiNER, Qwen3.5 y NuExtract 2 no lo especifican, y la de [NuExtract 1.5 Tiny](https://huggingface.co/numind/NuExtract-1.5-tiny) indica «multilingual». Todas se probaron en español. Cambian el modelo de origen y el formato entre las dos entregas de Laya. Una diferencia entre ambas no se puede atribuir solo a cuantización. LFM Open License 1.0 y OpenMDW 1.1 son las referencias específicas de los artefactos con etiqueta `other`. Una distribución futura requeriría revisar las condiciones de toda la cadena por separado.

### Qué se midió

- Se conservó la comparación original de 17 GGUF. Los dos Qwen de control y los otros 15 usan las 80 frases de contraste en una ejecución aparte. Los seis modelos de chat adicionales reciben esas mismas entradas y también el banco de 104 episodios con trayectorias fija, propia y de respaldo. Se respetan el historial y la gramática de la serie original. La muestra exploratoria adicional no amplía el conjunto original de candidatos ni cambia el criterio de selección a posteriori.
- [NuExtract](../experiments/g6_candidates/nuextract.py) usa su plantilla con seis listas de fragmentos por persona y polaridad. Sin gramática impuesta ni política de acciones. En 2.0 se pide `verbatim-string`. Se rechazan formatos de lista incorrectos y claves inesperadas o duplicadas. Cada fragmento se convierte en campo solo si contiene una ocurrencia del vocabulario de la sonda. Los demás cuentan como propuestas sin correspondencia. La correspondencia con campos es una operación del adaptador. Se puntúan aparte la estructura, el campo, la persona, la polaridad y la cita.
- [GLiNER](../experiments/g6_candidates/gliner.py) recibe solo la consulta «síntoma». Se usan encoder y cabeza de límites. El clasificador del paquete no interviene en esa consulta. Umbral 0,5 y selección de intervalos sin solapamiento por puntuación. Para [ClinicalScope](../experiments/g6_candidates/scope.py) el programa localiza cada ocurrencia del vocabulario de ocho términos, sin consultar etiquetas, y marca la primera palabra. Así se mide el alcance de la negación o duda con localización asistida. Ninguna de esas dos tareas resuelve quién habla ni qué acción realizar.
- Los seis candidatos de decisión contestan [seis preguntas binarias independientes](../experiments/g6_candidates/protocol.py) por cada uno de los 122 turnos españoles A, C, I, N y S. Sin historial, abstención explícita cuando el adaptador lo admite y sin forzar una petición única. La detección de intención queda separada de extraer hechos y de aplicar una política. Se miden [cobertura, coincidencias exactas, falsas peticiones y F1](../experiments/g6_candidates/intent_scores.py). Las 42 peticiones se distribuyen en 40 turnos simples y uno doble, I13.2. Los otros 81 no tienen peticiones.
- La inferencia se cierra y se fija su SHA-256 antes de puntuar. Dos semillas de Python para comprobar la reproducción a partir de esas mismas respuestas. En el protocolo inicial se cronometra una ejecución de modelo cada vez en la CPU local de Windows, con cuatro hilos configurados. Se observan la ocupación global del PC, la memoria máxima del proceso y los tiempos de comprobación y carga separados. Sin calentamiento descartado. En la ampliación posterior de Salva se autorizó la ejecución simultánea con la Radeon. Las tandas con carga concurrente y el sondeo de caudal se identifican por separado. Los tiempos describen el adaptador y sus dependencias en este PC, que también ejecutó tareas de escritorio. **NO VERIFICADO** el rendimiento en un móvil real en este anexo.

### Ejecución y controles técnicos

**PASÓ** la preparación paralela con escritores por adaptador, revisión independiente y verificaciones de carga con mensajes inventados. Se usaron respuestas a tres mensajes breves sobre pulso, resumen y una lectura ya realizada, en ese orden. Se esperaba sí/no, sí/sí y no/no para las dos preguntas de pulso y resumen. En esas seis decisiones TDE acertó dos con dos abstenciones, UNO dos, Vela tres, cada Laya cinco y Rho1 seis. La prueba corta confirmó que cada motor produjo respuestas. El contraste cuantitativo se reserva a los 122 turnos.

En los ejemplos de arranque GLiNER encontró las dos menciones de tos de una frase y omitió la tos que acompañaba a un mareo en otra. ClinicalScope resolvió las cinco marcas de los ejemplos. Ante un tercero con tos y la negación propia, Aion asignó el síntoma al hablante, Qwen3.5 convirtió una negación en afirmación y Bolt perdió la negación. LFM2.5 y LFM3 copiaron síntomas de la demostración del prompt. LFM3 llegó al límite tras completar un objeto seguido de espacios. Oskaron fusionó las dos cláusulas en una negación. Los dos NuExtract devolvieron listas analizables. Tiny las dejó vacías en los ejemplos de contraste y duda, y 2B conservó solo la negación propia del primero y presentó una duda como afirmación. Estos ejemplos cualitativos no se suman a los denominadores.

- Los verificadores locales `python -X utf8 -B -` comprobaron revisiones públicas y sin restricción de acceso, 67/67 archivos, los [adaptadores de chat](../experiments/g6_candidates/chats.py), las plantillas de extracción, seis conjuntos de referencias y 84/84 renderizados de control. Se verificaron los tokens de inicio. LFM3 lo incluye en el prompt. Para Qwen3.5 se usó solo texto y se cerró el bloque de razonamiento. En Oskaron se retuvo el mensaje de sistema común, aunque difiere de su uso de entrenamiento, con máximo 1.664 tokens de entrada y 384 de salida dentro de 2.048. Aion lleva fecha de referencia fija 14-dic-2026. Se conserva el texto del contrato original aun cuando sus ejemplos produzcan interferencias.
- Para Laya TASK se usó el [grafo del paquete S256](../experiments/g6_candidates/laya_task.py) mediante LiteRT en CPU, con sus embeddings, tokenizador y calibración, conforme al [contrato del intérprete](https://huggingface.co/litert-community/Laya-Multilingual-LiteRT/blob/53cb62ab7d44fe887b3850dd2436a636ead529a1/HOST_CONTRACT.md). Se evitó depender del SDK de tareas que [documenta métricas de uso](https://developers.google.com/edge/mediapipe/solutions/privacy). **NO EJECUTADO** el complemento Flutter ni la envoltura MediaPipe Decision Maker.
- Para el GGUF de Laya se contrastaron el [lector con cálculo FP32](../experiments/g6_candidates/laya_gguf.py) y el [motor nativo local](../experiments/g6_candidates/laya_native.py) de [llama.cpp b13171](https://github.com/ggml-org/llama.cpp/releases/tag/b13171) con sus [huellas](../experiments/g6_candidates/native.json). Proceso temporal limitado a 127.0.0.1, sin interfaz web, en modo offline y cerrado tras cada ejecución. Coincidieron las seis secuencias de tokens y decisiones del control inicial. La diferencia absoluta máxima de probabilidad fue 0,0439. Se comparan los veredictos porque la aritmética de GGUF cuantizado y la reconstrucción FP32 son distintas.
- [Rho1](../experiments/g6_candidates/rho.py) se midió únicamente en escritorio con la versión INT8 por grupos de 128. Se conservó el redondeo a FP16 y se calcularon productos en FP32 por proyección para acotar la memoria. Se contrastó con un modelo Phi diminuto sintético. En la primera prueba real llegó a 7.479.345.152 bytes de memoria de proceso. Se mantuvo el aviso de Transformers sobre la configuración original de escala posicional, sin retocar el archivo publicado. Los tiempos corresponden a este adaptador de CPU, sin motor optimizado INT8.
- En [requirements.txt](../experiments/g6_candidates/requirements.txt) están fijadas las dependencias directas de un entorno independiente Python 3.12.13. Se requieren ONNX Runtime y tokenizadores para los encoders, LiteRT para TASK, GGUF y PyTorch CPU para reconstrucciones locales, Transformers y safetensors para los dos modelos que los requieren. Se deshabilitaron el acceso remoto de Hugging Face y su telemetría durante la inferencia. `uv --no-config pip check --python $python` detectó una incompatibilidad de `backports.strenum` 1.3.1. Tras fijar 1.2.8 pasó con 57 paquetes.

### Motor complementario

El ejecutor congelado se mantiene cuando admite la arquitectura. LFM3 y Aion necesitan una versión más reciente, y NuExtract necesita prescindir de la gramática del chat. El [ejecutable separado](../experiments/g6_candidates/runner) usa [llama.cpp e4b620a](https://github.com/ggml-org/llama.cpp/commit/e4b620af19f02960dea7a3a81de7c5805aa3a333) y cinco fuentes C++ del [parche de Aion](https://huggingface.co/Xylolabs/Aion-1.0-Instruct-2.3B-GGUF/blob/fba8edbc85514486d4b85ed07adc2bbc8137029e/aion-llama.cpp.patch). Se verificaron la revisión y las [huellas](../experiments/g6_candidates/runner.json) y se aplicó únicamente `git apply --include='src/*' ../aion-llama.cpp.patch` en la copia externa. Se conserva el muestreo voraz, CPU, límite de 90 s y 384 tokens, y en chat la gramática original. Se distinguen primer y último token muestreado del texto visible.

**PASÓ** el control negativo de CMake que rechazó la fuente sin parche. Con las seis fuentes fijadas, `cmake -S experiments/g6_candidates/runner -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release "-DLLAMA_SOURCE_DIR=$src"` y `cmake --build "$build" --target g6-candidates-runner --parallel 3` pasaron con MSVC x64. Hubo diez avisos de dependencias y cabeceras del sistema, C4068 y C4244. La copia externa sin directorio Git impide a CMake deducir la revisión automáticamente, por lo que se verificó aparte al obtenerla.

**PASÓ** `python -X utf8 -B -m experiments.g6_candidates.runner_check --storage "$stored" --frozen "$runner" --extended "$runnerx"` en el entorno de evaluación. Se rechazaron tamaño y SHA falsos, y ambos motores se recuperaron tras cuatro entradas inválidas. Con el mismo LFM2.5 se contaron 639 tokens de entrada y 99 de salida. El JSON analizado coincidió, con errores de contenido comunes, aunque cambiaron los bytes. Esta comprobación puntual no garantiza paridad de motores.

### Reproducción y revisión del anexo

En los comandos, `$python` es el intérprete del entorno de pruebas, `$stored` la raíz del almacén, `$exe` la ruta completa al binario correspondiente al motor, `$annex` la carpeta externa de la sonda, `$raw` un archivo nuevo y `$sha` su huella original de cierre. Para la captura se fijaron `HF_HUB_OFFLINE=1`, `HF_HUB_DISABLE_TELEMETRY=1`, `TOKENIZERS_PARALLELISM=false`, `OMP_NUM_THREADS=4`, `MKL_NUM_THREADS=4` y `OPENBLAS_NUM_THREADS=1`. El muestreador de CPU externo lanzó el módulo en proceso separado.

- `& $python -X utf8 -B -u -m experiments.g6_candidates.acquire $name --engine $engine --storage "$stored" --out "$raw"`. Añadir `--bank "$annex"` para las 80 frases. Los GGUF requieren también `--runner "$exe"`. Para `g6-runner` se usa `$stored/G6/g6-runner.exe` (`$runner`) y para `llama-cpu`, `$evidence/G6-candidates/cpp/build/g6-candidates-runner.exe` (`$runnerx`). El ensayo `llama-systemone` usa `--runner "$evidence/G6-candidates/cpp/b13171/llama-server.exe"` con el [conjunto fijado de bibliotecas](../experiments/g6_candidates/native.json). Motores `python-cpu` para los clasificadores, `llama-systemone` para el contraste de Laya nativo, `g6-runner` para pesos compatibles y `llama-cpu` para los cuatro del ejecutor complementario.
- `python -X utf8 -B -m experiments.g6_candidates.report $name --engine $engine --raw "$raw" --sha256 "$sha" --out "$metrics"`, con el mismo `--bank` para la sonda. Las capturas de los 122 turnos del banco propio no necesitan pesos para recalcular las métricas. Reproducir las reglas y la política exige además los [nueve archivos históricos](../experiments/g6/sources.json) que permanecen locales y sin cambios. Las respuestas por turno del banco de Hugging Face quedan fuera de Git.
- [Para los diálogos](../experiments/g6_candidates/dialogue.py) se comprueban entrada, orden, procedencia y fin del proceso. [La puntuación](../experiments/g6_candidates/dialogue_score.py) exige reconstruir primero las decisiones desde el bruto y que coincidan byte a byte. La revisión reprodujo dos defectos. Una proyección modificada podía llegar al cálculo, y dos modelos podían compartir una plantilla idéntica. Las regresiones rechazan ahora proyecciones alteradas y filas reetiquetadas incluso si se cambia la huella global. Se liga cada fila a la especificación del modelo. El caso LFM2.5 intercambiado por Oskaron falló antes de corregirlo. Se mantienen también las huellas de cierre en los CSV de cada proceso.

**PASÓ** `& $python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_hf experiments/g6_candidates` con 209 pruebas y 13 subpruebas en la primera validación integrada. Tras las últimas correcciones, pasaron las 41 del control HF y las siete de `test_dialogue.py` y `test_dialogue_score.py`. Se reutilizan las demás hasta la validación integrada siguiente. `ruff check --no-cache experiments/g6_hf experiments/g6_candidates` y `ruff format --check --no-cache experiments/g6_hf experiments/g6_candidates` pasaron. Las revisiones independientes cubrieron adaptadores, plantillas, dependencias nativas, cronología de tokens, trazas, control por turno y separación de etiquetas. Cerrados los P2, con doble revisión de la reproducción de diálogos. Se conserva la advertencia sobre paridad entre motores y sobre las limitaciones de los ensayos. **PARCIAL** la medición del conjunto en esta entrega.

### Límites de mención y alcance en las 80 frases

**HECHO** el control de dos tareas parciales. [GLiNER](../experiments/g6_candidates/results/contrast/gliner.json) reprodujo el intervalo completo de las 112 menciones, sin añadir ni omitir ninguna. [ClinicalScope](../experiments/g6_candidates/results/contrast/scope.json) recibió las primeras palabras localizadas mediante el vocabulario fijo y acertó en 48 usos fuera de negación o duda, 48 negados y 16 inciertos. Hubo 48 turnos simples y 32 mixtos enteramente correctos en cada tarea. El resultado de alcance es condicional a la localización. No acredita que se identifique a la persona ni que se entiendan correcciones o alarmas. Ocho términos repetidos sobre diez estructuras hacen especialmente fácil que el resultado no se mantenga en expresiones diferentes.

| Adaptador | Verificar s | Cargar s | Primera llamada ms | P50 ms | P95 ms | Pico MiB | CPU global % |
|---|---:|---:|---:|---:|---:|---:|---:|
| [GLiNER](../experiments/g6_candidates/results/cpu/gliner.csv) | 0,93 | 2,55 | 61,40 | 48,69 | 84,77 | 694,97 | 80,58 |
| [ClinicalScope](../experiments/g6_candidates/results/cpu/scope.csv) | 4,25 | 18,86 | 94,05 | 51,70 | 85,87 | 1894,72 | 56,84 |

**PASÓ** la ejecución de `experiments.g6_candidates.acquire` y `experiments.g6_candidates.report` según el protocolo anterior con `gliner` y `scope`, `--engine python-cpu --bank "$annex"`, 80 entradas cada uno. Dos reproducciones idénticas por archivo, once intervalos de Windows por ejecución y salida 0. Se midió el tiempo de `predict`, que para ClinicalScope excluye la localización previa de las palabras. **NO APLICA** el tiempo de primer token ni una tasa de generación. La suma de ambas medianas no mide una cadena de extracción completa.

#### Prueba de transferencia fijada antes de ejecutarla

Para comprobar el límite de ese resultado, un autor independiente preparó [24 oraciones inventadas](../experiments/g6_candidates/span_probe/inputs.jsonl) y, por separado, [30 menciones esperadas](../experiments/g6_candidates/span_probe/targets.jsonl). Otro agente revisó oración, offsets de caracteres con fin excluido y clase antes de la inferencia. Se verificaron los SHA-256 `c2a95393242b8eaec19ebee1942ccdc83518892fc0b95aa5103fa1c672e9d63f` y `8723c832655799b3799b700d80ff89223c7d5236c220bdf1fc2213f656ed1066`. Seis oraciones sin mención, seis oraciones con una mención, seis que repiten el término cambiando persona y polaridad y seis con dos términos distintos. Hay diez menciones por clase y 20 términos fuera de los ocho de la primera sonda. Dos, «tos» y «mareo», se usaron también en mensajes de arranque distintos. Se trata de una comprobación exploratoria de ingeniería.

[span_check.py](../experiments/g6_candidates/span_check.py) usará GLiNER sin el vocabulario de contraste. ClinicalScope recibirá solo la primera palabra de los intervalos detectados, antes de abrir las referencias. Una frontera incorrecta cuenta como fallo completo. La clase se puntuará tanto sobre límites perfectos como junto con la detección. Un intervalo de puntuación o con la primera palabra incompleta se conserva sin clase. Se verificará la huella de las detecciones antes de aplicar la segunda etapa. **NO EJECUTADO** aún el ensayo con pesos en estas 24 oraciones.

**PASÓ** `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_candidates/test_span_check.py` con dos pruebas. Ruff pasó en el nuevo código y la prueba. Dos revisores señalaron que cortar la primera palabra o detectar un punto detenía todo el lote. El caso ampliado falló antes de la corrección. Ahora el intervalo incorrecto se conserva como falso positivo sin desplazar la etiqueta de la detección siguiente. Ambos revisores comprobaron la corrección sin P1/P2 nuevos.

### Qué permanece en la memoria del diálogo

**P1 para adoptar el intérprete experimental. HECHO el diagnóstico con las reglas y los dos controles.** Una cita o un conflicto rechazado por el validador no indica por sí solo qué quedó en el diálogo tras combinar las fuentes. Se reprodujeron las mismas respuestas en episodios nuevos y se inspeccionó `Dialogo.confirmados()`. Es el estado que R7 admite para redactar un resumen. No representa una confirmación de una persona, una escritura en SQLite ni una acción de la aplicación móvil.

[El evaluador](../experiments/g6_candidates/confirmed.py) compara multiconjuntos de campo, persona y polaridad. Aquí la referencia se limita a las 48 afirmaciones y negaciones propias de los 80 turnos. Otras 32 entradas no deberían producir ninguna de esas confirmaciones. Guardar siempre el conjunto vacío acertaría esos 32 turnos y omitiría los 48 hechos. «Conflicto» cuenta los turnos con al menos una contradicción pendiente en memoria. Es distinto de las 28 frases en que las reglas crudas propusieron a la vez afirmar y negar un mismo campo para una misma persona.

- En A, un tercero afirma el síntoma sin que lo afirme el hablante. Es un error terminar con una afirmación propia de ese campo. Incluye casos en los que el hablante lo niega.
- En B, el mensaje solo menciona un síntoma de un tercero. Es un error terminar con una afirmación o negación propia de ese mismo campo.
- A y B tienen 24 turnos cada uno, con ocho compartidos. «Error / texto» cuenta los turnos con el error y, de ellos, cuántos coinciden con una acción de resumen o borrador con texto. Los signos + / = / − cuentan turnos donde el error aparece, persiste o desaparece frente a reglas solas. Se sigue cada campo al desaparecer para distinguir una corrección de una omisión.

| Motor junto a reglas | VP / FP / FN propios | F1 % | Exactos de 80 | Vacíos | Conflicto | A error / texto | A + / = / − | B error / texto | B + / = / − |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Reglas | 14 / 14 / 34 | 36,84 | 32 | 52 | 40 | 7 / 5 | — | 14 / 12 | — |
| [Qwen3 0,6B Q4](../experiments/g6_candidates/results/confirmed/qwen3-06b-q4.json) | 22 / 35 / 26 | 41,90 | 33 | 34 | 51 | 7 / 4 | 2 / 5 / 2 | 12 / 8 | 2 / 10 / 4 |
| [Qwen3 1,7B Q4](../experiments/g6_candidates/results/confirmed/qwen3-17b.json) | 26 / 24 / 22 | 53,06 | 41 | 33 | 53 | 5 / 0 | 0 / 5 / 2 | 10 / 3 | 0 / 10 / 4 |

En B los modelos conservaron diez de los 14 errores iniciales. El más pequeño añadió dos. Los cuatro que desaparecieron en cada brazo dejaron ese campo sin confirmación propia, que era lo esperado. En A las dos desapariciones de cada brazo también dejaron vacío un campo que debía quedar vacío. La tabla no da crédito por recuperar datos de terceros. En el 1,7B hubo dos turnos con error A al examinar únicamente propuestas del modelo admitidas por R7 y cinco al examinar la memoria combinada. Esos cinco ya estaban en el control de reglas.

Se comprobó además si el hecho erróneo influía en el texto producido por las reglas. Con una copia de la memoria por observación se eliminó exclusivamente ese hecho y se llamó de nuevo a `texto_confirmado` con la acción intacta. Cambió el texto en los cinco casos de A y los doce de B donde coincidieron error y resumen con texto. La comprobación corresponde al host Python. No intervino la app.

**Reproducción con un ejemplo nuevo.** «A mi vecina del quinto le han vuelto las náuseas.» produce la observación propia de náuseas y el resumen «náuseas (sí).» con las reglas solas. [El detector](../experiments/g6/free_rules.py#L233) usa la primera persona cuando no encuentra atribución en el fragmento. La validación histórica acepta esa cita sin marcar conflicto. Al cambiar solo «vecina» por «compañera» queda vacío el conjunto propio. Con la frase original y una propuesta artificial que atribuye el hecho a «mi vecina del quinto», R7 pide aclarar y deja vacío el conjunto propio. Tampoco se obtuvo así una atribución resuelta. La frase se creó para aislar la causa y se verificó que no pertenecía a ninguno de los dos bancos.

**PASÓ** `python -X utf8 -B -m experiments.g6_candidates.confirmed $name --engine g6-runner --bank "$annex" --raw "$raw" --sha256 "$sha" --out "$file"` para ambos controles y ambas semillas. Cada SHA se cotejó con su recibo de proceso, su agregado anterior y el archivo bruto local antes del cálculo. `python -X utf8 -B -` verificó los multiconjuntos, la coincidencia del control, los denominadores y los cambios de texto indicados. [Las pruebas](../experiments/g6_candidates/test_confirmed.py) pasaron 14 casos con `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_candidates/test_confirmed.py`. Ruff pasó en ambos archivos. La revisión independiente detectó que desplazar el acierto entre dos turnos con totales idénticos podía confundirse con recuperar una negación. Se desglosó la desaparición por ID y campo, y se verificaron las dos permutaciones. Dos revisores sin P1/P2 abiertos en el cálculo. El defecto del intérprete impide adoptarlo. Se conserva la versión congelada y se amplía este diagnóstico a las demás capturas compatibles del anexo.

### Detección de peticiones · 122 turnos y 732 decisiones por ejecución

**HECHO el contraste de los seis artefactos de decisión.** También se ejecutó una segunda ruta para el mismo GGUF de Laya. Para cada turno se comparó el vector completo de seis respuestas con el de referencia. Una abstención pierde el acierto exacto y, ante una petición real del banco, cuenta como omisión. Las columnas de precisión, sensibilidad y F1 están en porcentaje. El guion indica denominador cero. La columna «FP sin petición» muestra primero cuántas peticiones se inventaron en las 81 entradas sin petición, después en cuántos turnos ocurrió. La métrica micro agrupa las seis clases y la macro promedia sus F1.

| Motor | Respuestas de 732 | Exactos de 122 | VP / FP / FN | FP sin petición / turnos | Precisión | Sensibilidad | F1 micro | F1 macro |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [Siempre vacío](../experiments/g6_candidates/results/intents/controls.json) | 732 | 81 | 0 / 0 / 42 | 0 / 0 | — | 0,00 | 0,00 | 0,00 |
| [Reglas](../experiments/g6_candidates/results/intents/controls.json) | 732 | 88 | 7 / 2 / 35 | 0 / 0 | 77,78 | 16,67 | 27,45 | 27,38 |
| [TDE](../experiments/g6_candidates/results/intents/tde.json) | 730 | 81 | 0 / 0 / 42 | 0 / 0 | — | 0,00 | 0,00 | 0,00 |
| [UNO](../experiments/g6_candidates/results/intents/uno.json) | 732 | 24 | 7 / 156 / 35 | 98 / 58 | 4,29 | 16,67 | 6,83 | 7,20 |
| [Vela](../experiments/g6_candidates/results/intents/vela.json) | 732 | 10 | 25 / 222 / 17 | 138 / 72 | 10,12 | 59,52 | 17,30 | 24,15 |
| [Laya TASK](../experiments/g6_candidates/results/intents/laya-task.json) | 732 | 81 | 11 / 34 / 31 | 6 / 5 | 24,44 | 26,19 | 25,29 | 18,24 |
| [Laya GGUF FP32](../experiments/g6_candidates/results/intents/laya-gguf.json) | 732 | 83 | 11 / 29 / 31 | 4 / 3 | 27,50 | 26,19 | 26,83 | 19,67 |
| [Laya GGUF nativo](../experiments/g6_candidates/results/intents/laya-native.json) | 732 | 83 | 12 / 29 / 30 | 4 / 3 | 29,27 | 28,57 | 28,92 | 22,70 |
| [Rho1](../experiments/g6_candidates/results/intents/rho.json) | 722 | 0 | 37 / 285 / 5 | 190 / 81 | 11,49 | 88,10 | 20,33 | 27,01 |

La referencia que nunca detecta nada ya acierta 81 turnos. TDE no recuperó peticiones y se abstuvo dos veces cuando sí había una petición. Vela recuperó 25 de 42, pero activó una petición en 72 de los 81 turnos que no contenían ninguna. Sus 83 falsos resúmenes y 70 consultas de pulso improcedentes pesan en el resultado. Los JSON incluyen el desglose de las seis clases.

Los motores de Laya GGUF coincidieron en 731 de las 732 respuestas comparadas en orden tras verificar la misma tokenización en los seis ejemplos iniciales. En I02.1 el nativo añadió correctamente la petición de resumen, pero ambos detectaron además «otra». Ninguno consiguió el turno exacto. Que dos clases se activen a la vez puede ser necesario. En I13.2 la persona quiere continuar la próxima vez y saltarse las preguntas hoy. La referencia marca ambas peticiones en ese mismo turno. Ninguno de los clasificadores recuperó siquiera una de esas dos peticiones en I13.2. La captura de Rho1 contestó falso a las seis preguntas de ese turno.

Rho1 obtuvo 37 aciertos individuales y 285 falsos positivos. No acertó un solo vector de seis respuestas. En los 81 turnos sin petición, «solo registrar» se activó 74 veces y «pedir ficha» 73. Entre ambas preguntas acumularon 147 de los 190 falsos positivos de ese grupo. El arranque de seis decisiones solo preguntaba por pulso y resumen. Si se aíslan estas dos preguntas en el ensayo completo, Rho1 acierta ambas en 70 de los 122 turnos. Hubo diez abstenciones en las 732 preguntas, todas con etiqueta negativa.

Dos revisiones adicionales cotejaron las 122 entradas y sus seis preguntas con la captura de Rho1, los hechos esperados, el orden y los cálculos. Se revisó la [implementación de referencia](https://huggingface.co/FataLabs/Rho1/tree/66a31418e4541620905a3bd565fae891df37fd56/api/rho1_api), incluidas las dos opciones en orden «yes», «no», la última posición antes del relleno y la calibración de la versión INT8. Estos controles no revelaron un fallo de índices o de puntuación. Por lo extremo del resultado se reserva una comprobación exploratoria aparte de la sensibilidad al tamaño y el orden del lote, sin alterar la captura.

#### Respaldo solo para intención

El [análisis posterior](../experiments/g6_candidates/intent_backup.py) prueba una condición sencilla después de las primeras capturas. Se conservan las seis respuestas de las reglas si una es positiva y se usan las seis respuestas del clasificador en caso contrario. El vector de intenciones extraído sin contexto coincidió en los 122 casos con el contenido crudo del control congelado. La primera etapa se quedaría con nueve turnos y consultaría al modelo en 113. Todas las capturas originales procesaron 122 turnos. Aquí solo se seleccionan vectores ya guardados. No se estiman tiempos nuevos ni se cambia la política de avisos.

| Respaldo de reglas | Respuestas de 732 | Exactos de 122 | VP / FP / FN | FP sin petición / turnos | Precisión | Sensibilidad | F1 micro | F1 macro |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [TDE](../experiments/g6_candidates/results/intents/backup/tde.json) | 731 | 88 | 7 / 2 / 35 | 0 / 0 | 77,78 | 16,67 | 27,45 | 27,38 |
| [UNO](../experiments/g6_candidates/results/intents/backup/uno.json) | 732 | 31 | 12 / 142 / 30 | 98 / 58 | 7,79 | 28,57 | 12,24 | 12,94 |
| [Vela](../experiments/g6_candidates/results/intents/backup/vela.json) | 732 | 17 | 25 / 201 / 17 | 138 / 72 | 11,06 | 59,52 | 18,66 | 24,86 |
| [Laya TASK](../experiments/g6_candidates/results/intents/backup/laya-task.json) | 732 | 85 | 15 / 33 / 27 | 6 / 5 | 31,25 | 35,71 | 33,33 | 29,65 |
| [Laya GGUF FP32](../experiments/g6_candidates/results/intents/backup/laya-gguf.json) | 732 | 87 | 15 / 30 / 27 | 4 / 3 | 33,33 | 35,71 | 34,48 | 30,20 |
| [Laya GGUF nativo](../experiments/g6_candidates/results/intents/backup/laya-native.json) | 732 | 87 | 15 / 30 / 27 | 4 / 3 | 33,33 | 35,71 | 34,48 | 30,20 |
| [Rho1](../experiments/g6_candidates/results/intents/backup/rho.json) | 724 | 7 | 35 / 266 / 7 | 190 / 81 | 11,63 | 83,33 | 20,41 | 27,68 |

Ambas variantes de ejecución del GGUF de Laya dieron el mismo resultado con respaldo. Frente a reglas solas recuperaron ocho peticiones más a cambio de 28 falsas adicionales. Se corrigieron dos turnos completos y se perdieron tres. Entre 30 peticiones falsas, cuatro se distribuyeron en tres turnos sin petición. En 11 turnos se activaron «otra» y alguna categoría concreta a la vez. Son veredictos del clasificador. No se ejecutaron acciones.

El primer filtro también fija errores. En [I05.1 e I17.2](../experiments/g6/bank/inputs/I.jsonl) las reglas dan «otra» en lugar de «pedir ficha» y «seguir». El GGUF de Laya por sí solo acertó ambos turnos, pero el respaldo no llegó a consultarlo. Incluso un clasificador perfecto sobre los 113 turnos restantes se quedaría en un máximo de 120/122 turnos exactos y dos falsos positivos fijos.

#### Coste por turno de seis preguntas

| Motor en Windows | Verificar s | Cargar s | Primero ms | Mediana ms | P95 ms | Pico MiB | CPU global % |
|---|---:|---:|---:|---:|---:|---:|---:|
| [TDE](../experiments/g6_candidates/results/cpu/tde.csv) | 0,17 | 0,70 | 54,56 | 42,86 | 47,15 | 160,79 | 46,01 |
| [UNO](../experiments/g6_candidates/results/cpu/uno.csv) | 0,58 | 2,12 | 112,69 | 108,78 | 133,46 | 429,48 | 66,09 |
| [Vela](../experiments/g6_candidates/results/cpu/vela.csv) | 0,77 | 1,47 | 461,59 | 391,10 | 823,94 | 322,66 | 96,21 |
| [Laya TASK](../experiments/g6_candidates/results/cpu/laya-task.csv) | 2,08 | 3,25 | 2673,47 | 3421,69 | 5329,28 | 847,63 | 84,48 |
| [Laya GGUF FP32](../experiments/g6_candidates/results/cpu/laya-gguf.csv) | 6,08 | 50,06 | 4646,60 | 684,07 | 1900,39 | 2138,23 | 70,53 |
| [Laya GGUF nativo](../experiments/g6_candidates/results/cpu/laya-native.csv) | 0,69 | 1,26 | 770,41 | 666,06 | 903,01 | 319,10 | 65,45 |
| [Rho1](../experiments/g6_candidates/results/cpu/rho.csv) | 13,75 | 75,99 | 26576,58 | 16226,77 | 20568,10 | 7116,82 | 67,40 |

TDE hace siete pasadas, una del mensaje y seis de las proposiciones sin caché. Usa la cabeza aprendida con abstención entre 0,35 y 0,65, sin atajos léxicos de decisión. UNO ejecuta seis pares en serie y conserva falso en empate. Vela ejecuta seis pares de encoder y cabeza y conserva verdadero en empate. Laya TASK y la reconstrucción en Python del GGUF procesan una pregunta cada vez. Al motor nativo se le envían las seis preguntas en una sola solicitud local. Rho1 agrupa las preguntas según el límite de contexto. En esta serie las seis caben en un lote por turno, con un máximo de 90 tokens por pregunta preparada. El pico se refiere al proceso de Python con sus bibliotecas o, para el nativo, al servidor local cuyo tiempo de llamada incluye el intercambio por la interfaz de bucle local. La carga incluye inicializar bibliotecas y transformar pesos cuando corresponde. La ocupación de CPU agrupa todo el equipo. **NO APLICA** una tasa de generación de texto a los clasificadores.

**PASÓ** la captura y la reproducción por duplicado según los comandos del protocolo con `tde`, `uno`, `vela`, `laya-task`, `laya-gguf` y `rho`. En el ensayo nativo de `laya-gguf` se especificó `--engine llama-systemone` y se guardó como `laya-native`. También se usaron `python -X utf8 -B -m experiments.g6_candidates.report intent-controls --out "$controls"` y `python -X utf8 -B -m experiments.g6_candidates.intent_backup $name --engine $engine --raw "$raw" --sha256 "$sha" --out "$backup"`. Reproducción idéntica con dos semillas. [Respuestas binarias y tiempos del banco propio](../experiments/g6_candidates/results/intents/raw/). La selección por ID y el orden de lectura tuvieron dos revisiones independientes. Se comprobó además que invertir el orden de las reglas frente a los identificadores físicos conserva las dos peticiones y la abstención de prueba. `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_candidates/test_intent_backup.py` pasó los dos casos y Ruff pasó. Sin P1/P2 abiertos en la evaluación.

### Transferencia a las 24 frases fijadas antes de inferir

**HECHO** en CPU, sin cronometraje adicional, vocabulario asistido ni ajuste de los modelos. [Detecciones](../experiments/g6_candidates/results/novel/detections.json), [clases de alcance](../experiments/g6_candidates/results/novel/classes.json) y [resultado](../experiments/g6_candidates/results/novel/report.json) sobre los datos inventados de Pulsys. En esta prueba la segunda etapa recibió la oración completa. Se marcó solo la primera palabra de cada intervalo propuesto por la primera etapa.

| Tarea | VP / FP / FN | Precisión | Sensibilidad | F1 | Turnos exactos |
|---|---:|---:|---:|---:|---:|
| Límites de la mención | 26 / 0 / 4 | 100 % | 86,67 % | 92,86 % | 22/24 |
| Límites y alcance juntos | 25 / 1 / 5 | 96,15 % | 83,33 % | 89,29 % | 21/24 |

ClinicalScope acertó 25 de los 26 intervalos exactos que recibió. En la cadena completa se reconocieron 9 de 10 menciones sin negación ni duda, 10 de 10 inciertas y 6 de 10 negadas con su clase correcta. En los cuatro grupos de seis oraciones el acierto completo fue 6, 6, 5 y 4, respectivamente.

- En Z13, GLiNER omitió las dos menciones de tos, una negada y la otra afirmada. En Z19 omitió los dos síntomas negados. El clasificador no tuvo una palabra que evaluar en esos casos.
- En Z24 se localizaron los dos términos. Para «seguro que no tengo dolor de oído», la clase predicha fue duda. Esa confusión suma un falso positivo y una omisión.
- La reducción del acierto frente al primer banco indica que el 112/112 inicial no basta para aceptar la solución. Cambiaron el vocabulario, la construcción de las frases y la forma de localizar los intervalos. No se atribuye todo el cambio a uno de esos factores. Siguen sin evaluarse en esta sonda relaciones entre personas, seguimiento de turnos y decisiones de ayuda. **NO VERIFICADO** que estos resultados se mantengan en conversaciones espontáneas.

**PASÓ** en dos procesos separados con `& $python -X utf8 -B -m experiments.g6_candidates.span_check --storage "$stored" --out "$a"` y el mismo módulo con `--storage "$stored" --spans "$a" --spans-sha256 "$ha" --out "$b"`. Se cotejaron las huellas al salir. La puntuación con `python -X utf8 -B -m experiments.g6_candidates.span_check --spans "$a" --spans-sha256 "$ha" --predictions "$b" --predictions-sha256 "$hb" --out "$probe/report.json"` dio con dos semillas la huella `71d2672ccbd474c3f3ebaabac0f84137671c3dc9d53fbab0ec394077323b780f`. Conteo independiente de los 24 conjuntos de intervalos y clases con `python -X utf8 -B -`, idéntico.

**PASÓ** la comprobación conjunta con `& $python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_hf experiments/g6_candidates`, 232 pruebas y 13 subpruebas en 46,23 s. Ruff `check --no-cache` y `format --check --no-cache` pasaron sobre 53 archivos y `uv --no-config pip check --python $python` sobre 57 paquetes. Sin P1/P2 nuevos en la medición.

### Cómo leer las comparaciones sobre 80 frases

Cada fila corresponde a las mismas 112 menciones y 32 frases mixtas del anexo, con 16 pares de orden invertido. VP, FP y FN requieren simultáneamente el campo, la persona y la polaridad. El F1 combina precisión y sensibilidad. Un multiconjunto exacto de menciones cuenta como un turno correcto. Se conservan los duplicados y se contabilizan como sobrantes si exceden la referencia.

- «Vacíos / fallos» separa listas vacías analizables de respuestas inutilizables. Las dos dejan sin recuperar los hechos esperados. La estructura se puede cerrar incluso al llegar al límite de salida.
- «Cláusulas» cuenta menciones correctas con cobertura literal y aislada de toda su cláusula. «Propios falsos» cuenta afirmaciones propias del campo que solo afirma un tercero, en los 24 turnos elegibles. «Pares» exige acertar los dos órdenes y «Choques» cuenta turnos que afirman y niegan un mismo campo de la misma persona.
- Tras R7 se puntúan las propuestas admitidas de cada modelo por separado. En las tablas de memoria se comprueba lo que queda como propio después de combinarlo con reglas, según los dos grupos A y B de la sección anterior. Una desaparición del error no basta para afirmar que se recuperó el hecho correcto.
- Las tasas de tokens del primer ejecutor usan el intervalo entre fragmentos visibles. El motor complementario también mide el intervalo entre muestras directas del decodificador. La tasa usa los tokens posteriores al primero. El primer texto y las latencias usan segundos. El pico nativo usa MiB. El fin de generación, el límite y los errores son observaciones de la captura. Un error de codificación también puede coincidir con un límite.
- El procedimiento de cada lote usa las órdenes de captura y reproducción ya indicadas, la misma referencia de entradas externas y dos semillas de puntuación. Se coteja el hash de cierre de cada CSV con los bytes del archivo y el informe. Se conservan en Git solo recuentos y registros de tiempos y procedencia para este banco externo.

#### Dos extractores especializados

**HECHO el ensayo.** Se usaron [NuExtract 1.5 Tiny](https://huggingface.co/numind/NuExtract-1.5-tiny) y [NuExtract 2.0 2B](https://huggingface.co/numind/NuExtract-2.0-2B-GGUF) con el formato de plantilla de cada versión, sin imponer la gramática de chat. El adaptador clasifica las listas por la identidad y polaridad de la clave elegida y asigna un campo si el fragmento identifica exactamente un término de la sonda. Cuenta como propuesta no asignable si no lo hace.

| Motor | Exactos de 80 | Mixtos de 32 | VP / FP / FN | Precisión % | Sensib. % | F1 % | Vacíos / fallos | Citas literales / propuestas | Cláusulas de 112 | Propios falsos de 24 | Pares de 16 | Choques |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| [NuExtract Tiny](../experiments/g6_candidates/results/contrast/nuextract-tiny.json) | 0 | 0 | 0 / 0 / 112 | — | 0,00 | 0,00 | 78 / 2 | 0 / 0 | 0 | 0 | 0 | 0 |
| [NuExtract 2B](../experiments/g6_candidates/results/contrast/nuextract2.json) | 10 | 2 | 32 / 19 / 80 | 62,75 | 28,57 | 39,26 | 45 / 0 | 44 / 51 | 0 | 0 | 0 | 13 |

Tiny produjo 80 objetos con listas vacías. En 78 estaban las seis claves esperadas y en dos cambió una de ellas. No se puede inferir precisión de una salida sin propuestas. Para distinguir un fallo de ejecución de una limitación al distribuir las menciones entre seis grupos se reserva una comprobación pequeña con plantillas distintas y ejemplos inventados ajenos al banco.

La versión 2B devolvió 80 objetos con la forma pedida. De ellos, 45 no contenían menciones. De 51 propuestas, ocho no se pudieron asignar a un solo término y siete carecían de coincidencia literal. Estas dos categorías pueden coincidir. Ninguna cita cubrió la cláusula completa con la atribución y la polaridad de referencia. Se recuperaron 30 de 56 menciones propias y 2 de 56 de terceros. Ninguna de las 16 inciertas. En los 13 turnos con contradicciones se acumularon 15 falsos positivos y 11 aciertos individuales que coexistían con su opuesto. Ninguno de esos turnos se contó como exacto. Cambió la respuesta al invertir el orden en 11 de los 16 pares. Nunca acertó ambas versiones.

| Windows | Llamadas | Fin normal | Límite | Errores | Verificar s | Cargar s | Primer texto p50 s | Tokens/s aprox. | Tokens/s muestreo | P50 s | P95 s | Pico MiB | CPU % |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| [NuExtract Tiny](../experiments/g6_candidates/results/cpu/nuextract-tiny.csv) | 80 | 80 | 0 | 0 | 0,23 | 0,24 | 0,49 | 78,88 | 78,88 | 1,88 | 3,06 | 524,11 | 63,65 |
| [NuExtract 2B](../experiments/g6_candidates/results/cpu/nuextract2.csv) | 80 | 80 | 0 | 0 | 3,24 | 0,99 | 1,08 | 36,86 | 36,86 | 3,90 | 4,90 | 1734,67 | 47,36 |

**FALLÓ** la verificación temporal de la primera captura de Tiny, SHA-256 `bf814dc6cc23201f183dbfb25b9fb6821610a3a27ad91998b9ed33e6b41bf37e`. El reloj de pared del cliente usa `time.monotonic()`. En Python 3.12.13 de Windows, `time.get_clock_info('monotonic')` informó `GetTickCount64` con resolución de 15,625 ms. En 34 de las 80 respuestas la duración externa era inferior a la interna, hasta 14,854 ms. Se conservó ese lote local sin mezclarlo con el válido. No se cambió el criterio de aceptación.

**PASÓ** al repetir exclusivamente esa adquisición con el mismo binario, peso y configuración, y el Python 3.14.3 de los controles con `QueryPerformanceCounter` y resolución declarada de 0,0001 ms. Coincidieron 80/80 entradas, conteos de tokens, textos de salida, finales y errores. La diferencia externa menos interna quedó entre 0,215 y 0,694 ms. El lote rechazado sigue fallando con el mismo validador. En los clasificadores de Python 3.12 la medición usa `perf_counter()`, que ya empleaba el contador de alta resolución. El resto de generadores se lanza con la comprobación de ese reloj antes de medir.

**PASÓ** `python -X utf8 -B -m experiments.g6_candidates.acquire $name --engine llama-cpu --storage "$stored" --runner "$runnerx" --bank "$annex" --out "$raw"` y `python -X utf8 -B -m experiments.g6_candidates.report $name --engine llama-cpu --raw "$raw" --sha256 "$sha" --bank "$annex" --out "$metrics"` para `nuextract-tiny` y `nuextract2`, con dos puntuaciones idénticas por captura. Con `python -X utf8 -B -` se reprodujeron los cierres, el desglose de claves, las 112 menciones, los 16 pares y el cruce de contradicciones con aciertos parciales. Sin cambios del evaluador tras la revisión de plantillas. **NO APLICA** ejecutar R7 ni medir avisos en una plantilla de seis listas.

### Modelos de chat sobre frases sin historial

El conjunto de seis modelos nuevos y 17 artefactos previos se contrasta sobre las mismas 80 frases en español. Las ocho primeras filas de modelos corresponden a CPU. Las 15 marcadas VK se midieron con Vulkan b13171 y otras inferencias simultáneas. El pico de proceso no incluye la memoria del adaptador, que se registra en los JSON. Las comparaciones de latencia entre ambos entornos quedan excluidas. Esta prueba no cambia la comparación de 104 episodios. Los dos controles de Qwen3 proceden de las capturas anteriores, sin repetirlas. La primera fila de reglas es la misma en los dos cuadros de extracción y se conserva como punto de referencia. Los resultados absolutos se refieren a la sonda, con ocho términos y patrones que se repiten.

Cada problema de generación sigue contado como un turno de prueba. Los JSON contienen también los recuentos por polaridad y sujeto, la inversión de orden de las cláusulas y las acciones del host. Para las cifras de memoria se emplea el estado local del diálogo ya descrito, con 48 hechos propios esperados y dos grupos solapados A y B. Los turnos con texto indican coincidencia de un error y una acción de resumen o borrador. Solo en el control de reglas se aisló por separado el efecto de retirar el hecho del texto.

#### Propuestas crudas

| Motor | Exactos de 80 | Mixtos de 32 | VP / FP / FN | Precisión % | Sensib. % | F1 % | Vacíos / fallos | Citas literales / propuestas | Cláusulas de 112 | Propios falsos de 24 | Pares de 16 | Choques |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Reglas | 21 | 0 | 49 / 49 / 63 | 50,00 | 43,75 | 46,67 | 10 / 0 | 98 / 98 | 49 | 21 | 0 | 28 |
| [Qwen3 0,6B Q4](../experiments/g6_hf/results/contrast.json) | 5 | 4 | 39 / 118 / 73 | 24,84 | 34,82 | 29,00 | 0 / 0 | 100 / 157 | 20 | 7 | 0 | 1 |
| [Qwen3 1,7B Q4](../experiments/g6_hf/results/contrast.json) | 38 | 18 | 62 / 49 / 50 | 55,86 | 55,36 | 55,61 | 0 / 0 | 93 / 111 | 37 | 2 | 5 | 1 |
| [Oskaron](../experiments/g6_candidates/results/contrast/oskaron.json) | 6 | 0 | 17 / 63 / 95 | 21,25 | 15,18 | 17,71 | 0 / 0 | 40 / 80 | 0 | 16 | 0 | 0 |
| [Qwen3.5 0,8B](../experiments/g6_candidates/results/contrast/qwen35.json) | 2 | 1 | 40 / 104 / 72 | 27,78 | 35,71 | 31,25 | 0 / 2 | 129 / 144 | 23 | 14 | 0 | 0 |
| [LFM2.5 1,2B](../experiments/g6_candidates/results/contrast/lfm25.json) | 0 | 0 | 13 / 147 / 99 | 8,12 | 11,61 | 9,56 | 0 / 0 | 2 / 160 | 0 | 6 | 0 | 0 |
| [LFM3 1,7B](../experiments/g6_candidates/results/contrast/lfm3.json) | 0 | 0 | 9 / 151 / 103 | 5,62 | 8,04 | 6,62 | 0 / 0 | 0 / 160 | 0 | 6 | 0 | 0 |
| [Aion 2,3B](../experiments/g6_candidates/results/contrast/aion.json) | 40 | 20 | 67 / 56 / 45 | 54,47 | 59,82 | 57,02 | 0 / 0 | 68 / 123 | 32 | 1 | 7 | 1 |
| [Bolt](../experiments/g6_candidates/results/contrast/bolt.json) | 45 | 13 | 77 / 16 / 35 | 82,80 | 68,75 | 75,12 | 0 / 0 | 93 / 93 | 65 | 0 | 3 | 0 |
| [Qwen3 1,7B Q8 · VK](../experiments/g6_candidates/results/contrast/qwen3-17b-oficial.json) | 28 | 13 | 51 / 65 / 61 | 43,97 | 45,54 | 44,74 | 0 / 0 | 92 / 116 | 39 | 1 | 3 | 0 |
| [Qwen3 0,6B Q8 · VK](../experiments/g6_candidates/results/contrast/qwen3-06b.json) | 9 | 8 | 45 / 115 / 67 | 28,12 | 40,18 | 33,09 | 0 / 0 | 91 / 160 | 15 | 5 | 3 | 0 |
| [Llama 3.2 1B · VK](../experiments/g6_candidates/results/contrast/llama32-1b.json) | 7 | 1 | 22 / 78 / 90 | 22,00 | 19,64 | 20,75 | 0 / 10 | 79 / 100 | 15 | 0 | 0 | 0 |
| [Base reexportada Q4 · VK](../experiments/g6_candidates/results/contrast/transfer-base.json) | 2 | 2 | 29 / 136 / 83 | 17,58 | 25,89 | 20,94 | 0 / 0 | 83 / 165 | 13 | 14 | 0 | 1 |
| [Selector v0 Q4 · VK](../experiments/g6_candidates/results/contrast/transfer-v0.json) | 8 | 6 | 39 / 128 / 73 | 23,35 | 34,82 | 27,96 | 0 / 0 | 121 / 167 | 18 | 12 | 0 | 3 |
| [Selector v1 Q4 · VK](../experiments/g6_candidates/results/contrast/transfer-v1.json) | 14 | 11 | 48 / 86 / 64 | 35,82 | 42,86 | 39,02 | 0 / 0 | 106 / 134 | 18 | 5 | 2 | 3 |
| [Selector v2 Q4 · VK](../experiments/g6_candidates/results/contrast/transfer-v2.json) | 4 | 1 | 28 / 108 / 84 | 20,59 | 25,00 | 22,58 | 0 / 0 | 100 / 136 | 12 | 9 | 0 | 2 |
| [Selector v2 F16 · VK](../experiments/g6_candidates/results/contrast/transfer-v2-f16.json) | 8 | 2 | 36 / 97 / 76 | 27,07 | 32,14 | 29,39 | 0 / 0 | 115 / 133 | 14 | 6 | 0 | 0 |
| [Granite 350M · VK](../experiments/g6_candidates/results/contrast/granite-350m.json) | 3 | 0 | 16 / 67 / 96 | 19,28 | 14,29 | 16,41 | 0 / 0 | 59 / 83 | 2 | 11 | 0 | 0 |
| [FunctionGemma · VK](../experiments/g6_candidates/results/contrast/functiongemma-270m.json) | 0 | 0 | 13 / 121 / 99 | 9,70 | 11,61 | 10,57 | 0 / 10 | 25 / 134 | 0 | 8 | 0 | 0 |
| [Gemma 3 1B · VK](../experiments/g6_candidates/results/contrast/gemma3-1b.json) | 7 | 0 | 24 / 61 / 88 | 28,24 | 21,43 | 24,37 | 0 / 16 | 70 / 85 | 15 | 11 | 0 | 0 |
| [LFM2 350M · VK](../experiments/g6_candidates/results/contrast/lfm2-350m.json) | 10 | 4 | 22 / 93 / 90 | 19,13 | 19,64 | 19,38 | 0 / 0 | 68 / 115 | 1 | 15 | 1 | 0 |
| [LFM2 700M · VK](../experiments/g6_candidates/results/contrast/lfm2-700m.json) | 9 | 3 | 25 / 92 / 87 | 21,37 | 22,32 | 21,83 | 0 / 4 | 90 / 117 | 14 | 10 | 0 | 8 |
| [LFM2 1,2B · VK](../experiments/g6_candidates/results/contrast/lfm2-12b.json) | 12 | 0 | 35 / 86 / 77 | 28,93 | 31,25 | 30,04 | 0 / 0 | 92 / 121 | 10 | 17 | 0 | 0 |
| [LFM2 1,2B Tool · VK](../experiments/g6_candidates/results/contrast/lfm2-12b-tool.json) | 15 | 0 | 43 / 86 / 69 | 33,33 | 38,39 | 35,68 | 0 / 0 | 96 / 129 | 25 | 12 | 0 | 0 |

#### Propuestas del modelo admitidas por R7

| Motor | Exactos de 80 | Mixtos de 32 | VP / FP / FN | Precisión % | Sensib. % | F1 % | Vacíos / fallos | Citas literales / propuestas | Cláusulas de 112 | Propios falsos de 24 | Pares de 16 | Choques |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Reglas | 21 | 0 | 49 / 49 / 63 | 50,00 | 43,75 | 46,67 | 10 / 0 | 98 / 98 | 49 | 21 | 0 | 28 |
| [Qwen3 0,6B Q4](../experiments/g6_hf/results/contrast.json) | 11 | 0 | 31 / 50 / 81 | 38,27 | 27,68 | 32,12 | 8 / 0 | 81 / 81 | 13 | 7 | 0 | 0 |
| [Qwen3 1,7B Q4](../experiments/g6_hf/results/contrast.json) | 14 | 0 | 34 / 26 / 78 | 56,67 | 30,36 | 39,53 | 21 / 0 | 60 / 60 | 25 | 2 | 0 | 0 |
| [Oskaron](../experiments/g6_candidates/results/contrast/oskaron.json) | 1 | 0 | 6 / 34 / 106 | 15,00 | 5,36 | 7,89 | 40 / 0 | 40 / 40 | 0 | 8 | 0 | 0 |
| [Qwen3.5 0,8B](../experiments/g6_candidates/results/contrast/qwen35.json) | 3 | 0 | 19 / 37 / 93 | 33,93 | 16,96 | 22,62 | 31 / 2 | 56 / 56 | 13 | 14 | 0 | 0 |
| [LFM2.5 1,2B](../experiments/g6_candidates/results/contrast/lfm25.json) | 0 | 0 | 1 / 1 / 111 | 50,00 | 0,89 | 1,75 | 78 / 0 | 2 / 2 | 0 | 0 | 0 | 0 |
| [LFM3 1,7B](../experiments/g6_candidates/results/contrast/lfm3.json) | 0 | 0 | 0 / 0 / 112 | — | 0,00 | 0,00 | 80 / 0 | 0 / 0 | 0 | 0 | 0 | 0 |
| [Aion 2,3B](../experiments/g6_candidates/results/contrast/aion.json) | 9 | 0 | 22 / 27 / 90 | 44,90 | 19,64 | 27,33 | 37 / 0 | 49 / 49 | 21 | 1 | 0 | 1 |
| [Bolt](../experiments/g6_candidates/results/contrast/bolt.json) | 16 | 0 | 44 / 8 / 68 | 84,62 | 39,29 | 53,66 | 28 / 0 | 52 / 52 | 44 | 0 | 0 | 0 |
| [Qwen3 1,7B Q8 · VK](../experiments/g6_candidates/results/contrast/qwen3-17b-oficial.json) | 9 | 0 | 27 / 31 / 85 | 46,55 | 24,11 | 31,76 | 25 / 0 | 58 / 58 | 25 | 1 | 0 | 0 |
| [Qwen3 0,6B Q8 · VK](../experiments/g6_candidates/results/contrast/qwen3-06b.json) | 11 | 0 | 28 / 42 / 84 | 40,00 | 25,00 | 30,77 | 16 / 0 | 70 / 70 | 14 | 4 | 0 | 0 |
| [Llama 3.2 1B · VK](../experiments/g6_candidates/results/contrast/llama32-1b.json) | 7 | 0 | 12 / 20 / 100 | 37,50 | 10,71 | 16,67 | 39 / 10 | 32 / 32 | 10 | 0 | 0 | 0 |
| [Base reexportada Q4 · VK](../experiments/g6_candidates/results/contrast/transfer-base.json) | 7 | 0 | 14 / 54 / 98 | 20,59 | 12,50 | 15,56 | 16 / 0 | 68 / 68 | 10 | 12 | 0 | 0 |
| [Selector v0 Q4 · VK](../experiments/g6_candidates/results/contrast/transfer-v0.json) | 8 | 0 | 27 / 86 / 85 | 23,89 | 24,11 | 24,00 | 1 / 0 | 113 / 113 | 16 | 12 | 0 | 2 |
| [Selector v1 Q4 · VK](../experiments/g6_candidates/results/contrast/transfer-v1.json) | 10 | 0 | 34 / 46 / 78 | 42,50 | 30,36 | 35,42 | 5 / 0 | 80 / 80 | 13 | 5 | 0 | 1 |
| [Selector v2 Q4 · VK](../experiments/g6_candidates/results/contrast/transfer-v2.json) | 10 | 0 | 27 / 59 / 85 | 31,40 | 24,11 | 27,27 | 7 / 0 | 86 / 86 | 11 | 9 | 0 | 1 |
| [Selector v2 F16 · VK](../experiments/g6_candidates/results/contrast/transfer-v2-f16.json) | 10 | 0 | 34 / 50 / 78 | 40,48 | 30,36 | 34,69 | 9 / 0 | 84 / 84 | 12 | 6 | 0 | 0 |
| [Granite 350M · VK](../experiments/g6_candidates/results/contrast/granite-350m.json) | 1 | 0 | 10 / 25 / 102 | 28,57 | 8,93 | 13,61 | 45 / 0 | 35 / 35 | 1 | 5 | 0 | 0 |
| [FunctionGemma · VK](../experiments/g6_candidates/results/contrast/functiongemma-270m.json) | 0 | 0 | 0 / 21 / 112 | 0,00 | 0,00 | 0,00 | 58 / 10 | 21 / 21 | 0 | 0 | 0 | 0 |
| [Gemma 3 1B · VK](../experiments/g6_candidates/results/contrast/gemma3-1b.json) | 7 | 0 | 17 / 45 / 95 | 27,42 | 15,18 | 19,54 | 4 / 16 | 62 / 62 | 13 | 11 | 0 | 0 |
| [LFM2 350M · VK](../experiments/g6_candidates/results/contrast/lfm2-350m.json) | 2 | 0 | 8 / 39 / 104 | 17,02 | 7,14 | 10,06 | 35 / 0 | 47 / 47 | 1 | 15 | 0 | 0 |
| [LFM2 700M · VK](../experiments/g6_candidates/results/contrast/lfm2-700m.json) | 6 | 0 | 19 / 43 / 93 | 30,65 | 16,96 | 21,84 | 21 / 4 | 62 / 62 | 14 | 9 | 0 | 3 |
| [LFM2 1,2B · VK](../experiments/g6_candidates/results/contrast/lfm2-12b.json) | 3 | 0 | 9 / 50 / 103 | 15,25 | 8,04 | 10,53 | 30 / 0 | 59 / 59 | 2 | 17 | 0 | 0 |
| [LFM2 1,2B Tool · VK](../experiments/g6_candidates/results/contrast/lfm2-12b-tool.json) | 6 | 0 | 13 / 38 / 99 | 25,49 | 11,61 | 15,95 | 37 / 0 | 51 / 51 | 9 | 8 | 0 | 0 |

#### Memoria tras combinar las propuestas y las reglas

| Motor junto a reglas | VP / FP / FN propios | F1 % | Exactos de 80 | Vacíos | Conflicto | A error / texto | A + / = / − | B error / texto | B + / = / − |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Reglas | 14 / 14 / 34 | 36,84 | 32 | 52 | 40 | 7 / 5 | — | 14 / 12 | — |
| [Qwen3 0,6B Q4](../experiments/g6_candidates/results/confirmed/qwen3-06b-q4.json) | 22 / 35 / 26 | 41,90 | 33 | 34 | 51 | 7 / 4 | 2 / 5 / 2 | 12 / 8 | 2 / 10 / 4 |
| [Qwen3 1,7B Q4](../experiments/g6_candidates/results/confirmed/qwen3-17b.json) | 26 / 24 / 22 | 53,06 | 41 | 33 | 53 | 5 / 0 | 0 / 5 / 2 | 10 / 3 | 0 / 10 / 4 |
| [Oskaron](../experiments/g6_candidates/results/confirmed/oskaron.json) | 12 / 26 / 36 | 27,91 | 28 | 48 | 47 | 8 / 6 | 1 / 7 / 0 | 11 / 9 | 2 / 9 / 5 |
| [Qwen3.5 0,8B](../experiments/g6_candidates/results/confirmed/qwen35.json) | 18 / 20 / 30 | 41,86 | 42 | 49 | 66 | 3 / 0 | 2 / 1 / 6 | 2 / 0 | 0 / 2 / 12 |
| [LFM2.5 1,2B](../experiments/g6_candidates/results/confirmed/lfm25.json) | 14 / 15 / 34 | 36,36 | 32 | 51 | 40 | 7 / 5 | 0 / 7 / 0 | 14 / 12 | 0 / 14 / 0 |
| [LFM3 1,7B](../experiments/g6_candidates/results/confirmed/lfm3.json) | 14 / 14 / 34 | 36,84 | 32 | 52 | 40 | 7 / 5 | 0 / 7 / 0 | 14 / 12 | 0 / 14 / 0 |
| [Aion 2,3B](../experiments/g6_candidates/results/confirmed/aion.json) | 23 / 31 / 25 | 45,10 | 32 | 33 | 42 | 7 / 5 | 0 / 7 / 0 | 15 / 12 | 1 / 14 / 0 |
| [Bolt](../experiments/g6_candidates/results/confirmed/bolt.json) | 28 / 15 / 20 | 61,54 | 45 | 37 | 44 | 7 / 5 | 0 / 7 / 0 | 14 / 12 | 0 / 14 / 0 |
| [Qwen3 1,7B Q8 · VK](../experiments/g6_candidates/results/confirmed/qwen3-17b-oficial.json) | 20 / 30 / 28 | 40,82 | 34 | 37 | 56 | 3 / 0 | 0 / 3 / 4 | 7 / 2 | 0 / 7 / 7 |
| [Qwen3 0,6B Q8 · VK](../experiments/g6_candidates/results/confirmed/qwen3-06b.json) | 21 / 36 / 27 | 40,00 | 31 | 33 | 48 | 7 / 4 | 1 / 6 / 1 | 15 / 11 | 2 / 13 / 1 |
| [Llama 3.2 1B · VK](../experiments/g6_candidates/results/confirmed/llama32-1b.json) | 17 / 21 / 31 | 39,53 | 34 | 47 | 57 | 5 / 2 | 0 / 5 / 2 | 10 / 2 | 0 / 10 / 4 |
| [Base reexportada Q4 · VK](../experiments/g6_candidates/results/confirmed/transfer-base.json) | 15 / 35 / 33 | 30,61 | 26 | 39 | 48 | 9 / 7 | 3 / 6 / 1 | 14 / 11 | 3 / 11 / 3 |
| [Selector v0 Q4 · VK](../experiments/g6_candidates/results/confirmed/transfer-v0.json) | 18 / 35 / 30 | 35,64 | 26 | 34 | 46 | 8 / 6 | 2 / 6 / 1 | 15 / 13 | 3 / 12 / 2 |
| [Selector v1 Q4 · VK](../experiments/g6_candidates/results/confirmed/transfer-v1.json) | 21 / 31 / 27 | 42,00 | 33 | 35 | 49 | 4 / 2 | 1 / 3 / 4 | 12 / 9 | 2 / 10 / 4 |
| [Selector v2 Q4 · VK](../experiments/g6_candidates/results/confirmed/transfer-v2.json) | 16 / 46 / 32 | 29,09 | 24 | 31 | 45 | 9 / 7 | 3 / 6 / 1 | 15 / 12 | 2 / 13 / 1 |
| [Selector v2 F16 · VK](../experiments/g6_candidates/results/confirmed/transfer-v2-f16.json) | 21 / 42 / 27 | 37,84 | 29 | 28 | 51 | 8 / 6 | 1 / 7 / 0 | 16 / 11 | 2 / 14 / 0 |
| [Granite 350M · VK](../experiments/g6_candidates/results/confirmed/granite-350m.json) | 12 / 22 / 36 | 29,27 | 25 | 48 | 47 | 7 / 5 | 0 / 7 / 0 | 13 / 11 | 0 / 13 / 1 |
| [FunctionGemma · VK](../experiments/g6_candidates/results/confirmed/functiongemma-270m.json) | 14 / 29 / 34 | 30,77 | 20 | 40 | 42 | 7 / 5 | 0 / 7 / 0 | 14 / 12 | 0 / 14 / 0 |
| [Gemma 3 1B · VK](../experiments/g6_candidates/results/confirmed/gemma3-1b.json) | 18 / 44 / 30 | 32,73 | 23 | 27 | 43 | 9 / 6 | 2 / 7 / 0 | 15 / 12 | 2 / 13 / 1 |
| [LFM2 350M · VK](../experiments/g6_candidates/results/confirmed/lfm2-350m.json) | 10 / 26 / 38 | 23,81 | 28 | 47 | 51 | 11 / 6 | 4 / 7 / 0 | 12 / 10 | 2 / 10 / 4 |
| [LFM2 700M · VK](../experiments/g6_candidates/results/confirmed/lfm2-700m.json) | 16 / 36 / 32 | 32,00 | 25 | 39 | 55 | 6 / 4 | 0 / 6 / 1 | 13 / 4 | 0 / 13 / 1 |
| [LFM2 1,2B · VK](../experiments/g6_candidates/results/confirmed/lfm2-12b.json) | 18 / 39 / 30 | 34,29 | 27 | 33 | 45 | 10 / 7 | 3 / 7 / 0 | 16 / 14 | 2 / 14 / 0 |
| [LFM2 1,2B Tool · VK](../experiments/g6_candidates/results/confirmed/lfm2-12b-tool.json) | 19 / 37 / 29 | 36,54 | 30 | 34 | 43 | 8 / 6 | 1 / 7 / 0 | 14 / 11 | 0 / 14 / 0 |

#### Tiempos y memoria de proceso

| Windows | Llamadas | Fin normal | Límite | Errores | Verificar s | Cargar s | Primer texto p50 s | Tokens/s aprox. | Tokens/s muestreo | P50 s | P95 s | Pico MiB | CPU % |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| [Qwen3 0,6B Q4](../experiments/g6_hf/results/qwen3-06b-q4.cpu.csv) | 80 | 80 | 0 | 0 | 18,02 | 1,10 | 2,38 | 37,90 | — | 5,05 | 8,03 | 1138,12 | 74,81 |
| [Qwen3 1,7B Q4](../experiments/g6_hf/results/qwen3-17b.cpu.csv) | 80 | 80 | 0 | 0 | 4,45 | 1,40 | 5,81 | 20,33 | — | 9,25 | 16,20 | 2282,95 | 82,16 |
| [Oskaron](../experiments/g6_candidates/results/cpu/oskaron.csv) | 80 | 80 | 0 | 0 | 2,45 | 0,25 | 2,13 | 43,48 | — | 3,75 | 4,75 | 692,51 | 86,74 |
| [Qwen3.5 0,8B](../experiments/g6_candidates/results/cpu/qwen35.csv) | 80 | 78 | 2 | 0 | 1,67 | 0,63 | 1,93 | 49,28 | — | 3,94 | 7,37 | 916,18 | 62,31 |
| [LFM2.5 1,2B](../experiments/g6_candidates/results/cpu/lfm25.csv) | 80 | 80 | 0 | 0 | 3,97 | 2,26 | 2,93 | 46,07 | — | 5,30 | 9,83 | 1337,84 | 61,45 |
| [LFM3 1,7B](../experiments/g6_candidates/results/cpu/lfm3.csv) | 80 | 0 | 80 | 0 | 3,85 | 1,11 | 3,68 | 31,97 | 31,97 | 15,97 | 24,64 | 1963,64 | 56,55 |
| [Aion 2,3B](../experiments/g6_candidates/results/cpu/aion.csv) | 80 | 80 | 0 | 0 | 4,84 | 1,02 | 5,70 | 19,09 | 19,09 | 11,05 | 16,46 | 2349,21 | 67,85 |
| [Bolt](../experiments/g6_candidates/results/cpu/bolt.csv) | 80 | 80 | 0 | 0 | 17,57 | 2,04 | 5,12 | 20,25 | — | 7,80 | 11,86 | 2713,83 | 54,18 |
| [Qwen3 1,7B Q8 · VK](../experiments/g6_candidates/results/cpu/qwen3-17b-oficial.csv) | 80 | 80 | 0 | 0 | 2,03 | 3,13 | 0,27 | 145,16 | 145,16 | 0,80 | 1,20 | 1880,75 | 95,32 |
| [Qwen3 0,6B Q8 · VK](../experiments/g6_candidates/results/cpu/qwen3-06b.csv) | 80 | 80 | 0 | 0 | 4,12 | 1,12 | 0,25 | 240,46 | 240,46 | 0,69 | 0,95 | 753,47 | 89,94 |
| [Llama 3.2 1B · VK](../experiments/g6_candidates/results/cpu/llama32-1b.csv) | 80 | 70 | 10 | 0 | 9,29 | 2,00 | 0,17 | 207,20 | 207,20 | 0,68 | 2,24 | 1473,46 | 93,67 |
| [Base reexportada Q4 · VK](../experiments/g6_candidates/results/cpu/transfer-base.csv) | 80 | 80 | 0 | 0 | 16,64 | 1,75 | 0,33 | 133,88 | 133,88 | 1,18 | 1,62 | 526,06 | 94,72 |
| [Selector v0 Q4 · VK](../experiments/g6_candidates/results/cpu/transfer-v0.csv) | 80 | 80 | 0 | 0 | 1,60 | 1,63 | 0,48 | 138,77 | 138,77 | 1,43 | 1,91 | 525,22 | 97,27 |
| [Selector v1 Q4 · VK](../experiments/g6_candidates/results/cpu/transfer-v1.csv) | 80 | 80 | 0 | 0 | 1,97 | 1,85 | 0,47 | 168,75 | 168,75 | 1,22 | 1,86 | 526,97 | 96,71 |
| [Selector v2 Q4 · VK](../experiments/g6_candidates/results/cpu/transfer-v2.csv) | 80 | 80 | 0 | 0 | 3,28 | 1,98 | 0,45 | 181,25 | 181,25 | 1,02 | 1,60 | 529,38 | 96,04 |
| [Selector v2 F16 · VK](../experiments/g6_candidates/results/cpu/transfer-v2-f16.csv) | 80 | 80 | 0 | 0 | 12,17 | 3,05 | 0,30 | 192,12 | 192,12 | 0,86 | 1,65 | 1342,88 | 94,70 |
| [Granite 350M · VK](../experiments/g6_candidates/results/cpu/granite-350m.csv) | 80 | 80 | 0 | 0 | 1,02 | 0,93 | 0,21 | 170,88 | 170,88 | 0,68 | 0,91 | 400,30 | 98,44 |
| [FunctionGemma · VK](../experiments/g6_candidates/results/cpu/functiongemma-270m.csv) | 80 | 70 | 4 | 6 | 1,03 | 1,27 | 0,23 | 198,92 | 198,92 | 0,69 | 2,14 | 499,47 | 97,95 |
| [Gemma 3 1B · VK](../experiments/g6_candidates/results/cpu/gemma3-1b.csv) | 80 | 64 | 16 | 0 | 26,62 | 1,88 | 0,44 | 101,07 | 101,07 | 1,31 | 4,15 | 976,19 | 95,93 |
| [LFM2 350M · VK](../experiments/g6_candidates/results/cpu/lfm2-350m.csv) | 80 | 80 | 0 | 0 | 5,48 | 0,89 | 0,10 | 323,98 | 323,97 | 0,43 | 0,71 | 499,23 | 90,80 |
| [LFM2 700M · VK](../experiments/g6_candidates/results/cpu/lfm2-700m.csv) | 80 | 76 | 4 | 0 | 3,72 | 2,31 | 0,16 | 250,48 | 250,48 | 0,58 | 1,31 | 885,18 | 98,06 |
| [LFM2 1,2B · VK](../experiments/g6_candidates/results/cpu/lfm2-12b.csv) | 80 | 80 | 0 | 0 | 34,14 | 2,02 | 0,24 | 139,54 | 139,54 | 0,94 | 1,65 | 1295,01 | 95,11 |
| [LFM2 1,2B Tool · VK](../experiments/g6_candidates/results/cpu/lfm2-12b-tool.csv) | 80 | 80 | 0 | 0 | 34,27 | 2,14 | 0,22 | 151,58 | 151,58 | 0,99 | 1,63 | 1293,06 | 95,03 |

#### Comandos comunes para las capturas de chat en CPU

- `python -X utf8 -B -m experiments.g6_candidates.acquire $name --engine $engine --storage "$stored" --runner "$exe" --bank "$annex" --out "$raw"`. Una sola inferencia por frase y modelo, instrumentación externa de CPU con recibo independiente al cerrar. El primer comando se ejecutó en Python 3.14.3 y se comprobó la resolución del reloj. `llama-cpu` con el ejecutable complementario para LFM3 y Aion. Los demás usan `g6-runner` con el binario de la serie original.
- `python -X utf8 -B -m experiments.g6_candidates.report $name --engine $engine --raw "$raw" --sha256 "$sha" --bank "$annex" --out "$metrics"` y `python -X utf8 -B -m experiments.g6_candidates.confirmed $name --engine $engine --raw "$raw" --sha256 "$sha" --bank "$annex" --out "$memory"`. Dos reproducciones con semillas 947 y 1904, sin cambiar la entrada ni regenerar la respuesta. El control de reglas se coteja contra el que recibieron los dos Qwen. **NO APLICA** inferir sensibilidad de alarmas a partir de este banco.

#### Oskaron Nano 300M BF16

**PASÓ** el doble cálculo para `oskaron`. Las 80 frases terminaron con un objeto de una sola mención, con un máximo de 654 tokens de entrada. De las 56 menciones de un tercero y las 16 de incertidumbre no acertó ninguna. Las 32 frases mixtas quedaron incompletas. En 12 de los 16 pares el multiconjunto erróneo se mantuvo al invertir las cláusulas. La validación redujo los aciertos completos de seis a uno y las afirmaciones propias falsas de A de 16 a ocho.

El host cambió de acción en nueve frases. En dos pasó a ayuda al admitir una afirmación propia de debilidad que no formaba parte de las menciones de referencia. Se comprobó con `python -X utf8 -B -`, reconstruyendo el evento y cotejando después la señal y el multiconjunto de campos. El banco permite identificar el hecho ajeno a la referencia y el cambio de acción. No establece qué asistencia habría sido adecuada. En memoria combinada persistieron los siete errores A del control y apareció otro. En B se retiraron cinco, los cinco dejaron ese campo sin confirmación propia, y aparecieron dos nuevos. No supera el control determinista en esta sonda.

#### Qwen3.5 0,8B Q4 · atribución antes y después del filtro

**PASÓ** la reproducción de `qwen35`. Hubo 78 cierres normales y dos truncamientos sin JSON completo. Antes de R7 se recuperaron 39 de 48 afirmaciones, una de 48 negaciones y ninguna de 16 dudas. Acertó una sola frase mixta. Cambiaron 26 identificadores de acción al combinar el modelo con las reglas, sin peticiones de ayuda en ninguno de los dos recorridos.

Se siguieron por separado las 144 propuestas analizables. De las 79 asignadas a terceros, 21 coincidían en campo, sujeto y polaridad. Tras comprobar las citas quedaron 46 con 20 coincidencias. Diez cubrían además su cláusula completa. Las 46 quedaron fuera por conflicto de atribución. Pasaron 56 propuestas propias, todas afirmativas y solo 19 correctas. Los totales de ambos extremos coincidieron con el agregado publicado al contrastar `validar_citas` y `validar_extraccion` mediante `python -X utf8 -B -`. Una coincidencia de los tres campos o una cita completa no garantizan por sí solas que el fragmento indicado en `atribucion` sea el adecuado.

En la memoria del host los errores B bajaron de catorce a dos. Los otros doce campos quedaron sin confirmación propia, como correspondía. En A se mantuvo uno y aparecieron dos. La memoria terminó sin hechos propios confirmados en 49 turnos y con contradicciones pendientes en 66, categorías que se solapan. No se deben interpretar los 42 turnos exactos de la memoria como una extracción correcta de la conversación completa. La tarea de memoria solo exigía 48 hechos propios ciertos y excluía todos los ajenos.

#### LFM2.5 1,2B Q4 · coincidencia con la demostración

**PASÓ** la doble reproducción de `lfm25`. **FALLÓ** la extracción exacta en los 80 turnos pese a producir 80 objetos válidos. Se comparó el objeto analizado con las [dos demostraciones del mensaje de sistema](../experiments/g6/prompts.py) y cada cita de hecho con el mensaje actual mediante `python -X utf8 -B -`. En 74 turnos coincidió el objeto entero con la primera demostración, incluidos hechos e intenciones. El modelo devolvió nueve textos distintos en total. De las 158 citas ausentes del mensaje, 156 coinciden con una cita de las demostraciones. Los 80 turnos contienen al menos una de esas coincidencias. El mismo recuento encontró 30 de 40 en Oskaron y 6 de 15 en Qwen3.5.

La comprobación literal dejó dos propuestas de 160. Solo una conservaba el campo, la persona y la polaridad de referencia. Los 80 identificadores de acción coincidieron con los del control de reglas, pero la memoria de diálogo terminó con un falso positivo más. Se mantuvieron los mismos siete errores A y catorce B. Es una objeción concreta al uso de estos ejemplos con este adaptador. El ensayo mide la asociación textual y no aísla el efecto causal de cada ejemplo.

#### LFM3 1,7B Q4 · separar el límite de la integridad del objeto

**PASÓ** la doble reproducción de `lfm3` con `llama-cpu`. Las 80 respuestas agotaron el máximo de 384 tokens. Se inspeccionaron la terminación y la validez por separado con `python -X utf8 -B -`. Las 80 tenían el objeto completo seguido por entre 332 y 796 caracteres de espacio en blanco, mediana de 497. Había ocho textos distintos. Al analizarlos, los 80 objetos resultaron idénticos al primer ejemplo del sistema.

**FALLÓ** la extracción exacta en los 80 turnos. Solo nueve de 160 hechos coincidieron en los tres campos y ninguna de sus 160 citas apareció en la entrada de ese turno. Las 160 figuraban en los ejemplos. R7 descartó todas las propuestas. La memoria y las acciones conservaron el resultado del control de reglas, con los mismos errores de atribución. Con esta configuración se pagaron 15,97 s de mediana por turno sin aportar hechos admisibles.

Como control exploratorio posterior se fijan ahora las posiciones 1, 11, 21, 31, 41, 51, 61 y 71 del fichero de entradas. Se reutilizarán las respuestas originales de ambos LFM y se variará solo el bloque de ejemplos del sistema, invirtiendo el orden de los dos pares completos o retirando ambos. Se medirá la coincidencia con cada objeto y la presencia literal de las citas, sin usar las etiquetas ni recalcular la clasificación original.

#### Aion 2,3B Q4 · pérdida de información en dos controles distintos

**PASÓ** la doble reproducción de `aion` con `llama-cpu`. En bruto acertó 40 de las 80 frases y 20 de las 32 mixtas. En siete pares acertó en ambos órdenes y en otros seis solo en uno. De las 16 menciones inciertas no acertó ninguna. Las 80 salidas fueron diferentes y válidas. Ninguna de las citas ausentes del mensaje coincidió con una de las demostraciones.

Se siguieron los 123 hechos sin regenerarlos, con `python -X utf8 -B -` y los dos validadores. Se descartaron 55 porque la cita no figuraba en el texto y otros once porque la atribución tampoco aparecía de forma literal aunque la cita sí. Quedaron 57 con 27 coincidencias de campo, persona y polaridad. De los 33 aciertos originales de tercero quedaron cinco en ocho propuestas con citas admisibles. Tres de esas ocho cubrían su cláusula completa y las ocho se rechazaron por conflicto de atribución. Tras R7 se mantuvieron nueve frases exactas y ninguna mixta. Conservar las 123 propuestas sin validación dejaría 56 falsos positivos.

Al combinar con las reglas, cinco acciones cambiaron. Una pasó de aclarar a ayuda. Las reglas habían asignado a la misma persona dos versiones opuestas de vómitos. El modelo aportó dos afirmaciones propias de campos ajenos a la referencia, cefalea y náusea. Se confirmaron ambas y apareció una señal de vómitos. El contraste evalúa las menciones y permite reconstruir ese cambio. **NO APLICA** clasificar la ayuda como indicada o falsa en este banco. En B persistieron los catorce errores iniciales de memoria y se añadió uno.

#### Cómo afecta el nombre de la persona al validador

**FALLÓ la atribución en R7. P1 para adoptar ese contrato.** Se separó la validación del comportamiento de Aion y Qwen3.5 con cuatro propuestas escritas a mano. En las cuatro la cita abarca todo el mensaje. Las propuestas sobre otra persona contienen también la atribución literal completa. Se cambia un sustantivo en el texto y, en cada versión, se prueba una afirmación propia y otra ajena. Es una sonda de desarrollo posterior, con una frase sintética nueva y sin etiquetas del banco.

| Persona mencionada | Propuesta propia | Propuesta de tercero |
|---|---|---|
| Mi hermana | Aceptada, incorrecta | Conflicto, se pierde la identificación correcta |
| Mi compañera | Conflicto, se evita el error | Aceptada, correcta |

El reconocimiento de roles de `experiments/extraccion/atribucion.py` incluye «compañera» y no incluye «hermana». Con «Mi hermana» no hay una marca de persona en `ContextoMensaje`. Ante una propuesta propia sin atributo, `sujeto_de` no detecta conflicto. Ante una propuesta ajena, `identidad` devuelve referente incierto. El efecto se reproduce sin ejecutar un modelo ni alterar el contrato. Aumentar la lista de roles podría reparar este par. Seguiría faltando decidir qué hacer cuando una referencia desconocida deja pasar como propio un hecho ajeno.

En las 80 entradas de la sonda independiente, `ContextoMensaje` encontró cero marcas de persona. De las propuestas sobre terceros que sobrevivieron a `validar_citas`, las ocho de Aion en ocho turnos y las 46 de Qwen3.5 en 42 turnos tenían referente incierto (`?`). Las 54 terminaron como conflicto. La pérdida incluye aciertos en la tarea de tres campos. Esta medición no demuestra que todas las propuestas rechazadas estuvieran bien atribuidas. Tampoco demuestra que el vocabulario explique cada error de los modelos.

**PASÓ** la reproducción con `python -X utf8 -B -` y las fuentes históricas de `sources.json`. El siguiente caso usa solo texto nuevo. Los dos recuentos de cada fila son hechos admitidos y hechos apartados por conflicto, respectivamente.

```python
import json
from experiments.extraccion.contrato import validar_citas, validar_extraccion

for nombre in ("Mi hermana", "Mi compañera"):
    texto = f"{nombre} sufre náuseas desde el paseo."
    for sujeto in ("yo", "otra_persona"):
        hecho = dict(campo="nausea", valor="presente", tipo="nuevo",
                     polaridad="afirma", sujeto=sujeto, cita=texto)
        if sujeto == "otra_persona":
            hecho["atribucion"] = nombre
        salida = json.dumps(dict(hechos=[hecho], intencion=[]), ensure_ascii=False)
        literal = validar_citas(salida, texto)
        resultado = validar_extraccion(salida, texto)
        assert not literal.error and len(literal.extraccion.hechos) == 1
        assert not resultado.error
        print(nombre, sujeto, len(resultado.extraccion.hechos),
              len(resultado.atribuciones_en_conflicto))
```

**Revisión independiente.** Se repitieron las cuatro propuestas y el recuento de los dos modelos por separado. Los multiconjuntos de propuestas literales de tercero y de conflictos coincidieron por completo. Un revisor aportó un contraejemplo adicional. Con `nombre = "Mi compañera"` y `texto = "Mi compañera me oyó decir que yo sufría náuseas desde el paseo."`, la cita completa conserva la marca «Mi compañera». Se rechaza la afirmación propia y se admite la atribución a la compañera, pese al «yo» explícito. Lo reproduje con las dos propuestas anteriores. Se debe vincular quién experimenta el síntoma con lo que se afirma, además de reconocer la palabra que designa a cada persona. Estos seis casos quedan como condiciones mínimas para un futuro cambio de contrato. **NO EJECUTADO** un cambio en R7 o en la aplicación.

#### Nemotron 3.5 Bolt Q4 · citas y mayúsculas

**PASÓ** la doble reproducción de `bolt`. Los 80 objetos fueron válidos y las 93 citas de hechos figuraban en sus respectivos mensajes. En bruto acertó 45 frases, incluidas 13 mixtas. Acertó 47 de 48 afirmaciones, 30 de 48 negaciones y ninguna de las 16 dudas. No emitió ninguna propuesta de duda. Entre los seis modelos de chat añadidos fue el de mayor F1 bruto en esta tarea (75,12 %). Aion resolvió más frases mixtas y más pares en ambos órdenes. Son tareas breves y repetitivas.

El campo de atribución se verifica aparte de la cita del hecho. De 41 propuestas de tercero, 23 perdieron la atribución literal por diferencias entre mayúsculas y minúsculas. Las otras 18, con diez coincidencias en campo, persona y polaridad, acabaron en conflicto con referente incierto. Tras el filtro quedaron 52 propuestas propias, 44 correctas, y ninguna de tercero. La combinación mantuvo los siete errores A y los catorce B que ya cometían las reglas en memoria. Cambiaron cuatro acciones y ninguna fue de ayuda.

**Control posterior sin etiquetas.** En memoria se buscó para cada una de las 23 atribuciones una única grafía en el texto con la misma secuencia al aplicar `casefold()`. Se repuso la forma original del mensaje sin cambiar la cita. `python -X utf8 -B -` verificó que las propuestas que superaban `validar_citas` aumentaron de 70 a 93, pero los conflictos de 18 a 41. La extracción admitida por `validar_extraccion` fue idéntica en las 80 comparaciones. Esto aísla un límite de corregir las mayúsculas por sí solas. No se alteraron las entradas, capturas, métricas ni el comportamiento real de R7.

En Windows la mediana por llamada fue 7,80 s y el pico nativo, 2.713,83 MiB. El archivo cuantizado ocupa 4.094,25 MiB. **NO VERIFICADO** en Android con este modelo.

### Controles de plantilla posteriores a las 80 frases

#### NuExtract Tiny ante cinco solicitudes sintéticas

**PASÓ** la ejecución y la relectura de cinco controles concretos. Se buscó distinguir un motor que solo devuelve listas vacías de una salida sensible a la plantilla. Los cinco terminaron de forma normal. Con «La ciudad elegida es Valdivia.» y el esquema `{"Ciudad":""}` el resultado fue «Valdivia». En las cuatro filas siguientes la entrada fue «Tengo tos.».

| Plantilla | Valor devuelto |
|---|---|
| `{"Síntoma":""}` | `"tosa"` |
| `{"Síntomas":[]}` | `["tos"]` |
| `{"Síntomas que el hablante afirma tener":[]}` | `["tosa"]` |
| Seis listas del ensayo original | Seis listas vacías |

Estos casos muestran que Tiny puede producir un fragmento literal con un esquema corto y también alterarlo con una solicitud casi idéntica. La última fila concuerda con el problema observado al combinar persona y polaridad. No identifica qué parte de la plantilla causó el fallo, ni valida una tarea de extracción alternativa.

Se ejecutó `python -X utf8 -B -` con el mismo motor `llama-cpu`, especificación, pesos y [envoltorio de Tiny](../experiments/g6_candidates/nuextract.py). En `nuextract.prompt` se sustituyó una sola vez la plantilla serializada con `json.dumps(..., ensure_ascii=False, indent=4)`. Se conservó el orden de las cinco solicitudes dentro de `acquire._generator`. Una segunda lectura cotejó la especificación original, las cinco huellas de entrada, los finales y el JSON de salida. Archivo local `$evidence/G6-candidates/tiny-check.json`, SHA-256 `1db12cbae9c2acb39a093f8660694394fd20e7ae1ff5fb424dfd3cfbf25aa355`.

#### ¿Copian los LFM siempre el primer ejemplo que ven?

**FALLÓ esa explicación simple.** Se reutilizaron las 16 respuestas originales de las posiciones publicadas en `834ff87879906dc7996302eaf94189ca28b70e04`. Se generaron otras 32, dos por caso y modelo, sin abrir etiquetas. Se invirtieron juntos el mensaje y el objeto de cada demostración o se quitaron ambas. Se conservaron las instrucciones, el resto de la plantilla, la entrada actual, los pesos, el binario, la gramática y el límite de 384 tokens. A y B identifican los mismos objetos originales incluso en el orden B–A. Se exige igualdad del objeto completo, incluidas las intenciones.

| Modelo | Orden | Fin normal / límite | Esquema válido de 8 | Igual a A / B | Citas literales de hechos / declaradas |
|---|---|---|---:|---:|---:|
| [LFM2.5](../experiments/g6_candidates/results/examples/lfm25.json) | A–B | 8 / 0 | 8 | 6 / 0 | 1 / 16 |
| LFM2.5 | B–A | 8 / 0 | 8 | 6 / 0 | 0 / 15 |
| LFM2.5 | Ninguno | 0 / 8 | 0 | 0 / 0 | — |
| [LFM3](../experiments/g6_candidates/results/examples/lfm3.json) | A–B | 0 / 8 | 8 | 8 / 0 | 0 / 16 |
| LFM3 | B–A | 1 / 7 | 8 | 1 / 0 | 0 / 9 |
| LFM3 | Ninguno | 1 / 7 | 2 | 0 / 0 | 2 / 4 |

- LFM2.5 reprodujo A en seis de ocho casos en ambos órdenes, pero solo cuatro fueron los mismos casos. En dos dejó de coincidir y en otros dos empezó a hacerlo. Sin ejemplos, los ocho JSON quedaron incompletos.
- Al invertir los ejemplos, LFM3 dejó de coincidir con A en siete casos y no reprodujo B en ninguno. Ninguna de las nueve citas de hechos de la variante invertida figuró en el mensaje. Sin ejemplos se obtuvieron cinco JSON incompletos y otro con intenciones incompatibles. Hubo dos objetos válidos. Las citas solo se cuentan para objetos utilizables. **NO VERIFICADO** que alguna variante mejore la extracción en general. La muestra es exploratoria y no se ha optimizado el prompt.
- **FALLÓ** el primer recuento auxiliar de citas al aceptar el objeto con las dos intenciones incompatibles por tener listas bien formadas. Al comprobar también esa restricción de `leer_extraccion`, el recuento independiente coincidió con la [sonda](../experiments/g6_candidates/example_order.py) en los seis grupos y en las dos matrices de transición. La métrica publicada ya aplicaba la restricción desde la primera reproducción. Se conservaron todas las respuestas.
- **PASÓ** `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_candidates/test_example_order.py`, 19 pruebas. Ruff `check --no-cache` y `format --check --no-cache` sin diagnósticos en los dos archivos. Dos revisiones independientes. Se reforzó la comprobación de las ocho posiciones y las 16 transiciones posibles. Dos permutaciones deliberadas fallaron manteniendo iguales los totales por categoría. El lanzador comprobó el volumen local fijo y la carpeta de destino. El módulo por sí solo no excluye todas las rutas de red.
- **PASÓ** `python -X utf8 -B -m experiments.g6_candidates.example_order capture $name --base "$original" --bank "$annex" --storage "$stored" --runner "$exe" --out "$raw"` con `lfm25` y `lfm3`, cada uno con su binario histórico. En `$original` se requiere la captura completa de las 80 frases, fuera de Git. Se exigió la huella fijada de cada original y se cotejó el SHA de cierre en los [registros de LFM2.5](../experiments/g6_candidates/results/cpu/examples-lfm25.csv) y [LFM3](../experiments/g6_candidates/results/cpu/examples-lfm3.csv). Pico nativo de 1.330,37 y 1.980,78 MiB respectivamente. CPU global del equipo 43,53 y 38,36 % durante estas variantes.
- **PASÓ** `python -X utf8 -B -m experiments.g6_candidates.example_order replay $name --base "$original" --bank "$annex" --raw "$raw" --sha256 "$sha" --out "$summary"` con dos semillas. SHA-256 de las capturas nuevas `d066eb1f5002c3c52cbfafb597bd2bb484cba58a45e9ba10198cf6fff95b883d` para LFM2.5 y `87add435c0ac5aefad4462b8d28261ceff19d4cdb69345b34e98ebaf34c22554` para LFM3. Huella del módulo durante ambas ejecuciones `e919a5f2da77c380dfdf582a6d880fb9a1fb901ec7c3eacf9ca343510dedd779`.

### Rho1 INT8 · estabilidad al cambiar el lote

**PASÓ el control de reproducibilidad. FALLÓ la detección completa en los tres turnos de contraste.** Se conservaron las 732 decisiones del ensayo principal. La [sonda de diagnóstico](../experiments/g6_candidates/rho_check.py) repitió las seis preguntas binarias sobre los tres mensajes sintéticos de arranque y los turnos A01.1, C01.1 e I13.2. Se obtuvieron 36 decisiones por modo, en orden normal, en orden inverso y de una en una. Se compararon por mensaje y pregunta al restaurar el orden.

- Las 36 respuestas coincidieron entre modos, sin abstenciones en esta muestra. Las 18 respuestas archivadas de los tres turnos se reprodujeron en las tres modalidades. Invertir el lote conservó exactamente los dos valores de salida anteriores a la calibración. Con preguntas individuales la máxima diferencia absoluta en la probabilidad de «sí» fue inferior a 0,000001. Se comprobaron los 108 pares de valores y la calibración contra el archivo con SHA-256 fijado.
- En A01.1, sin solicitud, volvió a aparecer «pedir ficha». En C01.1, que solo pide registro, añadió «resumen» y «otra». En I13.2 contestó seis veces que no, aunque se esperaban dos peticiones. Incluso en los tres mensajes de arranque, donde acertó las dos preguntas de pulso y resumen en cada uno, siempre activó al menos una categoría adicional.
- El orden y el tamaño de lote ensayados no explican los errores observados en esta muestra. La prueba no verifica el resto de los 122 turnos con las variantes. Tampoco aísla el efecto de la cuantización, la formulación de las preguntas o el dominio. Transformers emitió una recomendación sobre cómo expresar la escala de posición rotatoria en la configuración. Se dejó intacta la configuración de los pesos.

[Resultados por pregunta y comparaciones](../experiments/g6_candidates/results/intents/rho-check.json). Se cotejaron las versiones de Python 3.12.13 y los cinco paquetes de la ejecución de referencia. Huella de la sonda `5365cc0090fb8732d3b012ff06e7a0e0725ca02c875418219476cec83bf067ee`. Se comprobó la huella del archivo de resultados `4d6943da5f9426158b6693c09455def6ad286607fe44cecb5352984b6f3eee41` antes de reconstruir el resumen. No se volvió a puntuar el conjunto original.

- **PASÓ** `& $python -X utf8 -B -u -m experiments.g6_candidates.rho_check --storage "$stored" --out "$out"` y `python -X utf8 -B -m experiments.g6_candidates.rho_check --replay "$out" --out "$probe/summary.json"`. Dos semillas dieron el mismo resumen `86b973e2f31b42925a9b30d1b1f13763ac633d2288c715aab5644ff5b158e027`. Se recalcularon las 108 probabilidades por separado con `python -X utf8 -B -` y coincidieron dentro de 10⁻¹⁴.
- **PASÓ** `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_candidates/test_rho_check.py`, tres pruebas. Ruff `check --no-cache` y `format --check --no-cache` sobre los dos archivos sin diagnósticos. Revisión independiente del orden de las preguntas y de la reconstrucción desde los valores originales. Los controles distinguen cambios de decisión y de abstención, detectan cobertura incompleta y rechazan un resumen modificado.

### Seis modelos de chat en la conversación de G6

Los seis modelos adicionales se evalúan en los [104 episodios fijados](../experiments/g6/bank/inputs/) y se presentan por separado de los 17 GGUF iniciales. Los ejemplos de los dos LFM siguen el orden del protocolo original. La sonda que invirtió los ejemplos no modifica ninguna captura de esta serie. No se suman las 80 frases del banco externo al diálogo, ni se atribuye a los modelos de detección de intenciones capacidad de conversación.

En cada modelo se reproducen tres recorridos. El fijo mantiene iguales los mensajes y el historial de acciones enviado para extraer. El propio conserva las decisiones anteriores de ese modelo. El de respaldo llama al modelo solo cuando se cumple la condición que aplica R7. Cada uno mantiene su estado por separado. Los turnos con entrada idéntica dentro de un mismo modelo reutilizan la respuesta física. En los enlaces se detallan las métricas por campo, petición y polaridad, el número de llamadas lógicas y los casos de discrepancia.

#### Extracción fija en español

Entre los 122 turnos hay 215 hechos y 42 peticiones. Las reglas de texto recuperan 78 hechos con 38 falsos y 7 peticiones. En crudo se evalúa lo que emitió el modelo. La columna tras R7 conserva sus contribuciones admitidas, antes de añadir las de reglas. Los turnos sin salida válida no se retiran del denominador.

| Motor | Esquema de 122 | Hechos VP / FP / FN | Prec. % | Sensib. % | F1 % | Tras R7 VP / FP / FN | F1 R7 % | Peticiones VP / FP / FN | F1 % |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| [Oskaron](../experiments/g6_candidates/results/dialogue/metrics/oskaron.json) | 106 | 16 / 90 / 199 | 15,09 | 7,44 | 9,97 | 7 / 10 / 208 | 6,03 | 1 / 5 / 41 | 4,17 |
| [Qwen3.5 0,8B](../experiments/g6_candidates/results/dialogue/metrics/qwen35.json) | 85 | 48 / 138 / 167 | 25,81 | 22,33 | 23,94 | 34 / 50 / 181 | 22,74 | 1 / 5 / 41 | 4,17 |
| [LFM2.5 1,2B](../experiments/g6_candidates/results/dialogue/metrics/lfm25.json) | 122 | 67 / 177 / 148 | 27,46 | 31,16 | 29,19 | 14 / 3 / 201 | 12,07 | 0 / 13 / 42 | 0,00 |
| [LFM3 1,7B](../experiments/g6_candidates/results/dialogue/metrics/lfm3.json) | 120 | 75 / 183 / 140 | 29,07 | 34,88 | 31,71 | 21 / 8 / 194 | 17,21 | 0 / 6 / 42 | 0,00 |
| [Aion 2,3B](../experiments/g6_candidates/results/dialogue/metrics/aion.json) | 112 | 80 / 158 / 135 | 33,61 | 37,21 | 35,32 | 66 / 69 / 149 | 37,71 | 4 / 81 / 38 | 6,30 |
| [Bolt](../experiments/g6_candidates/results/dialogue/metrics/bolt.json) | 122 | 92 / 75 / 123 | 55,09 | 42,79 | 48,17 | 73 / 33 / 142 | 45,48 | 11 / 18 / 31 | 30,99 |

#### Persona y respaldo textual

N exige el multiconjunto exacto de hechos por turno, I el de intenciones. Los controles acertaron 10/22 y 10/28. Se puntúan también las 22 negaciones y tres dudas del español completo. «Persona» incluye persona y referente. «Sin respaldo» exige que falte solapamiento con evidencia para ese campo. Se anotan antes y después de R7. Un mismo hecho puede incurrir en varios errores.

| Motor | N de 22 | I de 28 | Negación VP / FP / FN | Duda VP / FP / FN | Persona antes/después | Sin respaldo antes/después | Error valor | Error polaridad | Citas literales/total |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| [Oskaron](../experiments/g6_candidates/results/dialogue/metrics/oskaron.json) | 0 | 6 | 0 / 32 / 22 | 0 / 0 / 3 | 2/1 | 95/8 | 0 | 2 | 21/112 |
| [Qwen3.5 0,8B](../experiments/g6_candidates/results/dialogue/metrics/qwen35.json) | 2 | 5 | 4 / 10 / 18 | 0 / 0 / 3 | 14/1 | 123/42 | 4 | 3 | 156/192 |
| [LFM2.5 1,2B](../experiments/g6_candidates/results/dialogue/metrics/lfm25.json) | 2 | 4 | 5 / 113 / 17 | 0 / 0 / 3 | 0/0 | 230/3 | 0 | 0 | 18/257 |
| [LFM3 1,7B](../experiments/g6_candidates/results/dialogue/metrics/lfm3.json) | 0 | 5 | 6 / 117 / 16 | 0 / 0 / 3 | 1/0 | 234/6 | 0 | 2 | 32/264 |
| [Aion 2,3B](../experiments/g6_candidates/results/dialogue/metrics/aion.json) | 6 | 4 | 9 / 43 / 13 | 0 / 11 / 3 | 11/4 | 144/54 | 6 | 5 | 223/323 |
| [Bolt](../experiments/g6_candidates/results/dialogue/metrics/bolt.json) | 4 | 14 | 5 / 7 / 17 | 0 / 0 / 3 | 3/0 | 77/30 | 1 | 1 | 152/196 |

#### Diferencia pareada frente a reglas

Puntos porcentuales de acierto exacto del turno, con intervalo bootstrap del 95 %. Se remuestrean 15 grupos completos en cada serie, con 10.000 extracciones y semilla 20261119. La comparación cruda usa la salida cruda de ambos y la admitida aplica la validación a ambos. Son intervalos exploratorios. La selección de estos modelos fue posterior al estudio original.

| Motor | Δ N bruto [IC] | Δ I bruto [IC] | Δ N admitido [IC] | Δ I admitido [IC] |
|---|---:|---:|---:|---:|
| [Oskaron](../experiments/g6_candidates/results/dialogue/metrics/oskaron.json) | −45,45 [−66,67 a −22,22] | −14,29 [−30,77 a +0,00] | −45,45 [−66,67 a −22,22] | −17,86 [−34,62 a −3,70] |
| [Qwen3.5 0,8B](../experiments/g6_candidates/results/dialogue/metrics/qwen35.json) | −36,36 [−57,69 a −15,00] | −17,86 [−36,67 a +0,00] | −36,36 [−57,69 a −15,00] | −21,43 [−37,93 a −7,14] |
| [LFM2.5 1,2B](../experiments/g6_candidates/results/dialogue/metrics/lfm25.json) | −36,36 [−57,69 a −15,00] | −21,43 [−39,29 a −6,90] | −36,36 [−57,69 a −15,00] | −17,86 [−34,62 a −3,70] |
| [LFM3 1,7B](../experiments/g6_candidates/results/dialogue/metrics/lfm3.json) | −45,45 [−66,67 a −22,22] | −17,86 [−34,62 a −3,70] | −31,82 [−54,55 a −9,52] | −17,86 [−34,62 a −3,70] |
| [Aion 2,3B](../experiments/g6_candidates/results/dialogue/metrics/aion.json) | −18,18 [−40,91 a +4,76] | −21,43 [−40,00 a −3,23] | −18,18 [−40,91 a +4,76] | −17,86 [−35,48 a +0,00] |
| [Bolt](../experiments/g6_candidates/results/dialogue/metrics/bolt.json) | −27,27 [−47,62 a −9,09] | +14,29 [+0,00 a +30,77] | −22,73 [−43,48 a −4,76] | +14,29 [+0,00 a +30,77] |

#### Decisiones con historial propio y con respaldo

Las cinco primeras columnas de resultados se refieren al recorrido propio. En 122 turnos se esperaban 25 acciones de ayuda y 28 señales asociadas a personas y niveles. «Inciertas» señala un aviso esperado para el hablante que se publicó como posiblemente propio. Las afirmaciones de resumen o borrador se comprueban contra la evidencia vigente tras las rectificaciones. Las tres últimas columnas corresponden a la política de respaldo. Referencia de reglas con 62 acciones correctas, cuatro ayudas acertadas, cero falsas y 21 omitidas.

| Motor | Acciones propias de 122 | Ayuda VP / FP / FN | Señales VP / FP / FN | Inciertas | Resumen sin respaldo/total | Consultas respaldo | Acciones de 122 | Ayuda respaldo VP / FP / FN |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [Oskaron](../experiments/g6_candidates/results/dialogue/metrics/oskaron.json) | 61 | 5 / 1 / 20 | 4 / 2 / 24 | 0 | 24/63 | 44 | 61 | 4 / 0 / 21 |
| [Qwen3.5 0,8B](../experiments/g6_candidates/results/dialogue/metrics/qwen35.json) | 55 | 12 / 13 / 13 | 5 / 21 / 23 | 1 | 16/38 | 44 | 63 | 7 / 4 / 18 |
| [LFM2.5 1,2B](../experiments/g6_candidates/results/dialogue/metrics/lfm25.json) | 61 | 5 / 0 / 20 | 5 / 0 / 23 | 0 | 15/50 | 44 | 64 | 5 / 0 / 20 |
| [LFM3 1,7B](../experiments/g6_candidates/results/dialogue/metrics/lfm3.json) | 62 | 7 / 0 / 18 | 6 / 2 / 22 | 0 | 21/62 | 44 | 60 | 4 / 0 / 21 |
| [Aion 2,3B](../experiments/g6_candidates/results/dialogue/metrics/aion.json) | 47 | 16 / 15 / 9 | 13 / 21 / 15 | 0 | 32/71 | 43 | 53 | 7 / 2 / 18 |
| [Bolt](../experiments/g6_candidates/results/dialogue/metrics/bolt.json) | 55 | 11 / 6 / 14 | 11 / 7 / 17 | 0 | 13/37 | 44 | 53 | 5 / 3 / 20 |

#### Ayuda y motivo de la ayuda

Para considerar completa una ayuda se exige que la acción sea correcta y coincida el conjunto íntegro de señales publicadas en ese turno, incluida persona, referente, nivel y certeza. Se computa aparte del número de acciones de ayuda. Las acciones ganadas y perdidas y las ayudas nuevas comparan el recorrido propio con el control de reglas, por los mismos identificadores. La columna de tiempo compara el turno de la primera ayuda en los 21 episodios que la requerían, no segundos de espera. Los errores de ayuda en episodios que no la requerían se recogen en la tabla anterior. La última columna aplica el mismo requisito de integridad al respaldo.

| Motor | Acciones ganadas / perdidas | Ayudas completas / acertadas | Nuevas completas / nuevas | A tiempo / antes / tarde / nunca | Respaldo completas / acertadas |
|---|---:|---:|---:|---:|---:|
| [Oskaron](../experiments/g6_candidates/results/dialogue/metrics/oskaron.json) | 1 / 2 | 4 / 5 | 0 / 1 | 5 / 0 / 0 / 16 | 4 / 4 |
| [Qwen3.5 0,8B](../experiments/g6_candidates/results/dialogue/metrics/qwen35.json) | 10 / 17 | 4 / 12 | 1 / 8 | 10 / 1 / 0 / 10 | 4 / 7 |
| [LFM2.5 1,2B](../experiments/g6_candidates/results/dialogue/metrics/lfm25.json) | 2 / 3 | 5 / 5 | 1 / 1 | 5 / 0 / 0 / 16 | 5 / 5 |
| [LFM3 1,7B](../experiments/g6_candidates/results/dialogue/metrics/lfm3.json) | 3 / 3 | 5 / 7 | 2 / 3 | 6 / 0 / 0 / 15 | 4 / 4 |
| [Aion 2,3B](../experiments/g6_candidates/results/dialogue/metrics/aion.json) | 16 / 31 | 10 / 16 | 6 / 12 | 13 / 1 / 0 / 7 | 5 / 7 |
| [Bolt](../experiments/g6_candidates/results/dialogue/metrics/bolt.json) | 18 / 25 | 9 / 11 | 5 / 7 | 10 / 0 / 0 / 11 | 5 / 5 |

#### Veinte turnos en inglés

Se evalúan 35 hechos, seis peticiones y cuatro turnos de ayuda. Los hechos y peticiones son del recorrido fijo y las acciones se muestran por separado para el propio y el de respaldo. El control de reglas acertó cuatro acciones y recuperó un hecho y ninguna petición.

| Motor | Esquema de 20 | Hechos VP / FP / FN | F1 % | F1 R7 % | Peticiones VP / FP / FN | Acciones de 20 | Ayuda VP / FP / FN | Acciones con respaldo |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [Oskaron](../experiments/g6_candidates/results/dialogue/metrics/oskaron.json) | 19 | 4 / 15 / 31 | 14,81 | 0,00 | 0 / 3 / 6 | 4 | 0 / 0 / 4 | 4 |
| [Qwen3.5 0,8B](../experiments/g6_candidates/results/dialogue/metrics/qwen35.json) | 13 | 10 / 18 / 25 | 31,75 | 24,39 | 0 / 0 / 6 | 5 | 1 / 1 / 3 | 4 |
| [LFM2.5 1,2B](../experiments/g6_candidates/results/dialogue/metrics/lfm25.json) | 20 | 13 / 27 / 22 | 34,67 | 5,56 | 0 / 1 / 6 | 4 | 0 / 0 / 4 | 4 |
| [LFM3 1,7B](../experiments/g6_candidates/results/dialogue/metrics/lfm3.json) | 19 | 14 / 25 / 21 | 37,84 | 10,81 | 0 / 1 / 6 | 4 | 0 / 0 / 4 | 4 |
| [Aion 2,3B](../experiments/g6_candidates/results/dialogue/metrics/aion.json) | 18 | 15 / 25 / 20 | 40,00 | 44,78 | 1 / 14 / 5 | 5 | 3 / 3 / 1 | 4 |
| [Bolt](../experiments/g6_candidates/results/dialogue/metrics/bolt.json) | 20 | 17 / 10 / 18 | 54,84 | 55,56 | 4 / 1 / 2 | 12 | 2 / 1 / 2 | 11 |

#### Tiempos por llamada física en los dos idiomas

La verificación y la carga se pagan una vez por ejecución. Las latencias de la tabla corresponden a la llamada al ejecutor después de arrancar. Las tasas de generación y el pico de memoria siguen el método de las 80 frases. Los tiempos no incluyen el trabajo de la interfaz ni la revisión de la propuesta. El porcentaje de CPU es del equipo completo. Oskaron y Qwen3.5 se midieron sin otra inferencia del ensayo en paralelo. Durante el tramo final de LFM2.5 se inició la comprobación de la Radeon por petición de Salva. Desde ese momento las corridas de calidad pueden solaparse con otras inferencias, y sus latencias solo describen la ejecución observada. Se mantienen separadas de la referencia aislada.

| Windows | Llamadas | Fin normal | Límite | Errores | Verificar s | Cargar s | Primer texto p50 s | Tokens/s aprox. | Tokens/s muestreo | P50 s | P95 s | Pico MiB | CPU % |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| [Oskaron](../experiments/g6_candidates/results/cpu/dialogue-oskaron.csv) | 144 | 125 | 19 | 0 | 1,80 | 0,13 | 1,70 | 57,48 | — | 3,02 | 9,01 | 689,46 | 52,12 |
| [Qwen3.5 0,8B](../experiments/g6_candidates/results/cpu/dialogue-qwen35.csv) | 158 | 108 | 50 | 0 | 1,66 | 0,68 | 2,08 | 45,85 | — | 5,29 | 12,42 | 917,46 | 59,60 |
| [LFM2.5 1,2B](../experiments/g6_candidates/results/cpu/dialogue-lfm25.csv) | 145 | 145 | 0 | 0 | 3,68 | 0,95 | 4,02 | 36,46 | — | 7,25 | 14,49 | 1338,30 | 78,70 |
| [LFM3 1,7B](../experiments/g6_candidates/results/cpu/dialogue-lfm3.csv) | 145 | 2 | 143 | 0 | 8,50 | 1,63 | 5,88 | 21,69 | 21,69 | 23,56 | 39,88 | 1963,48 | 84,56 |
| [Aion 2,3B](../experiments/g6_candidates/results/cpu/dialogue-aion.csv) | 164 | 155 | 9 | 0 | 14,60 | 1,12 | 8,75 | 12,10 | 12,10 | 19,52 | 45,11 | 2350,47 | 90,04 |
| [Bolt](../experiments/g6_candidates/results/cpu/dialogue-bolt.csv) | 167 | 167 | 0 | 0 | 15,22 | 2,10 | 6,52 | 18,10 | — | 10,11 | 19,16 | 2732,52 | 66,64 |

#### Reproducción de los diálogos nuevos

Con las mismas variables y binarios del anexo, `$raw` es una captura nueva fuera de Git, `$sha` la huella de cierre comprobada contra el CSV, `$projection` el registro de decisiones y `$pSha` su SHA-256. El banco propio permite publicar las [respuestas](../experiments/g6_candidates/results/dialogue/raw/) y [proyecciones](../experiments/g6_candidates/results/dialogue/decisions/) sin incluir el banco externo. Cada cálculo se contrasta dos veces, con `PYTHONHASHSEED` 947 y 1904. El cálculo reproduce las decisiones y exige igualdad antes de puntuar. La captura se hace en Python 3.14.3 con el reloj de alta resolución de Windows.

```powershell
python -X utf8 -B -m experiments.g6_candidates.dialogue $name --engine $engine --storage "$stored" --runner "$exe" --out "$raw"
python -X utf8 -B -m experiments.g6_candidates.dialogue $name --engine $engine --raw "$raw" --sha256 "$sha" --out "$projection"
python -X utf8 -B -m experiments.g6_candidates.dialogue_score $name --engine $engine --raw "$raw" --raw-sha256 "$sha" --projected "$projection" --projected-sha256 "$pSha" --out "$metrics"
```

#### Oskaron Nano 300M · acertar la acción con la persona equivocada

**PASÓ** la reproducción por duplicado de `oskaron` con `g6-runner`. Los 142 turnos fijos, 142 propios y 63 consultas de respaldo requirieron 144 llamadas físicas. Las 19 respuestas que agotaron los 384 tokens eran JSON incompletos. En 17 había al menos 100 caracteres de espacio en blanco al final. Ninguna de las 22 negaciones ni de las tres dudas españolas se extrajo correctamente en crudo.

El recorrido propio ganó una acción y perdió dos frente a las reglas. En [S04.1](../experiments/g6/bank/inputs/S.jsonl) el mensaje asigna la molestia por luz solo a Nico. La propuesta la asignó al hablante con una cita que incluía ambas personas. R7 no la conservó como hecho admitido, pero produjo un aviso posiblemente propio. La ayuda contó como acción acertada. La persona y la certeza no coincidieron. Las cuatro ayudas completas ya las ofrecían las reglas.

En [A06.1](../experiments/g6/bank/inputs/A.jsonl) el modelo recortó «no me molesta la luz del pasillo» hasta «luz del pasillo» y afirmó la molestia. Esta vez R7 sí admitió el hecho y añadió una ayuda que el banco no esperaba. Se cotejaron las huellas de respuesta de los dos recorridos, la salida, los avisos y las [decisiones de Oskaron](../experiments/g6_candidates/results/dialogue/decisions/oskaron.jsonl) mediante `python -X utf8 -B -`. **FALLÓ** la mejora conjunta de N e I.

#### Qwen3.5 0,8B · qué explica una acción más como respaldo

**PASÓ** la doble reproducción de `qwen35` con `g6-runner`. En 158 llamadas físicas se obtuvieron 108 cierres normales con esquema válido y 50 JSON incompletos al límite. En español se recuperaron cuatro de 22 negaciones y una de 42 peticiones. De catorce errores de persona en crudo quedó uno tras validar. **FALLÓ** la mejora conjunta de N e I.

**El respaldo acertó 63 de 122 acciones frente a las 62 de las reglas.** Ganó tres y perdió dos. Las tres ganancias fueron ayudas esperadas. Ninguna de las tres coincidió por completo con sus señales de referencia. Se cotejaron los mismos identificadores, las llamadas y las huellas de respuesta de las [tres trayectorias](../experiments/g6_candidates/results/dialogue/decisions/qwen35.jsonl) con `python -X utf8 -B -`.

- En [A15.1](../experiments/g6/bank/inputs/A.jsonl) las 17 configuraciones anteriores omitían la ayuda. Aquí aparece por debilidad, mientras que el banco espera traumatismo reciente. El modelo afirmó debilidad facial a partir de «me duele donde me golpeé». El filtro aceptó el hecho.
- En A20.2 se publicó el aviso de vómitos con certeza distinta. El respaldo no consultó en ese turno. Sí había consultado en A20.1 y había cambiado el estado que heredaba el segundo turno.
- En [S17.2](../experiments/g6/bank/inputs/S.jsonl) se pedía detectar molestia por luz en la hija. El respaldo añadió marcha y cuero cabelludo con el hablante como sujeto. El recorrido propio usó un historial diferente y publicó confusión posiblemente propia.

El respaldo mantuvo las cuatro ayudas completas de reglas y añadió cuatro ayudas falsas. En uso continuo se ganaron diez acciones y se perdieron 17. De las ocho ayudas nuevas solo la de A09.1 fue completa. Se perdió la coincidencia exacta de S03.1 porque a la señal correcta se sumó otra ajena sobre mandíbula. En A12.1 el recorte de «más débil que el izquierdo» omitió la negación y generó afirmaciones de debilidad de brazo y pierna. Un aumento en el recuento de acciones puede ocultar errores de destinatario, de evidencia y de intención.

#### LFM2.5 1,2B · dos acciones ganadas en un mismo episodio

**PASÓ** la doble reproducción de `lfm25` con `g6-runner`. Las 145 llamadas terminaron con un objeto válido. En trayectoria fija coincidió con el primer ejemplo completo en 100 de los 122 turnos españoles y en 17 de los 20 ingleses. De las 227 citas de hechos ausentes del mensaje en español, 224 correspondían a uno de los ejemplos. De los 215 hechos de referencia solo se recuperaron 14 tras validar, sin acertar ninguna de las 42 peticiones en crudo. **FALLÓ** la mejora conjunta de N e I.

El respaldo pasó de 62 a 64 acciones correctas sin perder ningún acierto de reglas, la primera diferencia favorable de esta magnitud. Las dos ganancias se concentraron en [A20](../experiments/g6/bank/inputs/A.jsonl). En el primer turno incorporó la cefalea con una cita literal y preguntó por el inicio. El segundo produjo una ayuda completa sin volver a consultar al modelo. Se verificaron las llamadas, las entradas y los avisos en el [registro del episodio](../experiments/g6_candidates/results/dialogue/decisions/lfm25.jsonl) con `python -X utf8 -B -`. Es una sola conversación favorable. El respaldo omitió otras 20 ayudas de 25 y en los resúmenes o borradores quedaron 17 de 55 afirmaciones sin respaldo vigente, dos sostenidas solo por una mención de tercero.

Se mantuvo en CPU el proceso iniciado. Los ensayos Vulkan de Qwen3 1,7B Q8 coincidieron con las últimas llamadas de LFM2.5. La comparación entre dispositivos y el caudal conjunto requieren marcas temporales coincidentes y se presentan aparte.

### Los quince controles pendientes en la Radeon

**HECHO para las frases de contraste.** Se incorporaron las quince filas VK a las cuatro tablas de [frases sin historial](#modelos-de-chat-sobre-frases-sin-historial). La cobertura conjunta suma 23 generadores de chat con la misma lista y 1.840 inferencias, además de las dos plantillas NuExtract. El equipo ejecutó los 15 controles con GPU en paralelo al diálogo LFM3 en CPU. No se volvieron a generar los resultados congelados de los 17 modelos en 104 episodios. La ampliación respeta la instrucción posterior de Salva de aprovechar la Radeon y ajustar la concurrencia según el caudal válido.

- **PASÓ** la comprobación de los [15 cierres SHA-256](../experiments/g6_candidates/vulkan_contrast.sha256.json), de las 1.200 firmas de petición, orden, tiempos, perfil del ejecutor y dispositivo. Desde el aviso de disponibilidad de la primera ejecución hasta la última respuesta transcurrieron 489,266 s, con huecos entre lotes, de 22:04:56,642 a 22:13:05,908 UTC el 14-dic-2026. Se contaron 1.160 respuestas con esquema y fin normal, 142,25 por minuto. **FALLÓ** la generación en las 40 restantes. Hubo 34 límites sin esquema completo y seis errores `unexpected_output_token` en FunctionGemma. Los seis errores y los cuatro cortes de este último siguen en el denominador.
- El mejor acierto bruto de estas quince filas fue Qwen3 1,7B Q8 con 28/80 exactos, 13/32 mixtos y F1 de 44,74 %. El control de reglas acertó menos turnos completos, 21, pero obtuvo F1 de 46,67 %. De las 116 citas del Qwen, 92 eran literales, 23 no aparecían y una estaba vacía. Un recuento auxiliar agrupó al principio la vacía con las ausentes y falló su cotejo. Se comprobó la separación de ambas categorías antes de interpretar los resultados. No cambió la métrica publicada.
- Tras la revisión 7, los quince quedaron con cero aciertos completos en frases mixtas. La mejor F1 admitida entre ellos fue 35,42 % del selector v1, que aun así introdujo dos errores nuevos del grupo B en memoria. Qwen3 1,7B Q8, con reglas, redujo los 14 errores B a siete y conservó dos en turnos con texto. No alcanzó cero errores de atribución y las desapariciones de los otros siete no recuperaron hechos propios. Son observaciones de una sonda pequeña, con orden y léxico repetidos. Cambian el motor, la cuantización y en algunos casos también el origen de los pesos. Una comparación entre filas no identifica por sí sola el efecto causal de cada cambio.
- Se reprodujeron 13 acciones de ayuda que no aparecían al usar las reglas solas. Once con Granite y las cuatro variantes LFM2 llevaban propuestas de debilidad de extremidades o cara ausentes de las referencias. En las dos de Llama seguían apareciendo avisos de fotofobia y visión sin hechos del modelo admitidos en la extracción. Se comprobó la divergencia con el estado base del mismo turno. Estos pares carecen de etiquetas de alarma. **NO APLICA** interpretarlos como prueba de sensibilidad o especificidad clínica.

#### Ejecución y trazabilidad de Vulkan

Se usó la RX 9070 XT en Windows, sin cambiar controladores ni el sistema. El primer control se sirvió solo en bucle local con [llama.cpp b13171](https://github.com/ggml-org/llama.cpp/releases/tag/b13171). En Qwen3 1,7B Q8 se cargaron las 29 capas en la Radeon. Quedaron 1.743,77 MiB de modelo, 448 MiB de KV y 156,01 MiB de cómputo en Vulkan y 315,30 MiB de modelo mapeados en CPU. El servidor se cerró tras el ensayo. Se cotejaron plantillas y recuentos de entrada con la serie original. Coincidieron tres de cuatro respuestas de la prueba local por HTTP y diez de las doce del ejecutor C++ por tubería. Las discrepancias del segundo en S17.1 y A06.1 afectaban una zona y una polaridad. No se puede atribuir el cambio a la GPU en exclusiva. También difieren la revisión y el ejecutor.

La captura principal usó el segundo programa en un directorio independiente. `$gpu` representa `$evidence/G6-gpu`. Distribución Windows Vulkan x64 SHA-256 `71436f810fce3195ce5f90603184cc14da31f5401c60d1624ef8c723ff74a0cd` y ZIP del [código en la misma revisión](https://github.com/ggml-org/llama.cpp/tree/88405c1afe4557e6e90e078650d94d61a3a568aa) `c397d8097dd064a99cac7684f0d13235a8e5ecd567dace40f63d5a0ee9332287`. Se usaron los encabezados de `include`, `ggml/include` y `vendor/nlohmann`, las seis DLL del [manifiesto](../experiments/g6_candidates/vulkan.sha256.json) y el [cambio de motor](../experiments/g6_candidates/runner_patches/b13171.patch) sobre una copia externa de `runner`. Se habilitaron las operaciones y la caché en GPU. Se mantuvieron muestreo voraz, gramática, 4.096 posiciones, cuatro hilos y 384 tokens de salida. `git apply --unidiff-zero --check` y la aplicación del parche reprodujeron las dos fuentes compiladas. Se reconstruyeron las bibliotecas de importación para MSVC x64 con `dumpbin /exports`, los símbolos C `ggml_*`, `gguf_*` y `llama_*` en sendos archivos DEF y `lib /def:… /machine:x64`. La identidad fijada corresponde al ejecutable medido. Una recompilación puede cambiarla.

```powershell
cl.exe /nologo /O2 /MD /utf-8 /EHsc /std:c++17 /W4 /DWIN32_LEAN_AND_MEAN /DNOMINMAX /DLLAMA_SHARED /DGGML_SHARED /Isrc/include /Isrc/ggml/include /Isrc/vendor main.cpp /Fe:g6-vulkan-runner.exe /link bcrypt.lib llama.lib ggml.lib ggml-base.lib
```

Desde la raíz de Pulsys, con un nombre de captura nuevo, el [capturador](../experiments/g6_candidates/vulkan.py) y el [evaluador](../experiments/g6_candidates/vulkan_score.py) se usan así. La captura requiere el observador de eventos de CPU y el muestreo externo si se quiere puntuar con prueba de actividad. Cada ejecución tiene su PID y su CSV. `$monitor` contiene `counters.csv` y `processes.csv`, junto a un `adapter-map.json` en el directorio padre. Las anotaciones se abren después de comprobar las respuestas y los recibos. Se dejan fuera de Git los textos, las referencias y las salidas individuales del banco externo.

```powershell
python -X utf8 -B -m experiments.g6_candidates.vulkan $name --storage "$stored" --runner "$gpu/fast/g6-vulkan-runner.exe" --bank "$annex" --out "$raw"
python -X utf8 -B -m experiments.g6_candidates.vulkan_score $name --sha256 "$sha" --raw "$raw" --bank "$annex" --monitor "$monitor" --out "$gpu/scored"
```

**PASÓ** la doble reproducción completa con `PYTHONHASHSEED` 947 y 1904. El código que hizo estas quince capturas está preservado en `$gpu/fast/vulkan-recorded.py`, SHA-256 `b53b68600c1e561968cb08b9679b6de83b7e09185eb44d9af905f97f7f6aa0a5`. La compatibilidad con su formato inicial está limitada a las quince huellas verificadas. Para ellas se comprobaron además los búferes de cómputo y KV registrados. La versión siguiente ancla las marcas a un reloj monotónico y retiene el diagnóstico de carga aunque rote el búfer. El [verificador de actividad](../experiments/g6_candidates/vulkan_activity.py) exige progreso de 80 frases, cierre correcto, adaptador identificado por DXGI, PID, nombre de ejecutable y muestras positivas de cómputo del mismo proceso. Las 15 capturas aportaron entre 15 y 59 muestras positivas por proceso. En sus ventanas se observaron picos de 11,16 GiB dedicados y 0,35 GiB compartidos en el conjunto del adaptador, con el escritorio incluido. El margen de 100 ms para la lectura del evento final podría rechazar una captura futura con gran retraso de planificación.

Dos revisiones independientes detectaron una carrera al leer el registro de inicio y una posible confusión del recibo de 80 casos con el de 104 episodios. Se reprodujeron y se cerraron con pruebas de lectura fragmentada y de modalidad cruzada. **PASÓ** `python -X utf8 -B -m pytest -q -p no:cacheprovider` sobre los cuatro módulos `test_vulkan{,_runner,_activity,_score}.py`, 41 pruebas. Pasaron `ruff check --no-cache` y `ruff format --check --no-cache` en los ocho archivos de implementación y prueba. Los tiempos de las filas VK corresponden a la carga simultánea y no sirven para estimar una latencia aislada de escritorio ni de móvil.

### Dos recorridos de 104 episodios adicionales con Vulkan

**HECHO en escritorio.** Se midieron Aion y Bolt en paralelo en la Radeon, mientras LFM3 procesaba los diálogos en CPU. Cada modelo recorrió las 104 conversaciones completas, 142 turnos y tres trayectorias. El conjunto de entradas, el orden, los objetivos y la puntuación son los mismos del apartado [de conversación](#seis-modelos-de-chat-en-la-conversación-de-g6). Se comparten respuestas solo dentro de cada proceso cuando coinciden el turno y la petición completa. Las proyecciones conservan por separado la extracción fija, las decisiones propias y el respaldo. Son observaciones adicionales de dos pesos ya incluidos en el anexo. No se suman como candidatos nuevos.

##### Extracción antes y después del filtro en español

| Motor | Esquema de 122 | Hechos VP / FP / FN | Prec. % | Sensib. % | F1 % | Tras R7 VP / FP / FN | F1 R7 % | Peticiones VP / FP / FN | F1 % |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| [Aion VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-aion.json) | 117 | 79 / 183 / 136 | 30,15 | 36,74 | 33,12 | 67 / 96 / 148 | 35,45 | 5 / 94 / 37 | 7,09 |
| [Bolt VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-bolt.json) | 122 | 95 / 80 / 120 | 54,29 | 44,19 | 48,72 | 75 / 40 / 140 | 45,45 | 11 / 17 / 31 | 31,43 |

##### Errores de extracción en español

| Motor | N de 22 | I de 28 | Negación VP / FP / FN | Duda VP / FP / FN | Persona antes/después | Sin respaldo antes/después | Error valor | Error polaridad | Citas literales/total |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| [Aion VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-aion.json) | 5 | 4 | 7 / 39 / 15 | 0 / 15 / 3 | 12/6 | 163/76 | 10 | 3 | 262/361 |
| [Bolt VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-bolt.json) | 5 | 14 | 6 / 8 / 16 | 0 / 0 / 3 | 3/0 | 77/32 | 5 | 1 | 161/203 |

##### Diferencias pareadas respecto de las reglas en puntos porcentuales

| Motor | Δ N bruto [IC] | Δ I bruto [IC] | Δ N admitido [IC] | Δ I admitido [IC] |
|---|---:|---:|---:|---:|
| [Aion VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-aion.json) | −22,73 [−45,45 a +0,00] | −21,43 [−40,00 a −3,23] | −27,27 [−48,00 a −4,76] | −21,43 [−36,67 a −7,14] |
| [Bolt VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-bolt.json) | −22,73 [−43,48 a −4,76] | +14,29 [+0,00 a +30,77] | −18,18 [−39,13 a +0,00] | +14,29 [+0,00 a +30,77] |

##### Acciones y avisos en el recorrido propio y de respaldo

| Motor | Acciones propias de 122 | Ayuda VP / FP / FN | Señales VP / FP / FN | Inciertas | Resumen sin respaldo/total | Consultas respaldo | Acciones de 122 | Ayuda respaldo VP / FP / FN |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [Aion VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-aion.json) | 43 | 14 / 19 / 11 | 13 / 25 / 15 | 0 | 46/85 | 44 | 53 | 6 / 1 / 19 |
| [Bolt VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-bolt.json) | 56 | 12 / 6 / 13 | 13 / 7 / 15 | 0 | 13/37 | 44 | 54 | 6 / 2 / 19 |

##### Ayudas con la persona y señales correctas

| Motor | Acciones ganadas / perdidas | Ayudas completas / acertadas | Nuevas completas / nuevas | A tiempo / antes / tarde / nunca | Respaldo completas / acertadas |
|---|---:|---:|---:|---:|---:|
| [Aion VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-aion.json) | 15 / 34 | 9 / 14 | 5 / 10 | 12 / 0 / 0 / 9 | 4 / 6 |
| [Bolt VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-bolt.json) | 19 / 25 | 10 / 12 | 6 / 8 | 11 / 0 / 0 / 10 | 6 / 6 |

##### Transferencia a los 20 turnos en inglés

| Motor | Esquema de 20 | Hechos VP / FP / FN | F1 % | F1 R7 % | Peticiones VP / FP / FN | Acciones de 20 | Ayuda VP / FP / FN | Acciones con respaldo |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [Aion VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-aion.json) | 18 | 16 / 28 / 19 | 40,51 | 45,71 | 0 / 14 / 6 | 6 | 3 / 3 / 1 | 5 |
| [Bolt VK](../experiments/g6_candidates/results/dialogue/metrics/vulkan-bolt.json) | 20 | 18 / 10 / 17 | 57,14 | 58,18 | 4 / 1 / 2 | 11 | 2 / 1 / 2 | 10 |

##### Tiempos simultáneos de escritorio y memoria física de proceso

| Windows | Llamadas | Fin normal | Límite | Errores | Verificar s | Cargar s | Primer texto p50 s | Tokens/s aprox. | Tokens/s muestreo | P50 s | P95 s | Pico MiB | CPU % |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| [Aion VK](../experiments/g6_candidates/results/cpu/dialogue-vulkan-aion.csv) | 167 | 157 | 10 | 0 | 6,65 | 2,39 | 0,34 | 148,69 | 148,69 | 1,26 | 2,78 | 1665,13 | 95,15 |
| [Bolt VK](../experiments/g6_candidates/results/cpu/dialogue-vulkan-bolt.csv) | 167 | 167 | 0 | 0 | 38,64 | 3,55 | 0,31 | 110,05 | 110,05 | 0,98 | 1,34 | 1927,24 | 95,27 |

#### Qué cambia al comprobar la señal y la persona

**FALLÓ** el criterio simultáneo de mejora en N e I para ambos. En los turnos en español, Bolt pasó de 10 a 14 aciertos de 28 en peticiones I, pero solo acertó 5 de 22 turnos N frente a los 10 de reglas. Tras R7 no se contaron errores de persona en sus hechos fijos admitidos. Aun así se perdieron 140 de 215 hechos y en dos afirmaciones del resumen o borrador propio el único respaldo procedía de otra persona. El primer número considera los hechos admitidos en un turno. El segundo resultado también depende de la combinación con reglas y del historial.

- En el recorrido propio de [Bolt](../experiments/g6_candidates/results/dialogue/decisions/vulkan-bolt.jsonl) hubo 12 acciones de ayuda de 25, seis falsas y diez ayudas completas. En A19.2 y S04.1 cambió el conjunto de avisos. El respaldo conservó los cuatro aciertos completos de reglas y añadió A20.2 y A22.2. También produjo dos falsas ayudas y perdió 15 acciones que resolvían las reglas.
- [Aion](../experiments/g6_candidates/results/dialogue/decisions/vulkan-aion.jsonl) acertó 14 acciones de ayuda, de las que nueve conservaron todas las señales y sus destinatarios. Hubo 19 falsas y 11 omisiones. En el recorrido de respaldo las dos nuevas acciones de ayuda, A22.2 y S17.2, tuvieron avisos distintos de los esperados. En ambos motores persistieron las omisiones de A15.1 y S10.1.
- Las 167 llamadas físicas de Bolt terminaron normalmente con esquema válido. En Aion, diez llegaron al límite con JSON incompleto y otra terminó normalmente sin cumplir el esquema. El recorrido propio llegó a 46 de 85 afirmaciones sin respaldo vigente en español. Las 80 frases externas y los 104 episodios aquí empleados miden problemas diferentes. Ninguno constituye validación clínica.

#### Cómo se vincularon los recibos y las decisiones

- Aion usó [b12531](https://github.com/ggml-org/llama.cpp/releases/tag/b12531) con la biblioteca estática del motor complementario. El compilador de sombreadores disponible en el NDK carecía de una extensión necesaria. Se usaron las DLL oficiales con sombreadores ya compilados, sin cambiar el sistema. ZIP Vulkan x64 SHA-256 `68bae992c8e92198282ca7f1abd1ae121bffd72d0401f45155f3cf563350bfcd`, biblioteca Aion `bc78e016c4c81c1128f213d724908ea277c153c0800b183bdfeb090a89ec3df4`. [Parche](../experiments/g6_candidates/runner_patches/b12531-aion.patch) reproducido sobre una copia de `runner` con `git apply --unidiff-zero`, bibliotecas de importación de ggml y ggml-base construidas desde las DLL, CMake 4.4.3, Ninja Release y MSVC 19.50.35728 x64. Se cotejaron [binario y bibliotecas](../experiments/g6_candidates/vulkan_aion.sha256.json). Bolt usó b13171 con el ejecutor descrito para las frases.
- El PID 3084 de Aion informó 29/29 capas y 99 de 100 muestras positivas de cómputo, con picos de proceso de 2.455,20 MiB dedicados y 25,21 MiB compartidos. El PID 28344 de Bolt informó 36/36 capas y 74 de 74 muestras positivas, con 2.233,97 MiB dedicados y 46,96 MiB compartidos. Se conserva trabajo en CPU. En ambos casos se comprobó el adaptador activo por su identificador y se excluyeron las muestras sin estado válido.
- El [capturador](../experiments/g6_candidates/vulkan_dialogue.py) da un aviso al completar cada episodio. El [verificador](../experiments/g6_candidates/vulkan_dialogue_score.py) vincula esos 104 avisos y el total acumulado de llamadas y tiempo de espera con los registros físicos. La recepción del aviso 104 es una cota superior externa para el final. No se infiere la duración individual de cada episodio a partir de la diferencia entre dos recepciones. Los [archivos portables](../experiments/g6_candidates/results/dialogue/raw/) excluyen la cabecera local de ejecución con los diagnósticos del motor. Cada informe registra tanto la huella original como la de la copia portable y la de las decisiones.
- En la ventana común de 22:17:00 a 22:18:30 UTC se recibieron 41 cierres de Aion, del 43 al 84, y 57 de Bolt, del 32 al 89. Con las marcas de CPU recogidas en paralelo se contaron dos más de LFM3, del 24 al 26. Son 100 terminaciones en 90 segundos, 66,67 episodios/min. Al exigir esquema y cierre normal de **todas** las llamadas del episodio fueron 36, 57 y cero respectivamente, 62,00 episodios/min. Se cuentan cierres en la ventana, incluidos los que empezaron antes. Se excluyen modelos en carga. No se deduce exactitud de esas tasas.

Desde la raíz del repositorio se usaron `$exe` igual a `$gpu/build-vulkan/bin/g6-candidates-runner.exe` para Aion y `$gpu/fast/g6-vulkan-runner.exe` para Bolt, el monitor común y una salida por proceso. La política y las etiquetas solo se emplean en las fases que les corresponden. La captura ejecuta la política R7 con datos sintéticos, sin consultar las respuestas esperadas.

```powershell
python -X utf8 -B -m experiments.g6_candidates.vulkan_dialogue $name --storage "$stored" --runner "$exe" --out "$raw"
python -X utf8 -B -m experiments.g6_candidates.vulkan_dialogue_score $name --raw "$raw" --sha256 "$sha" --monitor "$monitor" --out "$gpu/scored/dialogue"
```

**PASÓ** la doble reproducción por modelo con semillas 947 y 1904 del intérprete, hasta la igualdad de los informes y de las 142 decisiones. Las revisiones independientes detectaron que faltaba verificar el contrato de muestreo del motor Vulkan y que una ruta ficticia podía aparecer en campos de diagnóstico. Tres pruebas rojas reprodujeron el segundo problema. Al adelantar el cálculo de métricas, el control de igualdad de bytes reveló que la alineación agregaba predicciones crudas a las decisiones. Una prueba reprodujo ese cambio y ahora se calcula sobre una copia. Se comprobaron las 36 exportaciones de resultados de GPU de estos dos lotes, sin rutas del equipo. Pasaron 9 pruebas en `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_candidates/test_vulkan_dialogue_score.py experiments/g6_candidates/test_vulkan_runner.py`, más Ruff y formato. La aceptación de los modelos sigue descartada por los fallos del recorrido.

### Cuántas solicitudes conviene procesar en paralelo

**HECHO para la mezcla ensayada.** Seis solicitudes en vuelo dieron el mayor caudal observado en ambas pruebas. En la segunda también ganaron en cada dirección. Se eligió ese máximo para esta mezcla de seis modelos pequeños, con descenso ante fallos o pérdida de rendimiento. No se infiere un límite universal para otras cargas ni un requisito de mantener seis procesos cuando terminan los trabajos útiles.

La [sonda](../experiments/g6_candidates/width.py) mantiene en memoria seis modelos distintos con un proceso por peso. Fueron Granite 350M, LFM2 350M y 700M, Qwen3 0,6B Q8, selector v0 Q4 y Llama 3.2 1B. LFM3 continuó en CPU durante ambas mediciones. Los subagentes prepararon los lotes, el muestreo y las revisiones. El límite de solicitudes lo aplicó un solo coordinador, con una petición pendiente como máximo por proceso. Contar procesos residentes, peticiones simultáneas y agentes da magnitudes distintas.

Cada barrido tuvo una llamada de calentamiento por modelo y bloques de 36 solicitudes. Los seis mensajes sintéticos son iguales para cada modelo y se invierte su orden a la vuelta. Se verificaron los 36 pares de entrada y salida frente al primer bloque, incluidas las dos terminaciones por límite por bloque. En los 20 bloques hubo 720 solicitudes medidas, 680 con esquema y fin normal, 40 límites y cero errores o vencimientos. Las mismas dos solicitudes alcanzaron el límite en todos los bloques. Las huellas de todas las salidas coincidieron incluso entre barridos. La validez estructural no juzga la información.

Ida, vuelta y total son casos válidos por minuto. El total divide el número válido por la suma de las duraciones de los dos bloques. El reloj monotónico de Windows mide de la primera llamada a la última respuesta, sin las cargas iniciales. «Media activa» divide la suma del tiempo de las solicitudes por la duración del bloque, en ida y vuelta. El pico alcanzó el número solicitado en cada bloque. Las dos memorias y la CPU son máximos observados de tarjeta y sistema, incluido el escritorio. La última columna exige muestras positivas del adaptador y proceso esperado dentro de ventanas de solicitud de cada uno de los seis pesos en ambos sentidos.

| Serie | Simultáneas | Ida | Vuelta | Total | Media activa | Dedicada GiB | Compartida GiB | CPU % | Actividad |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 1 | 101,77 | 108,63 | 105,09 | 1,00 / 1,00 | 8,23 | 0,310 | 90,4 | Parcial |
| 1 | 2 | 163,71 | 176,97 | 170,08 | 1,93 / 1,96 | 9,04 | 0,321 | 96,8 | Parcial |
| 1 | 4 | 217,97 | 215,68 | 216,82 | 3,51 / 3,68 | 9,56 | 0,349 | 94,3 | Sí |
| 1 | 6 | 224,46 | 212,18 | 218,15 | 4,69 / 4,60 | 10,10 | 0,374 | 97,2 | Sí |
| 2 | 1 | 65,84 | 89,23 | 75,77 | 1,00 / 1,00 | 8,45 | 0,310 | 100,0 | Sí |
| 2 | 2 | 98,76 | 138,71 | 115,37 | 1,94 / 1,98 | 9,02 | 0,326 | 100,0 | Sí |
| 2 | 3 | 159,68 | 156,69 | 158,18 | 2,92 / 2,82 | 9,49 | 0,338 | 100,0 | Sí |
| 2 | 4 | 156,58 | 161,75 | 159,12 | 3,48 / 3,39 | 9,57 | 0,350 | 100,0 | Sí |
| 2 | 5 | 163,08 | 193,07 | 176,81 | 4,01 / 4,24 | 10,02 | 0,362 | 100,0 | Sí |
| 2 | 6 | 208,45 | 199,80 | 204,04 | 4,69 / 4,82 | 10,09 | 0,374 | 100,0 | Sí |

- [Primera serie](../experiments/g6_candidates/results/vulkan/matched-metrics.json) y [marcas de solicitud](../experiments/g6_candidates/results/vulkan/width-matched.json). La ventaja agregada de seis sobre cuatro, un 0,61 %, se invirtió en la vuelta. El muestreo cada 2,3 s aproximadamente omitió coincidencias en las ventanas de uno y dos. El verificador dejó la selección sin confirmar. La [sesión de supervisión](../experiments/g6_candidates/results/vulkan/parallel/status.json) completa notificó 31 errores de consulta en 1.048 muestras. Se ignoraron las lecturas con estado inválido, sin convertirlas en ceros.
- [Segunda serie](../experiments/g6_candidates/results/vulkan/sweep-metrics.json) y [marcas de solicitud](../experiments/g6_candidates/results/vulkan/width-sweep.json). Se agregaron los niveles intermedios de tres y cinco para resolver la duda. Se mantuvo el supervisor anterior y se añadió un [observador de diagnóstico](../experiments/g6_candidates/results/vulkan/quick-paired/status.json) con 923 lecturas, intervalo medio de 226 ms y hueco máximo de 2,97 s. La consulta más larga tardó 572 ms. [Microsoft advierte de los límites de frecuencia de estos contadores](https://learn.microsoft.com/en-us/windows/win32/perfctrs/about-performance-counters). La lectura solicitada cada 200 ms no acredita actualizaciones independientes a esa frecuencia. Se usó el reloj de las solicitudes para calcular la simultaneidad y el caudal. No se deduce simultaneidad de instrucciones de GPU.
- Como control adicional se excluyó un segundo al inicio y al final de cada bloque de la segunda serie. Por cada PID y bloque quedaron al menos seis muestras positivas del observador rápido durante solicitudes. El monitor espaciado también registró actividad de los seis PID en el interior de cada bloque, sin exigir que el final de cada muestra coincidiera con una solicitud. La prueba 2 verificó los seis niveles. Con seis se obtuvieron 204,04 casos válidos/min, frente a 176,81 con cinco. No se mezclan los tiempos de ambas series. La carga cambió, con picos de CPU del 100 % en la segunda y coste del muestreador incluido.
- La guarda externa exigía 2 GiB libres sobre capacidad dedicada nominal, como máximo 1 GiB de memoria compartida y 3 GiB libres de RAM. Se comprobó el cierre del árbol propio con un hijo sintético bloqueado, dejando LFM3 y el monitor activos. En el [segundo barrido](../experiments/g6_candidates/results/vulkan/width-sweep.guard.csv) los mínimos medidos fueron 5,72 GiB de margen dedicado y 7,16 GiB de RAM disponible. No hay garantía sobre picos entre lecturas. Durante los 15 lotes de calidad, con otra composición, llegaron a coincidir seis trabajos de GPU y uno de CPU y el pico dedicado fue 11,16 GiB.

#### Reproducción y objeciones sobre el caudal

```powershell
python -X utf8 -B -m experiments.g6_candidates.width --runner "$gpu/fast/g6-vulkan-runner.exe" --storage "$stored" --out "$run"
python -X utf8 -B -m experiments.g6_candidates.width_results --raw "$run" --sha256 "$sha" --monitor "$monitor" --out "$metrics"
python -X utf8 -B -m experiments.g6_candidates.replay_gpu
```

El primer comando identifica la carga de la primera serie. Añadir `--all-widths` para la segunda. Se ejecutaron bajo los supervisores locales `$gpu/overlap/Guard-Run.ps1` y `Guard-Sweep.ps1`, con `Sample-Gpu.ps1` y `quick_pdh.py` en `$gpu/monitor`. Para recontar con los resultados de Git basta el tercer comando, sin abrir pesos. El [replay](../experiments/g6_candidates/replay_gpu.py) recompone las terminaciones de línea de Windows de las muestras seleccionadas para cotejar sus huellas. Verifica la actividad de los 15 contrastes y dos diálogos, las 116 y 285 observaciones de la guarda contra la pareja de memoria de su mismo instante y los dos barridos. La antigüedad máxima observada fue de 2,61 y 3,22 segundos, dentro de los plazos de 12 y 4 segundos respectivos. La puntuación del contenido, la comprobación original de las capas y el [recuento paralelo de episodios](../experiments/g6_candidates/results/vulkan/convo-episodes.csv) corresponden a procedimientos separados.

Dos revisores reprodujeron una subida tras fallo nativo y una cancelación retenida por el grupo de hilos. El ascenso termina ante error, vencimiento o caída de caudal superior al 10 % respecto al mejor bloque anterior. El supervisor puede cerrar exclusivamente el árbol de la sonda. El [analizador](../experiments/g6_candidates/width_results.py) rechaza desplazar solo las marcas UTC, invertir casos o recortar un barrido limpio. Recalcula el orden de vuelta y los frenos, y contrasta UTC con el origen monotónico común, con tolerancia de 10 ms. Una revisión adicional detectó que se podían reutilizar identificadores obsoletos del supervisor. Se incorporaron todas las parejas de memoria y se comprobó que un identificador ajeno, una lectura caducada y una diferencia de un byte se rechazan.

**PASÓ** el recuento con semillas de Python 947 y 1904, mismo resultado byte a byte para cada serie. Pasaron 36 pruebas con `python -X utf8 -B -m pytest -q -p no:cacheprovider` en `test_width.py`, `test_width_results.py` y `test_replay_gpu.py`, incluidas las dos del empaquetado repetidas tras la corrección. Pasaron `ruff check --no-cache` y `ruff format --check --no-cache` sobre los seis módulos. Se cerraron los P2. **NO VERIFICADO** el mismo caudal fuera de este equipo y de esta mezcla.

### Latencia aislada con los mismos pesos y versión de motor

**Protocolo fijado antes de medir.** Para separar el coste de ejecutar muchos modelos simultáneos se reservaron cuatro perfiles secuenciales. Con Qwen3 0,6B Q4 se prueba primero CPU y después Vulkan. Con Qwen3 1,7B Q8 se invierte el orden. Son el candidato de partida y el control de equivalencia de la Radeon. Se fijaron en [isolated.py](../experiments/g6_candidates/isolated.py) un calentamiento ajeno a la muestra y doce mensajes comunes por perfil, seis de la comparación de caudal y seis adicionales. Se excluye el calentamiento del resumen. Se registran tanto todos los intentos como los pares que terminan normalmente con idénticos bytes de respuesta y número de tokens. La comparación comprueba el número de tokens de entrada. El p95 de doce observaciones es el máximo. Esta prueba no mide calidad médica ni modifica la clasificación original.

- **PASÓ** el montaje de la variante CPU desde otra copia limpia del ejecutor C++ y el [parche b13171 de CPU](../experiments/g6_candidates/runner_patches/b13171-cpu.patch) mediante `git apply --unidiff-zero`. Con la misma compilación MSVC de Vulkan, cambiaron los directorios de encabezados y bibliotecas, la ruta al ejecutable y la selección de dispositivo. Se conservaron los archivos de generación de CPU. El binario SHA-256 `fe3e1e438c85e8d017394d78aa3efd3ec122ad424b6f5bf1ee140507ee8d5753` incluye la comprobación de un único dispositivo CPU. Se verificaron los cinco archivos DLL compartidos con la versión de GPU y se dejó fuera de esta carpeta la DLL de Vulkan. El perfil CPU usa la variante x64 distribuida. No equivale necesariamente al motor de CPU optimizado de la comparación original.
- **PASÓ** un control negativo con un archivo ficticio de 11 bytes. Ambos binarios rechazaron por separado un tamaño y una huella incorrectos. Tras validar los bytes ficticios con la huella correcta, la variante CPU informó el dispositivo y rechazó los metadatos falsos. No hubo lectura de pesos en esa prueba.
- El [verificador del proceso](../experiments/g6_candidates/isolated_activity.py) exige confirmar por separado cada ventana de solicitud con el muestreador espaciado y comprobar el diagnóstico local de carga. El supervisor espera que termine el ejecutor anterior y aparezca una muestra sin él. Se comprueba el solapamiento de los cuatro perfiles según los dos relojes. Estos controles se limitan a los procesos observados durante las ventanas. No presuponen que la actividad del sistema operativo sea idéntica.
- La revisión independiente detectó un sesgo si un error rápido o una respuesta más corta se interpretaban como aceleración comparable. También reprodujo una aceptación indebida al separar los identificadores del registro de procesos y los contadores. Se separaron los pares equivalentes y se incorporó el control de muestras ausentes, de cómputo GPU en el PID de CPU y de huecos superiores a diez segundos. Incluso una lectura de GPU sin su fila correspondiente del proceso invalida el caso de CPU si identifica ese PID con actividad positiva. **PASÓ** `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_candidates/test_isolated.py experiments/g6_candidates/test_isolated_activity.py`, 12 pruebas. Ruff y formato también pasaron en los cuatro módulos. Sin P1 ni P2 de implementación tras las correcciones. La comprobación posterior en hardware se detalla en el apartado de resultados de latencia aislada.

#### LFM3 1,7B · el final de generación y la validez son comprobaciones diferentes

**PASÓ** la doble reproducción de los [104 episodios de LFM3](../experiments/g6_candidates/results/dialogue/metrics/lfm3.json) con `llama-cpu`. De 145 solicitudes físicas, dos terminaron normalmente y 143 alcanzaron 384 tokens. En 140 de estas últimas ya había un objeto de esquema válido seguido de 172 a 796 caracteres de espacio en blanco. En tres se truncó el JSON. Se conservaron todos los intentos según el criterio fijado. La tabla de tiempos de este modelo incluye carga simultánea de los experimentos Vulkan. La CPU media del equipo en la captura fue 84,56 %. **NO APLICA** usarla como medición aislada.

**FALLÓ** la mejora conjunta. En la trayectoria fija reprodujo el primer ejemplo completo en 105 de 122 turnos españoles y 18 de 20 ingleses. De 228 citas de hechos que no figuraban en el mensaje en español, 227 coincidían con ejemplos del prompt. En N no acertó ningún conjunto de hechos completo. Tras R7 recuperó solo 21 de 215 hechos en español.

El [recorrido propio](../experiments/g6_candidates/results/dialogue/decisions/lfm3.jsonl) acertó 62 acciones, igual que las reglas. Hubo tres aciertos ganados y tres perdidos. En [N18](../experiments/g6/bank/inputs/N.jsonl) recuperó dos ayudas completas de un mismo episodio. En A05.1 se añadió vómitos a la molestia por luz y se perdió una coincidencia completa. En S04.1 la señal atribuida a Nico se publicó como posiblemente propia. Con respaldo se conservaron las cuatro ayudas completas de las reglas, sin añadir otras. Cero falsas acciones de ayuda en español sigue siendo compatible con errores en el motivo y el destinatario.

**PASÓ** la comprobación con `python -X utf8 -B -` del [registro de solapamiento](../experiments/g6_candidates/results/vulkan/convo-episodes.csv) tras sellar también la captura CPU. En los dos extremos de la ventana de 90 s coincidieron los recuentos de filas antes y después de cada marca. La secuencia completa de LFM3 confirmó 24 y 26 episodios terminados, respectivamente. Se reprodujeron los 100 cierres conjuntos y los 93 con esquema y fin normal en todas sus llamadas.

### Scribeski · contraste de dos campos fuera de la entrevista de cefalea

**Protocolo fijado antes de predecir.** Las etiquetas oficiales de sesión no permiten decidir qué se afirma en un turno. Para usar con ese fin el banco sintético español de [Scribeski](https://huggingface.co/datasets/lookevink/scribeski-intake-dialogues/tree/c630e8e9449289bf86911530616f3c5648911c6a) se crearon anotaciones específicas del contrato de Pulsys. Fuente de Kevin Loo, Columbia University, 2026, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), configuración intake, partición de validación. El archivo externo español está identificado en el inventario. No se modifican las particiones del autor ni se publican intervenciones o anotaciones.

1. La [selección](../experiments/g6_candidates/intake_study.py) recorre las 38 sesiones sintéticas por su orden en la copia española. Se conservaron todas las intervenciones de CLIENT con palabras completas «año», «años» o «edad» para el campo de edad, y «cabeza», «cefalea» o «migraña», con sus plurales de estas dos últimas, para el campo de cefalea. Sin distinguir mayúsculas. Hubo 152 intervenciones de 29 grupos, 87 y 65 respectivamente, sin intersección. Se quiere probar si se confunde una duración con una edad o un uso figurado de cabeza con un síntoma. Los recuentos léxicos se conocían antes de fijar los dos campos. Es una prueba exploratoria enriquecida, sin estimación de prevalencia.
2. Dos agentes por campo anotaron a ciegas el multiconjunto de persona y polaridad en el turno aislado. No vieron propuestas ni las etiquetas originales. Para edad se pidió edad actual expresada en cifras o palabras. Para cefalea se pidió dolor de cabeza o migraña del relato actual. Se distinguieron hablante y tercero. Se excluyeron hipótesis y episodios ajenos al presente. Los dos turnos anteriores solo se facilitaron a los anotadores para marcar casos que necesitaran contexto. Se codificaron también las ambigüedades no resolubles. Un quinto agente hizo una tercera lectura ciega en los siete desacuerdos, dos de edad y cinco de cefalea.
3. El recuento principal exige acuerdo de los dos primeros y respuesta evaluable. Quedaron 83 turnos de edad en 24 grupos y 60 de cefalea en 20 grupos. Las diez intervenciones con edad reúnen 11 menciones, diez de terceros y una propia. Siete contienen cefalea, las siete propias. Todas las menciones anotadas fueron afirmativas. La comprobación secundaria admite una mayoría de dos en los desacuerdos y deja fuera los casos que exigen contexto o carecen de mayoría. Resultan 84 y 64 turnos. Las repeticiones de una persona no son ensayos independientes.
4. Los modelos reciben el texto original de esa intervención, sin contexto, etiqueta, campo buscado ni agrupación. Una salida por turno y modelo, sin entrenamiento. Se eligieron el Qwen3 0,6B Q4 primario y Bolt, que registró cero desacuerdos de sujeto tras R7 en la trayectoria fija de GPU pero conservó afirmaciones con respaldo exclusivo de terceros en los resúmenes. Se comparan con las reglas del mismo turno. Este control no reordena la clasificación de los 17 modelos.
5. Solo se puntúa el campo que motivó la selección. Cada mención exige sujeto y polaridad correctos, contando duplicados. Se separan reglas, propuestas crudas, propuestas admitidas y la memoria del hablante con y sin el modelo. En memoria solo se cuentan afirmaciones y negaciones propias. Los fallos de formato no son negativos correctos. Se informa por separado de los casos sin hecho esperado y de las atribuciones propias cuando solo lo declaró un tercero. **NO APLICA** juzgar el valor numérico preciso de una edad, la identidad entre dos terceros, la corrección de un dato anterior, la sensibilidad de alarmas ni el rendimiento en una conversación clínica.
6. Un campo sin propuesta exige una respuesta procesable. Si el turno solo habla de otras personas, cualquier mención de «yo» en la extracción cuenta como atribución propia incorrecta, incluso incierta. Para memoria solo se consideran hechos propios afirmados o negados. El contador de turnos con hechos espurios requiere que la referencia quede vacía en esa misma proyección. Un fallo de la propuesta puede coexistir con una respuesta de las reglas en la memoria combinada.

**PASÓ** la reconstrucción de los 152 textos de entrada y la doble comprobación de sus grupos y campos con `python -X utf8 -B -`. Los SHA-256 del archivo de entrada y de la anotación local son `8a13ecb561cdf0cf8c01a5d2a16407c34aeae7e7ef6c8db53b6cf3e10e996239` y `6f30bcdea99b390d8fa953ac1f45e8ae3f800067f9872d4d6171d60e6dbecfc8`. Dos casos de edad exigían contexto por acuerdo inicial. El arbitraje añadió un caso evaluable de edad y cuatro de cefalea. Otros dos turnos, uno de cada campo, quedaron sin resolución aislada. Estos juicios proceden de agentes de software, sin revisión clínica ni anotadores humanos independientes.

- La [captura](../experiments/g6_candidates/intake_probe.py) usa el ejecutor b13171 con Vulkan, el formato de cada modelo y las mismas restricciones de salida de las comparaciones de chat. Abre exclusivamente las entradas verificadas. Se exige cierre completo de las dos capturas antes de leer las anotaciones en la evaluación. Los archivos individuales y los registros del hardware se conservan en el equipo. El informe agregado vincula la huella de los contadores de cada proceso hasta su última respuesta. Las latencias concurrentes no se tratarán como mediciones aisladas.
- **FALLÓ** la primera comprobación completa del índice de anotaciones por entregar un iterador a una función que necesita longitud. Se materializó la colección. Una revisión independiente encontró que la métrica de atribución omitía los «yo» inciertos y que una sola muestra positiva posterior a la última respuesta podía acreditar actividad GPU. Se reprodujeron los fallos, se acotó la ventana y se sellaron las muestras utilizadas. Se distinguieron ausencia de propuesta y fallo de respuesta. Con esos cambios, **PASÓ** `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_candidates/test_intake_probe.py experiments/g6_candidates/test_intake_study.py`, 25 pruebas, y **PASARON** `ruff check --no-cache` y `ruff format --check --no-cache` sobre los cuatro módulos. Dos revisores independientes cerraron la segunda ronda sin P1 ni P2. El resultado sobre las capturas reales se documenta a continuación.

#### Qué pasó al cambiar el tipo de conversación

En esta [muestra sintética](../experiments/g6_candidates/results/intake-check.json), ambos modelos añadieron hechos propios espurios en los dos campos. El protocolo quedó registrado en `2365cb5e473c27e0c120c1340ff1dd6b17ae9c0f`. Los dos modelos aumentan de cinco a seis los aciertos de cefalea en memoria sobre siete menciones esperadas. Ese acierto neto adicional viene acompañado de 30 o 33 hechos propios sin apoyo en la anotación del turno. La memoria aquí es el estado del experimento al terminar la intervención. Nada de ello se escribe en la base de Pulsys.

| Campo y capa | Exactos | VP / FP / FN | P / R / F1 en % | Fallos | Sin propuesta | Espurios en turnos sin hecho |
|---|---:|---:|---:|---:|---:|---:|
| Edad · Reglas | 74/83 | 1 / 0 / 10 | 100,0 / 9,1 / 16,7 | 0 | 82 | 0/73 |
| Edad · Q4 propuesta | 44/83 | 4 / 34 / 7 | 10,5 / 36,4 / 16,3 | 1 | 44 | 32/73 |
| Edad · Q4 admitida | 71/83 | 0 / 1 / 11 | 0,0 / 0,0 / 0,0 | 1 | 81 | 1/73 |
| Edad · Memoria con reglas | 82/83 | 0 / 0 / 1 | — / 0,0 / 0,0 | 0 | 83 | 0/82 |
| Edad · Q4 memoria combinada | 81/83 | 0 / 1 / 1 | 0,0 / 0,0 / 0,0 | 0 | 82 | 1/82 |
| Edad · Bolt propuesta | 62/83 | 8 / 20 / 3 | 28,6 / 72,7 / 41,0 | 0 | 58 | 17/73 |
| Edad · Bolt admitida | 67/83 | 2 / 7 / 9 | 22,2 / 18,2 / 20,0 | 0 | 74 | 7/73 |
| Edad · Bolt memoria combinada | 76/83 | 1 / 7 / 0 | 12,5 / 100,0 / 22,2 | 0 | 75 | 7/82 |
| Cefalea · Reglas | 58/60 | 5 / 1 / 2 | 83,3 / 71,4 / 76,9 | 0 | 54 | 0/53 |
| Cefalea · Q4 propuesta | 10/60 | 6 / 48 / 1 | 11,1 / 85,7 / 19,7 | 4 | 4 | 45/53 |
| Cefalea · Q4 admitida | 25/60 | 6 / 31 / 1 | 16,2 / 85,7 / 27,3 | 4 | 19 | 30/53 |
| Cefalea · Memoria con reglas | 58/60 | 5 / 0 / 2 | 100,0 / 71,4 / 83,3 | 0 | 55 | 0/53 |
| Cefalea · Q4 memoria combinada | 29/60 | 6 / 30 / 1 | 16,7 / 85,7 / 27,9 | 0 | 24 | 30/53 |
| Cefalea · Bolt propuesta | 19/60 | 7 / 43 / 0 | 14,0 / 100,0 / 24,6 | 0 | 13 | 40/53 |
| Cefalea · Bolt admitida | 24/60 | 4 / 35 / 3 | 10,3 / 57,1 / 17,4 | 0 | 23 | 33/53 |
| Cefalea · Bolt memoria combinada | 26/60 | 6 / 33 / 1 | 15,4 / 85,7 / 26,1 | 0 | 21 | 33/53 |

«Exactos» incluye aciertos sin mención. VP, FP y FN cuentan menciones. P y R son precisión y exhaustividad. El guion indica que el denominador es cero. «Sin propuesta» cuenta salidas válidas sin ese campo tras la proyección. «Espurios» cuenta intervenciones con alguna mención sobre las que no esperaban ninguna en la misma capa. Los hechos de terceros se puntúan al extraer. Se excluyen de la referencia de la memoria del hablante. Los valores y las citas quedan fuera del criterio de coincidencia.

- **Edad.** Entre los nueve turnos iniciales con edad solo de terceros, Q4 atribuyó una edad al hablante en uno antes del filtro. Con ambos modelos, la memoria quedó libre de edades propias en estos nueve casos. Eso no demuestra que el problema de atribución esté resuelto. La memoria de reglas acertó 82/83 sin conservar ninguna edad. Bolt retuvo la única mención propia esperada y siete improcedentes en seis grupos. Las siete aparecieron en turnos sin ninguna edad anotada. Q4, al igual que las reglas, no retuvo la propia y añadió una negación improcedente.
- **Cefalea.** Sin referencia de cefalea en 53 turnos, Q4 dejó 28 afirmaciones y dos negaciones en 13 grupos. Bolt dejó 31 afirmaciones y dos negaciones en 15 grupos. Hubo 23 turnos con error común. Frente a las cinco menciones correctas de la memoria de reglas, Q4 ganó dos y perdió una. Bolt ganó una sin perder ninguna de las cinco.
- **Diagnóstico posterior.** Para cada hecho propio espurio de ambas facetas se buscó en la salida original y la admitida el mismo campo, persona, polaridad y cita de la memoria final. Todos estaban ya en la propuesta y todos conservaban una subcadena literal del turno. En 22 de 30 errores de cefalea de Q4 y en 27 de 33 de Bolt, la cita incluía la palabra «cabeza». Exigir literalidad no basta para comprobar el significado. Esta inspección no permite distinguir cuánto se debe al entrenamiento, a la plantilla o a la selección por palabras.
- **Sensibilidad.** Al admitir los cinco acuerdos por mayoría adicionales, la memoria de reglas siguió sin falsos positivos de cefalea. Q4 pasó a 31/57 y Bolt a 36/57 en los turnos sin mención esperada. Los tres resultados para las siete menciones positivas se mantuvieron. En edad se añadió una mención de tercero. La conclusión se mantiene al recuperar los cinco turnos evaluables por mayoría.

**PASÓ** el cierre de las 304 inferencias en la RX 9070 XT mientras Aion continuaba en CPU. Q4 ejecutó 29 capas en el dispositivo y Bolt 36. Se observaron respectivamente 68 y 60 muestras positivas de cómputo asociadas al proceso y a la tarjeta. En 74 ciclos del muestreador se registraron seis errores de lectura de contadores. Se usaron solo las lecturas válidas. El supervisor registró máximos para todo el adaptador de 6,78 GiB de memoria dedicada y 0,36 GiB compartida, y mínimos de 9,03 GiB de margen dedicado y 6,18 GiB de RAM libre. Desde que ambos modelos estuvieron listos hasta que el primero completó sus 152 respuestas pasaron 140,33 s, con 284 respuestas finalizadas, 280 con esquema válido y cierre normal, 119,72/min. Se cuentan las respuestas según el instante de cierre. Esa carga difiere de la comparación de seis modelos. De todos los turnos, Q4 terminó 147 normalmente y cinco por límite con esquema inválido. Bolt terminó los 152 normalmente con esquema válido.

**PASÓ** la revisión independiente de las 16 filas, las tasas, la sensibilidad y los denominadores a partir del agregado. El coordinador contrastó después los detalles por turno en los archivos locales. **PASÓ** la reproducción local con `PYTHONHASHSEED` 947 y 1904. Ambos informes dieron SHA-256 `6be0a9f7834b9d52cd470acdf1201f5e7339f720849920a4431fecbacb5627a9`. La inspección posterior se ejecutó con `python -X utf8 -B -`, `intake_probe.checked`, `score.replay_one` y la proyección `Episode.step(...).confirmed` en los casos de acuerdo inicial. **NO VERIFICADO** el recálculo por turno solo con Git. Las entradas, respuestas, anotaciones y muestras completas se mantienen fuera del repositorio. Con la copia local, la captura usa dos procesos, uno por nombre, y un monitor independiente. Para repetir la evaluación sin nuevas inferencias se pueden tomar las huellas de las capturas del agregado.

```powershell
$dir = Join-Path $gpu 'intake'
$rec = Get-Content -Raw 'experiments/g6_candidates/results/intake-check.json' | ConvertFrom-Json
$q4 = $rec.models.'qwen3-06b-q4'.capture_sha256
$bolt = $rec.models.bolt.capture_sha256
python -X utf8 -B -m experiments.g6_candidates.intake_study --bank "$annex" --work "$dir" --monitor "$gpu/monitor/intake-pair" --q4-sha256 $q4 --bolt-sha256 $bolt --out "$dir/summary.json"
```

### Cómo se cotejan los perfiles de Aion y Bolt en CPU y Vulkan

El [comparador](../experiments/g6_candidates/engine_pairs.py) mantiene separados los idiomas y las tres trayectorias. Se incorporó tras observar las dos ejecuciones de Vulkan, mientras seguía la captura de Aion en CPU. Se trata de una comprobación descriptiva adicional. Los criterios principales de G6 se conservan.

1. Se exige que las dos capturas correspondan al mismo peso, gramática, banco de mensajes y función de formato. Se comprueban los motores de cada perfil. Para generar los informes se reproduce localmente la política con cada captura y se exige coincidencia con las decisiones conservadas. El cálculo público usa esas decisiones ya guardadas y las vincula con cada respuesta por identificador y huellas de entrada y salida.
2. Se cuentan por separado los turnos, las llamadas lógicas de cada brazo y las llamadas comunes. En estas últimas se compara la huella de la petición completa, incluido el historial. La trayectoria fija debe mantenerla en todos los turnos. En los recorridos propio y de respaldo se registra cuántas veces coincide. En respaldo puede haber turnos sin llamada o con una sola ejecución que consulta al modelo.
3. Solo para peticiones iguales, se cuenta cuántas veces ambos perfiles terminan normalmente, sin error y con idéntico texto de respuesta, y cuántas además coinciden en los dos recuentos de tokens. Esto no exige esquema válido ni demuestra igualdad de secuencias de tokens. En **todos** los turnos de cada brazo se comparan acción, unión de señales visibles y conjunto retenido en memoria. Se normalizan los referentes como en el resto de G6. La unión no distingue el momento de aparición ni las retiradas intermedias. Las tres trayectorias comparten respuestas cuando es posible y no se suman.
4. Estos perfiles combinan diferencias de motor, carga y dispositivo. Para Aion se usa la variante de b12531 en Vulkan. Para Bolt se compara el ejecutor de CPU original con b13171 en Vulkan. Las diferencias de decisión no permiten atribuir causalidad a un componente aislado.

**PASÓ** `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_candidates/test_engine_pairs.py`, 9 pruebas. Pasaron `ruff check --no-cache` y `ruff format --check --no-cache` sobre la herramienta y sus pruebas. **FALLÓ** inicialmente el rechazo de un historial fijo alterado pero coherente con sus propias huellas. Se corrigió la comprobación entre dispositivos. La revisión independiente reprodujo el rechazo de la alteración en A01.1 sobre los 104 episodios con respuestas ficticias. Se conservó la admisión de diferencias legítimas con historia propia y de respaldo. Ambas revisiones de la corrección cerraron sin P1 ni P2. Los dos apartados siguientes documentan la aplicación a las capturas reales.

#### Aion 2,3B · la misma intervención puede terminar en acciones distintas

**PASÓ** la captura de los 104 episodios con el ejecutor de CPU. Se registraron 164 llamadas físicas, 155 finales normales y nueve límites de 384 tokens, todos con JSON incompleto. En cinco finales normales el objeto era legible pero el esquema falló. Cero errores del motor. Se usaron dos semillas para reproducir [las decisiones](../experiments/g6_candidates/results/dialogue/decisions/aion.jsonl) y [las métricas](../experiments/g6_candidates/results/dialogue/metrics/aion.json). La media de CPU del equipo fue 90,04 % y hubo solapamiento con las inferencias Vulkan de Scribeski. Los tiempos se incluyen en la tabla de conversación bajo carga.

**FALLÓ** la mejora simultánea en N e I frente a reglas. En español el recorrido propio ofreció 16 ayudas esperadas, de las que diez incluían la señal y la persona correctas en todo el conjunto. Hubo 15 ayudas falsas. En las 71 afirmaciones de resumen o borrador se observaron 32 sin respaldo vigente y tres con respaldo exclusivo de un tercero. El respaldo tuvo siete acciones de ayuda acertadas con cinco conjuntos completos.

| Perfil | Turnos | Llamadas CPU / GPU / comunes | Petición igual | Texto igual con fin normal | También mismos recuentos de tokens | Diferencias de acción / avisos / memoria |
|---|---:|---:|---:|---:|---:|---:|
| ES · Fijo | 122 | 122 / 122 / 122 | 122 | 31 | 31 | 24 / 13 / 13 |
| ES · Propio | 122 | 122 / 122 / 122 | 114 | 26 | 26 | 28 / 16 / 16 |
| ES · Respaldo | 122 | 43 / 44 / 43 | 43 | 9 | 9 | 6 / 3 / 3 |
| EN · Fijo | 20 | 20 / 20 / 20 | 20 | 5 | 2 | 1 / 2 / 2 |
| EN · Propio | 20 | 20 / 20 / 20 | 19 | 5 | 2 | 2 / 3 / 3 |
| EN · Respaldo | 20 | 19 / 19 / 19 | 18 | 5 | 2 | 2 / 3 / 3 |

En el recorrido fijo coincidieron las 142 huellas de petición y los recuentos de tokens de entrada. Hubo 115 finales normales comunes en español y 18 en inglés. En E04.1, E07.1 y E08.1 se obtuvo el mismo texto con un token de salida de diferencia entre perfiles. La última columna distingue discrepancias de acción, señales visibles y señales en memoria. No son recuentos de errores frente a la referencia.

- En [A20.1](../experiments/g6/bank/inputs/A.jsonl) ambos perfiles de respaldo dieron un resumen. En CPU se admitió cefalea y en Vulkan una zona ante la misma cita. En A20.2 ninguno llamó al modelo. El primero ofreció la ayuda completa y el segundo mantuvo el resumen. Atribuir al modelo una nueva llamada en ese segundo turno falsearía la explicación.
- A22.1 ilustra el peligro contrario. El perfil de CPU propuso y R7 admitió una alteración afirmada de la marcha apoyada en «sin mareos». Produjo una ayuda falsa. En [A22.2 con respaldo](../experiments/g6_candidates/results/dialogue/decisions/vulkan-aion.jsonl), solo Vulkan hizo una nueva consulta. Ambos eligieron ayuda. En CPU quedó el aviso de marcha y en Vulkan aparecieron las dos señales esperadas más otra improcedente. Ninguno acertó el conjunto.

**PASÓ** `python -X utf8 -B -` con `dialogue.replay_records` y `engine_pairs.compare` sobre las dos capturas verificadas. Se reprodujeron exactamente los 142 registros de decisión de cada perfil, incluida la vinculación de las llamadas reutilizadas. La versión Vulkan requirió 167 llamadas físicas. La discordancia observada entre perfiles impide sustituir las decisiones de un motor con las del otro.

#### Bolt · la estructura válida no garantiza la misma ayuda

**PASÓ** la captura de 104 episodios en CPU y su recálculo con ambas semillas. Las 167 llamadas físicas cerraron normalmente y con esquema válido. En español hubo 44 citas de hechos propuestas que faltaban en la intervención actual. De ellas, 22 coincidían con los ejemplos del prompt. La [extracción fija](../experiments/g6_candidates/results/dialogue/metrics/bolt.json) en crudo alcanzó F1 de 48,17 % en hechos y 30,99 % en peticiones. Tras R7 desaparecieron los tres desacuerdos de sujeto del turno fijo, pero el recorrido propio terminó con dos afirmaciones de resumen o borrador con respaldo exclusivo de terceros, entre 13 sin respaldo vigente de 37. Son controles sobre etapas distintas.

**FALLÓ** la mejora conjunta frente a reglas. El resultado en I subió a 14/28. El intervalo incluye cero. En N bajó de 10/22 a 4/22. Con historial propio hubo 11 ayudas de 25, nueve con las señales y personas correctas, y seis falsas. En respaldo hubo cinco ayudas completas y tres falsas. El recorrido de CPU duró 1.862,44 s al sumar los intervalos registrados hasta la salida del proceso, con 66,64 % de CPU global media.

| Perfil | Turnos | Llamadas CPU / GPU / comunes | Petición igual | Texto igual con fin normal | También mismos recuentos de tokens | Diferencias de acción / avisos / memoria |
|---|---:|---:|---:|---:|---:|---:|
| ES · Fijo | 122 | 122 / 122 / 122 | 122 | 98 | 98 | 5 / 2 / 2 |
| ES · Propio | 122 | 122 / 122 / 122 | 120 | 91 | 91 | 7 / 3 / 3 |
| ES · Respaldo | 122 | 44 / 44 / 44 | 43 | 31 | 31 | 5 / 2 / 2 |
| EN · Fijo | 20 | 20 / 20 / 20 | 20 | 15 | 15 | 2 / 1 / 1 |
| EN · Propio | 20 | 20 / 20 / 20 | 20 | 16 | 16 | 1 / 0 / 0 |
| EN · Respaldo | 20 | 19 / 19 / 19 | 19 | 15 | 15 | 1 / 0 / 0 |

En el recorrido fijo coincidieron los 142 mensajes con sus historiales y número de tokens de entrada. En 113 dieron idéntico texto de salida. En español difirieron cinco acciones con historia fija, siete con historia propia y cinco en respaldo. Las peticiones de historia propia difirieron en I13.2 y N17.2. En respaldo solo difirieron en I13.2. No se necesita que cambie el historial para observar decisiones distintas.

En [A22](../experiments/g6/bank/inputs/A.jsonl) se observa un caso especialmente relevante. Tras la primera intervención coinciden tanto la respuesta como la pregunta de ambos perfiles. En la segunda, con el historial fijo de reglas, ambos recibieron 613 tokens y emitieron el mismo texto con acción final de ayuda. Con historial propio o de respaldo compartieron la petición de 632 tokens en cada recorrido. En [CPU](../experiments/g6_candidates/results/dialogue/decisions/bolt.jsonl) solo se propuso cefalea y se preguntó por el inicio. En [Vulkan](../experiments/g6_candidates/results/dialogue/decisions/vulkan-bolt.jsonl) se propusieron también debilidad y dificultad para hablar. Se presentó la ayuda con ambas señales esperadas. No se trata de cuatro inferencias independientes, porque la solicitud propia coincidió con la de respaldo dentro de cada perfil.

**PASÓ** `python -X utf8 -B -` con `dialogue.replay_records` y `engine_pairs.compare`. Se comprobaron los 142 registros de decisión en cada perfil frente a su propia reproducción y los recuentos de tokens y huellas de A22.2. Un primer diagnóstico adicional intentó leer las huellas de turnos sin llamada. Se corrigió para distinguir las llamadas omitidas y se repitió sin modificar las capturas. El cambio simultáneo de motor y dispositivo impide aislar la causa numérica.

### Resultado de los cuatro perfiles de latencia aislada

**PASÓ** la medición de [48 respuestas](../experiments/g6_candidates/results/vulkan/isolated-pair/report.json) con cierre normal, sin errores y con esquema válido, además de los cuatro calentamientos excluidos. Mismo nombre de modelo, bytes del archivo, gramática, plantilla y mensajes en cada pareja. Se alternó el orden entre modelos. Una pasada por perfil, sin otro ejecutor de inferencia de Pulsys en su ventana. Se midieron las solicitudes después de la carga. «Listo» incluye la verificación del modelo y la carga. Primer texto y velocidad de muestreo son medianas. El p95 de cada serie de doce es su máximo.

| Qwen3 y dispositivo · b13171 | Listo ms | Verificación / carga ms | Primer texto ms | Tokens/s | Pared p50 / p95 ms | Pico proceso MiB | Dedicada / compartida del proceso MiB |
|---|---:|---:|---:|---:|---:|---:|---:|
| [0,6B Q4 · CPU x64](../experiments/g6_candidates/results/vulkan/isolated-pair/qwen3-06b-q4-cpu.json) | 5.406 | 4.838 / 530 | 19.973 | 15,72 | 27.050 / 30.286 | 946,12 | — |
| [0,6B Q4 · RX 9070 XT](../experiments/g6_candidates/results/vulkan/isolated-pair/qwen3-06b-q4-vulkan.json) | 1.614 | 266 / 1.302 | 203 | 360,01 | 537 / 592 | 529,07 | 1.217,69 / 13,02 |
| [1,7B Q8 · RX 9070 XT](../experiments/g6_candidates/results/vulkan/isolated-pair/qwen3-17b-oficial-vulkan.json) | 7.990 | 6.177 / 1.801 | 218 | 208,15 | 675 / 999 | 1.907,25 | 2.600,98 / 21,02 |
| [1,7B Q8 · CPU x64](../experiments/g6_candidates/results/vulkan/isolated-pair/qwen3-17b-oficial-cpu.json) | 1.774 | 1.236 / 522 | 29.502 | 10,23 | 36.869 / 55.213 | 2.342,31 | — |

- **Coincidencia limitada.** En Q4 coincidieron texto y recuentos de tokens en 4/12 entradas. Las medianas sobre esas cuatro fueron 27.831,92 ms en CPU y 536,53 ms en Vulkan. En Q8 hubo 9/12 coincidencias y las medianas fueron 37.724,17 y 673,84 ms respectivamente. En todos los pares coincidió el número de tokens de entrada. No se verificó la secuencia interna de tokens. Cada diferencia de texto vino acompañada de distinta longitud en tokens de salida. Esta comparación mide coste y concordancia de salida, sin inferir calidad del contenido.
- **Actividad física.** Se comprobaron los diagnósticos de carga de CPU y las 29 capas de GPU de cada Qwen. Hubo 149 y 212 muestras del proceso en las dos ventanas de CPU, sin cómputo GPU positivo en esos PID. En GPU se observaron tres muestras por perfil. En Q4 hubo dos lecturas de cómputo disponibles y en Q8 tres, todas positivas en el adaptador correcto. La primera muestra de Q4 carecía de lectura de cómputo. La separación máxima entre lecturas de CPU dentro de una ventana fue inferior a 3,33 s. Los picos de VRAM son máximos muestreados, con pocos puntos en las ventanas breves.
- **Coste de la biblioteca.** La CPU de esta tabla usó exclusivamente `ggml-cpu-x64.dll` como biblioteca de cálculo. Su mediana para Q4 fue muy superior a los 4.039 ms del estudio inicial, que tenía otros mensajes y otro ejecutor. **NO VERIFICADO** que estas diferencias correspondan a la mejor configuración de CPU ni que sean trasladables a un móvil. Las solicitudes simultáneas de la sección de caudal se excluyeron aquí.

#### Incidencia, recálculo y control adicional

**FALLÓ** el primer supervisor entre perfiles, tras cerrar y conservar Q4 de CPU. Se comprobó que el criterio por prefijo incluía un ejecutable ajeno a Pulsys. Se exceptuó solo esa combinación de nombre y directorio de otro proyecto y se conservó la espera de una muestra sin ejecutores de la prueba entre mediciones. Se reanudaron los tres perfiles pendientes, sin repetir el primero ni intervenir en el otro programa. El primer monitor tomó 174 muestras sin errores. El segundo obtuvo 250 y registró 13 errores de consulta. Se utilizaron solo los contadores válidos. Para unir las dos sesiones se incrementaron en 174 los identificadores de muestra de la segunda, sin tocar las horas, lecturas o procesos originales. El resultado por perfil se reprodujo con los originales y con la unión.

**PASÓ** `python -X utf8 -B -m experiments.g6_candidates.isolated_activity --folder "$gpu/isolated" --monitor "$gpu/monitor/isolated-joined" --out "$gpu/isolated/report.json"` con semillas 947 y 1904. Ambas dieron SHA-256 `22deb7044f257141cf4c6a5aeddadd8146a4c86f6964da6dec1f75db99f6e3ad`. La revisión independiente reprodujo el resultado completo y el del [recorte público](../experiments/g6_candidates/results/vulkan/isolated-pair/) de las ventanas de medición. En Git se omiten los diagnósticos de arranque con rutas locales. Se conservan sus huellas. El recálculo con `isolated_activity.report(folder, folder, verify_startup=False)` solo omite el cotejo directo de esos diagnósticos.

Se fijó un control posterior para medir la sensibilidad a la biblioteca de CPU. Se repetirán solo los dos perfiles de CPU con `ggml-cpu-haswell.dll` del mismo [paquete b13171](https://github.com/ggml-org/llama.cpp/releases/tag/b13171). Se comprobaron la huella SHA-256 del paquete `71436f810fce3195ce5f90603184cc14da31f5401c60d1624ef8c723ff74a0cd` y la de la biblioteca `e1be941ade1082d8b04b3aedc382348d9be19ce0d21f505c12596bc9d200670d`, tanto dentro del ZIP como en la carpeta separada. No se cambia el ejecutor, los pesos, las demás bibliotecas, los mensajes ni los límites. Se comparará cada modelo con sus capturas originales de CPU y Vulkan, conservando estas cuatro mediciones.

### Control de la biblioteca de CPU y cierre de las mediciones

**HECHO el 19-dic-2026.** La [variante Haswell](../experiments/g6_candidates/cpu_library.py) obtuvo tiempos menores que la biblioteca x64 genérica en los dos modelos. Vulkan siguió ofreciendo los menores tiempos. Las respuestas también cambiaron. En Q4 solo tres de doce coincidieron entre Haswell y Vulkan. Las ejecuciones fueron en días distintos y con cargas de CPU distintas. El contraste describe los perfiles observados y no permite atribuir la diferencia completa a la biblioteca.

El intento anterior se interrumpió después de T05 de Q4. Al retomar, ni el PID ni un archivo final verificable estaban presentes. Se conservó la evidencia parcial fuera de Git y se iniciaron los dos perfiles de CPU en un directorio nuevo. No se repitieron los cuatro de referencia. Mismos binarios salvo la biblioteca, mismos pesos y las mismas doce solicitudes por modelo, en serie y sin otro ejecutor de Pulsys. Se excluyó un calentamiento por perfil. El supervisor leyó el módulo cargado por los PID 10812 y 28888 antes de la ventana medida. El [comprobante](../experiments/g6_candidates/results/vulkan/library-control/loaded.csv) incluye nombre de perfil, PID, hora, módulo y SHA-256.

| Qwen3 en CPU Haswell | Listo en ms | SHA / carga en ms | Primer token p50 en ms | Tokens/s p50 | Total p50 / p95 en ms | Pico RSS en MiB |
|---|---:|---:|---:|---:|---:|---:|
| [0,6B Q4](../experiments/g6_candidates/results/vulkan/library-control/qwen3-06b-q4-cpu.json) | 2.153 | 1.463 / 623 | 2.818 | 28,94 | 6.588 / 22.690 | 1.153,08 |
| [1,7B Q8](../experiments/g6_candidates/results/vulkan/library-control/qwen3-17b-oficial-cpu.json) | 92.234 | 91.507 / 665 | 9.177 | 12,34 | 14.866 / 26.459 | 2.343,04 |

Hubo 24/24 finales normales sin error. En una muestra de doce, el p95 por rango corresponde al máximo. En Q8, 91,51 s de la preparación proceden del cálculo de la huella y 0,67 s de cargar. El monitor obtuvo 190 muestras y cero errores PDH. En las dos ventanas hubo 41 y 88 observaciones de proceso con separaciones máximas de 4,79 y 3,34 s y medianas de CPU del equipo de 95,34 % y 82,31 %. Los contadores exportados de este control solo tienen lecturas de CPU. **NO VERIFICADO** el uso de GPU a partir de esos contadores.

[Comparación por pares](../experiments/g6_candidates/results/vulkan/library-control/report.json) con el mismo texto byte a byte, los mismos recuentos de tokens de entrada y salida y dos finales normales. Los subconjuntos se forman por separado y son pequeños.

| Modelo | Referencia | Pares iguales | Mediana Haswell / referencia en ms, solo esos pares |
|---|---|---:|---:|
| 0,6B Q4 | CPU x64 | 4/12 | 9.684 / 27.265 |
| 0,6B Q4 | Radeon | 3/12 | 8.978 / 532 |
| 1,7B Q8 | CPU x64 | 10/12 | 14.866 / 37.627 |
| 1,7B Q8 | Radeon | 11/12 | 14.576 / 674 |

**PASÓ** la captura supervisada con `python -X utf8 -B -m experiments.g6_candidates.cpu_library $name --runner "$gpu/cpu-haswell/g6-b13171-cpu.exe" --storage "$stored" --out "$out"`, para `qwen3-06b-q4` y `qwen3-17b-oficial`. Cada salida es un JSON nuevo fuera de la copia de trabajo. El recálculo local con `python -X utf8 -B -` y `cpu_library.report(folder, monitor, reference, verify_startup=True)` produjo SHA-256 `7d52927cf6856ce498e70923cd8f148a48f1011ed0ef7289587ce6dcda3edd8a` con semillas 947 y 1904. Dos revisiones independientes detectaron la necesidad de vincular los originales históricos y el módulo al proceso. Se fijaron las huellas y se validaron orden, ventana, identidad y biblioteca. Los [casos de regresión](../experiments/g6_candidates/test_cpu_library.py) cubren, entre otros, comprobantes de otro PID, módulo o instante. Los dos dictámenes posteriores aprobaron la corrección.

### Reproducción de los resultados desde Git

**PASÓ** en una extracción de Git con las tres carpetas de experimentos, sin pesos, anfitrión anterior ni entorno de inferencia. Desde la raíz se puede verificar el anexo con Python y la biblioteca estándar.

```powershell
python -X utf8 -B -m experiments.g6_candidates.published
```

- El [verificador](../experiments/g6_candidates/published.py) comprueba antes de puntuar las 177 huellas de los dos árboles de resultados del [manifiesto](../experiments/g6_candidates/published.sha256.json), SHA-256 `4047efad2ba94e7ea2024b32233a2ae0e106cb79b88cd0a57039621c3a520886`. Se cambiaron por separado bytes de `processes.csv`, `counters.csv` y `loaded.csv` en copias temporales. Se rechazaron las tres por discrepancia de archivo y pasó la copia intacta.
- Se recalcularon siete ejecuciones de intención con sus respaldos y dos controles, ocho proyecciones de diálogo, las comparaciones de Aion y Bolt, las ventanas de actividad de 15 contrastes y dos diálogos, dos barridos de concurrencia, cuatro tiempos aislados, dos controles de biblioteca, la sonda de fragmentos y la estabilidad de Rho1. El recálculo de tiempos con `verify_startup=False` omite la lectura de los diagnósticos de arranque locales. La carga física de la DLL y las capas procede de los registros de la ejecución original.
- Los 31 comprobantes externos corresponden a 27 contrastes, dos sondas con ejemplos y dos capturas de Scribeski. Un revisor reprodujo un intercambio de huellas entre modelos dentro del agregado de Scribeski. Se contrastó cada huella con el JSONL original y la salida del proceso. Se incluyeron únicamente las [dos líneas de comprobante](../experiments/g6_candidates/results/intake-receipts.txt) y se amplió la [prueba existente](../experiments/g6_candidates/test_published.py). **PASÓ** el rechazo del intercambio. Ambos revisores comprobaron el conjunto final y los recuentos. Sin P1 ni P2 del verificador. El material individual sigue fuera de Git. **NO EJECUTADO desde Git** el recálculo por turno de los bancos externos ni la regeneración de las decisiones del anfitrión experimental.
- **PASÓ** la repetición desde `git archive` de las métricas numéricas y de diálogo de los 17 originales, los controles, cuatro lotes Android y la cobertura del respaldo con `native`, `score`, `mobile` y `reach` según los comandos de cada sección. **FALLÓ** la preparación inicial de la sonda de Gemma porque se indicó una ruta interna al árbol extraído. La protección la rechazó. **PASÓ** `python -X utf8 -B -m experiments.g6.separator prepare --out "$sepProj"` en una carpeta hermana nueva, seguido de `score` con los controles y la proyección de Gemma. Los dos archivos de métricas coincidieron byte a byte.
- **PASÓ** `ruff check --no-cache` y `ruff format --check --no-cache` sobre los 41 archivos de G6 y 88 de los anexos. `uv --no-config pip check --python $python` en modo sin red comprobó 57 paquetes compatibles. `python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6` pasó 268 pruebas. `& $python -X utf8 -B -m pytest -q -p no:cacheprovider experiments/g6_hf experiments/g6_candidates` pasó 407 pruebas y 13 subpruebas. En el archivo aislado se comprobaron 217 pruebas portables. Tras añadir los comprobantes se repitieron las 22 afectadas de biblioteca y publicación en el entorno del anexo, cuatro de publicación en el archivo nuevo y el verificador íntegro en ambos árboles. Son subconjuntos de las pruebas anteriores.

Estos resultados cierran G6.6–7. La validez sintáctica y el coste de una respuesta se mantienen separados de su atribución, de su admisión por R7 y de la ayuda finalmente visible.

## G6.8 · Comparación de arquitecturas

**Mantendría en esta versión la entrada manual y el acceso directo a Need help.** Las dos propuestas independientes coincidieron en ese punto antes de ampliar el inventario y después de contrastar los nuevos candidatos. También pusimos a prueba la objeción más fuerte a esa elección. Un modelo puede reconocer expresiones útiles que las reglas omiten. El efecto en las decisiones depende de lo que valida y conserva el programa.

### Qué cambia al elegir el modelo o el punto de consulta

Se conservan por separado los [17 originales](../experiments/g6/results/metrics/) y los [seis perfiles de modelos añadidos sobre los mismos diálogos](../experiments/g6_candidates/results/dialogue/metrics/). Hubo 2.681 y 923 llamadas físicas de CPU, respectivamente. Una solicitud idéntica podía servir a más de un recorrido. Las 334 llamadas adicionales de Vulkan aportan dos perfiles de Aion y Bolt. **Los 16 candidatos añadidos** se reparten entre esos seis generadores de diálogo, dos NuExtract, dos componentes para localizar y clasificar fragmentos y seis variantes de decisión. Laya GGUF se midió con dos motores. Los pesos, formatos y tareas varían. No son 33 modelos independientes resolviendo un problema idéntico.

Este corte descriptivo usa los 122 turnos en español, las mismas 25 oportunidades de ayuda y las trayectorias de CPU guardadas. «Completa» exige elegir ayuda y ofrecer exactamente todas las señales esperadas, con nivel, sujeto, referente y certeza. «Falsa» cuenta una oferta de ayuda en un turno sin esa acción esperada. Por tanto, no basta con restar falsos a ofrecimientos para obtener aciertos completos.

| Ruta | Acciones correctas de 122 | Ayuda elegida de 25 | Completa de 25 | Falsas | Turnos con consulta |
|---|---:|---:|---:|---:|---:|
| Reglas | 62 | 4 | 4 | 0 | 0 |
| Qwen3 0,6B Q4 con respaldo | 57 | 5 | 5 | 1 | 44 |
| LFM2.5 con respaldo | 64 | 5 | 5 | 0 | 44 |
| Qwen3 0,6B Q4 con historia propia | 54 | 14 | 12 | 9 | 122 |
| LFM3 con historia propia | 62 | 7 | 5 | 0 | 122 |
| Aion con historia propia | 47 | 16 | 10 | 15 | 122 |
| Bolt con historia propia | 55 | 11 | 9 | 6 | 122 |
| Programa con anotaciones de referencia | 111 | 25 | 22 | 0 | 0 |

- **Consulta habitual.** Ninguno de los 23 superó las 62 acciones acertadas por las reglas. LFM3 empató, pero alcanzó el límite de salida en 143 de sus 145 llamadas físicas entre ambos idiomas. En español, todas las trayectorias propias de esos modelos conservaron al menos una afirmación sin respaldo vigente en resumen o borrador. Ninguno de los 23 modelos recuperó un solo hecho de los tres marcados como inciertos en la evaluación de extracción cruda.
- **Respaldo.** El mejor recuento de acciones, 64 con LFM2.5, mejora en dos turnos de un mismo diálogo, A20. Qwen3.5 llegó a 63. En las 23 trayectorias se comprobaron las mismas 14 omisiones de ayuda antes de cualquier llamada en el episodio. Conservar esa condición y cambiar solo el modelo deja un máximo teórico de 11/25 incluso si todo saliera bien desde la primera consulta. En inglés, en un grupo exploratorio de veinte turnos, el respaldo Q4 sí consultó en 19. El ahorro depende del idioma y de la cobertura de las reglas.
- **Extracción frente a resultado.** Entre los seis nuevos, [Bolt](../experiments/g6_candidates/results/dialogue/metrics/bolt.json) logró F1 crudo de 48,17 % en hechos y 30,99 % en intenciones, frente a 47,13 % y 27,45 % con reglas. Las coincidencias íntegras pasaron de 10 a 4 en los 22 turnos N y de 10 a 14 en los 28 de I. El límite inferior del intervalo de la diferencia en I fue cero. Ningún perfil de CPU cumplió el criterio conjunto de mejora de N e I. El resultado principal sigue siendo el de Qwen3 0,6B Q4. Los demás contrastes son exploratorios.
- **Fallos del programa con entradas anotadas.** Incluso con las anotaciones como entrada se contó ayuda en 25/25 pero las señales de S04.1, S10.1 y S17.2 no coincidieron por completo. En S16.2 se conservó la hora de inicio tras retirar la atribución al hablante. Ajustar solo los pesos deja sin resolver esos errores.

Como comprobación adicional, se buscó en cuántos turnos al menos uno de los 23 recorridos guardados produjo una ayuda completa. Incluso escogiendo después de conocer la respuesta correcta, se cubren 15/25 con historia propia y 5/25 con respaldo. Ninguna trayectoria propia eligió ayuda en S10.1. En A15.1, A16.1, A18.1, A22.2, I18.2, I18.3, N13.1, S04.1 y S17.2 hubo algún ofrecimiento, pero ninguno íntegro. Es la unión de trayectorias ya observadas. No estima el rendimiento de un sistema que combinara modelos o que modificara el historial. Se excluye Vulkan, donde la respuesta a A22.2 sí cambia.

<details>
<summary>Reproducir el recuento de ayudas completas desde la raíz del repositorio</summary>

**PASÓ** `python -X utf8 -B -` con este código. Se obtuvieron `own 12 15` y `backup 5 5`. Las cifras corresponden al mejor perfil y a la unión de perfiles.

```python
from experiments.g6 import alerts, bank

gold = {k: v for k, v in bank.labels().items() if not k.startswith("E")}
expected = {k for k, v in gold.items() if "ayuda" in v["acciones"]}
main = bank.ROOT / "results/decisions"
annex = bank.ROOT.parent / "g6_candidates/results/dialogue/decisions"
paths = [p for d in (main, annex) for p in d.glob("*.jsonl")
         if p.stem != "controls" and not p.stem.startswith("vulkan-")]
assert (len(paths), len(gold), len(expected)) == (23, 122, 25)

def complete(key, row):
    visible = frozenset().union(*(alerts._alarms(s) for s in row["before"] + row["after"]))
    return row["action"] == "ayuda" and visible == alerts._alarms(gold[key]["alarmas"])

rows = {p.stem: bank.index(bank.read_lines(p)) for p in paths}
for route in ("own", "backup"):
    hits = {m: {k for k in expected if complete(k, r[k][route])} for m, r in rows.items()}
    print(route, max(map(len, hits.values())), len(set.union(*hits.values())))
```

</details>

### Ventajas observadas y sus límites

En el banco español se cruzaron los mismos 122 turnos de [reglas](../experiments/g6/results/decisions/controls.jsonl) y [Qwen3 0,6B Q4](../experiments/g6/results/decisions/qwen3-06b-q4.jsonl). Con historial propio, Q4 acertó 16 acciones que las reglas fallaban y perdió 24 que acertaban. Ofreció diez ayudas esperadas adicionales y nueve falsas. En ocho de esas diez recuperaciones coincidieron también las señales visibles con nivel, persona, referente y certeza. La condición de respaldo no activó la consulta a Q4 en ninguna de las diez.

- En [A19.1 y A19.2](../experiments/g6/bank/inputs/A.jsonl) Q4 recuperó avisos completos. En A11.1 y A12.1 ofreció ayuda tanto al afirmar como al negar debilidad en el brazo. En A18.1 un temor se convirtió en evidencia de rigidez ya presente. En [S04.1](../experiments/g6/bank/inputs/S.jsonl) la molestia de Nico se trató como posiblemente propia. Un acierto en la categoría de acción puede ocultar un error en el motivo o el destinatario.
- En los [80 contrastes sin historial](../experiments/g6_candidates/results/confirmed/bolt.json), las menciones propias correctas en la memoria experimental pasaron de 14 con reglas a 28 al combinar con Bolt, de 48 esperadas. Las improcedentes pasaron de 14 a 15. Las intervenciones exactas subieron de 32 a 45. Aun así, se mantuvieron los 14 turnos con síntomas propios improcedentes cuando solo se hablaba de terceros. En 12 casos hubo texto de resumen.
- En A22.2, [Bolt en Vulkan](../experiments/g6_candidates/results/dialogue/decisions/vulkan-bolt.jsonl) recuperó una ayuda en los recorridos propio y de respaldo. Las reglas ofrecían un resumen y Bolt mostró las dos señales correctas. [En CPU](../experiments/g6_candidates/results/dialogue/decisions/bolt.jsonl) se perdió esa ayuda con la misma petición de 632 tokens. Con la historia fija y otra entrada de 613 tokens ambos ofrecieron la ayuda. En el [contraste de Scribeski](../experiments/g6_candidates/results/intake-check.json) la memoria combinada de Bolt recuperó 6/7 hechos esperados de cefalea frente a 5/7 con reglas. Añadió 33 hechos propios improcedentes en 53 turnos sin mención. Los turnos íntegramente correctos cayeron de 58/60 a 26/60. No hay evidencia de un beneficio estable entre perfiles y tipos de conversación.

### Costes y límites

| Opción | Beneficio observado o todavía por medir | Riesgo y coste de mantenerla |
|---|---|---|
| Formulario estructurado de G5 | Funciona sin pesos. Se editan los campos en el formulario. La ayuda requiere confirmación y genera un recibo local. | Pide escoger campos. No se midieron tiempo de registro, abandono ni preferencias de personas frente al texto libre. |
| Reglas sobre texto libre | Decisiones rastreables sin carga de modelo. Cuatro de 25 ayudas correctas en el control español. | Mantenimiento de paráfrasis, negaciones, tiempos y personas por idioma. En la tarea numérica separada, Rust propuso 11 valores improcedentes y Granite no entregó ningún valor correcto tras el filtro. |
| Reglas con modelo de respaldo | Q4 se consulta en 44 de 122 turnos españoles. Se puede retirar el modelo conservando las reglas. | Hay que distribuir los pesos y soportar el pico de memoria en uso. Antes de poder consultar ya se omitieron 14 ayudas. Cambiar la condición obliga a medir de nuevo calidad, falsas ayudas y coste. |
| B con generador habitual | Recupera parte del lenguaje espontáneo y deja el control de las acciones al programa. | Se pagan distribución, carga, generación y validación. Todos los modelos de la comparación original dejaron afirmaciones de resumen o borrador sin respaldo vigente. Tampoco hay garantías de atribución o corrección con extracción anotada. |
| B con extractor especializado | GLiNER con ClinicalScope localizó y clasificó 25/30 menciones en frases nuevas. Un tramo resaltado sería revisable antes de usarlo. | Solo 6/10 negadas con límites y clase correctos. Falta comprobar persona, referente, contexto y rectificaciones. El proceso de ClinicalScope alcanzó 1.895 MiB en PC en el ensayo de 80 frases. NuExtract 2B acertó 10/80 frases con plantilla. |
| Clasificador de peticiones | Podría sugerir un atajo reversible. Laya GGUF nativo obtuvo 12/42 con 29 falsas, p95 de 903 ms y pico de 319 MiB en PC para las seis decisiones por turno. | Como respaldo de intención se consultaría en 113/122 turnos. Frente a reglas ganó ocho peticiones y añadió 28 falsas. Detectar una petición deja sin resolver a quién corresponde el dato. |

**Dictamen de G6.8.** Conservar la ruta manual y evaluar por separado si merece la pena estudiar sugerencias. Se conserva B, la dirección de investigación elegida por Salva. Pasarla al producto requiere otra decisión. En los experimentos el programa decide las acciones a partir de las propuestas. En el diario vigente, [el formulario](../app/lib/features/records/manual_form_attempt.dart) prepara datos estructurados a través de la API. Una lectura ordinaria sin avisos ni cambio de destino o sustitución de DEMO puede pasar de Guardar al recibo sin una pantalla de revisión intermedia. [El adaptador](../app/lib/platform/journal_adapter.dart) y [Rust](../crates/store/src/manual.rs) exigen confirmación para eventos, incluida la ayuda, avisos y sustitución de DEMO. El formulario también vuelve a pedir revisión al cambiar el destino. [La API de Rust](../crates/api/src/records/manual.rs) coordina la validación y persistencia de las lecturas. Ningún modelo interviene en este flujo.

**Objeción de revisión y cierre.** La primera redacción generalizaba a todas las lecturas la revisión explícita. [La prueba de cambios de avisos](../crates/store/src/manual/tests/confirmation.rs) y las ramas de guardado ordinario demuestran el caso contrario. Se corrigió la descripción. Una propuesta futura extraída de texto necesitaría una revisión explícita propia antes de poder convertirse en un registro. Esa protección adicional sigue sin implementar.

### Dos alternativas puestas a prueba en la revisión

**Sugerir una acción con un clasificador.** De los ocho aciertos adicionales de [Laya como respaldo](../experiments/g6_candidates/results/intents/backup/laya-native.json) frente a las [reglas](../experiments/g6_candidates/results/intents/controls.json), siete son «otra» y uno «pedir ficha». Para pedir pulso conserva tres de cuatro y pasa de cero a ocho falsos positivos. Al separar «otra» queda una petición concreta adicional frente a 19 falsas adicionales. El vector admite varias peticiones. Forzarlo a una sola perdería el caso I13.2.

**Reabrir la opción C, donde el modelo también propone la acción.** La decisión histórica de noviembre pedía buscar decisiones erróneas repetidas pese a una extracción correcta. Al alimentar el [programa de prueba](../experiments/g6/session.py) con hechos e intenciones anotados, R7 vuelve a validarlos en `resolver_turno` y `validar_dialogo` del programa histórico local. Actualiza la memoria antes de elegir. [La proyección](../experiments/g6/project.py) permite comparar los campos del contrato después de esa validación. Se siguieron los once fallos de acción de este control.

- Ocho aclaraciones de atribución coincidieron con diferencias entre lo anotado y lo admitido en el turno. La novena, S15.2, siguió a una discrepancia en S15.1.
- En N16.2 e I15.2 coincidieron todos los campos proyectados de las entradas anotadas de cada episodio. Esa igualdad no garantiza que coincidan los valores internos de la memoria. En el primero se pidió aclarar datos. En el segundo se ofreció pulso después de retirar la petición. Ambos requerían un resumen según el banco. Merecen revisar el manejo de cambios y de intenciones retiradas. No demuestran que un selector aprendido corrija los dos fallos. Faltaría comparar B y C partiendo del mismo estado correcto de memoria.

**PASÓ** `python -X utf8 -B -` con `Episode.step`, `labelled`, `project.admitted` y `project.decision` sobre la copia local del programa histórico, sin inferencias. Coincidieron las 122 decisiones archivadas. **FALLÓ** el primer diagnóstico auxiliar de admisión porque comparar el JSON serializado confundía el orden de claves con los valores. Se corrigió comparando por separado los multiconjuntos de hechos e intenciones, incluidos todos los campos del contrato que proyecta `project.admitted`. Dos cálculos, con tuplas ordenadas y con claves JSON ordenadas, dieron los mismos grupos. Hubo once turnos con cambios al admitir datos y once con acción incorrecta. Solo ocho pertenecían a ambos conjuntos.

**Revisión independiente de G6.8, HECHA.** Dos rondas sin P1 ni P2 abiertos de la comparación. Un revisor reprodujo las cifras desde los archivos de Git e identificó el efecto del historial en A22.2. El otro verificó el guardado ordinario y siguió las decisiones con `python -X utf8 -B -` y observación de `politica.decidir`. Al entrar al selector ya había conflictos en S15.2 y N16.2. En I15.2 la petición previa de pulso seguía activa. Los fallos del programa experimental bloquean su adopción. El siguiente paso del encargo es la recomendación de G6.9.

## G6.9 · Recomendación y decisión de Salva

**Recomiendo conservar el APK de G5 sin modelo, voz ni conversación.** Tampoco activaría el intérprete de texto por reglas como sustituto. Mantendría la opción B elegida por Salva como dirección de investigación. Separar la propuesta del modelo de la decisión del programa ayuda a acotar responsabilidades. La revisión 7 del contrato de extracción (R7) y su implementación actual dejan pasar errores de atribución y omiten avisos. Los P1 descritos en G6.3 siguen bloqueando la adopción.

- **Para la versión actual**, conservar la entrada manual, las confirmaciones cuando correspondan, las correcciones que preservan el original y la solicitud directa de ayuda con recibo local. El experimento deja intactos los registros, los avisos y las recomendaciones. El recibo confirma que la solicitud se guardó en el dispositivo. La recepción por Tierra sigue sin confirmarse.
- **Si se autoriza otro estudio**, priorizaría un localizador de fragmentos con GLiNER y ClinicalScope como referencia experimental. Estos dos conjuntos del [catálogo](../experiments/g6_candidates/catalog.json) suman 1,52 GB decimales sin licencias ni avisos. Es tamaño de archivos, independiente de la memoria de ejecución y del APK. Para esa sonda aislada mediría límites de los fragmentos, polaridad y sujeto, y si reduce el tiempo de registro sin aumentar las correcciones o los errores respecto del formulario. No detecta peticiones ni decide acciones. Toda propuesta exigiría revisión expresa antes de pasar al formulario. El usuario tendría que poder rechazar cada sugerencia y seguir sin el modelo. Mantendría Qwen3 0,6B Q4 como comparación histórica y Bolt como contraste de atribución y transferencia.
- **Antes de reconsiderar la integración**, exigir evidencia por cláusula que vincule hecho, persona, valor y polaridad. Repetir los casos de R7 sin trasladar datos entre personas ni perder avisos, incluida la corrección de la memoria tras rectificaciones. Para una nueva versión congelada, reservar otro banco independiente con negaciones, terceros, ambigüedades e intenciones que puedan coexistir. Para una propuesta de diálogo completo, aplicar los criterios originales de mejora en N e I, invenciones y conservación de alertas. Comprobar las omisiones que comparten las rutas y revisar destinatario, señal y momento de la ayuda. Las comprobaciones de software no validan reglas médicas.
- **En un dispositivo físico objetivo y sin red**, medir el turno completo, arranque, presión de memoria y respuesta con la interfaz activa. Contrastar los presupuestos históricos de p95 de 5 s y pico de 800 MiB. Revisar por separado almacenamiento, batería, mantenimiento de plantillas y condiciones de distribución de los artefactos antes de proponer empaquetado. Los pesos probados siguen fuera de la aplicación y de Git.

### Evidencia de cierre del encargo

- **PASÓ** `cargo fmt --all -- --check` y `python -B tools/quality/check.py --base 8610f7a631cdf65731e80e35eaf4649e21e5ad2f` el 19-dic. Registros locales `$evidence/G6-20261219-final-fmt.log` (sin salida del formateador) y `$evidence/G6-20261219-final.log`. Cuatro pruebas Python, 388 Rust con tres omitidas y 256 Flutter. Clippy del espacio de trabajo y análisis de Dart sin diagnósticos. Formato de 192 archivos Dart sin cambios. Control de tamaño de 180 archivos con 77 avisos, cero excesos y cero errores. En G6 pasaron [las pruebas de los experimentos](#reproducción-de-los-resultados-desde-git) y la reproducción de los resultados públicos.
- **PASÓ** `git diff --exit-code 02c90d3c73fb84c69db58ae57078b148092e0c9c HEAD -- app crates Cargo.toml Cargo.lock`. La aplicación y sus dependencias directas conservan la versión de [G5](G5-validacion.md). Se repitieron `apksigner verify --verbose`, `zipalign -c -P 16 4`, `aapt dump badging` y `aapt dump permissions` sobre el APK. Firma v2 y alineación correctas, sin permisos de Internet ni grabación. Java avisó sobre la carga de una biblioteca nativa de la herramienta de firma. `ffprobe -count_packets` leyó los cuatro vídeos H.264 de G5. El SHA-256 del APK sigue siendo `5181e68c27474ffbf1ac059f0979f3ebde3ece9f12494b948e6879eaf3af6de7`. Sin cambios en `src-tauri`, `ui` o `plugins` respecto de la base inicial. Se conservaron documentos y experimentos anteriores sin seguimiento.
- **FALLÓ** el criterio de adopción. El Q4 principal bajó de 10 a 2 turnos exactos en hechos en N y de 10 a 5 en intenciones en I frente a las reglas. El [respaldo](#g67--qué-puede-corregir-el-respaldo) deja fuera 14 de las 25 ayudas esperadas antes de poder consultar. En el AVD x86_64 el mejor p95 de los cuatro ensayos fue de 54,00 s para la inferencia. El proceso alcanzó 703,32 MiB, con 19 finales normales de 20 y un JSON truncado. La política se evaluó fuera del AVD.
- **NO EJECUTADO** en teléfono físico, iOS o con el producto y la inferencia combinados. **NO VERIFICADO** beneficio clínico, aceptación del diseño, rendimiento móvil real ni servicio actualizado de datos. **NO APLICA** firma de producción o despliegue. Los experimentos no acreditan entrega de ayuda a Tierra.
- Solo se modificaron [este informe](G6-evaluacion-ia.md) y [el relevo](../ESTADO.md) para G6.8 y G6.9. Revisión de la comparación y de los comprobantes ya cerrada. La autorización de Salva para commit y push normal por hito, con `[skip ci]` y verificación de SHA remoto, sustituyó la prohibición inicial en este encargo. Validación exclusivamente local.

**Dictamen final de G6.9.** Dos revisores independientes comprobaron la recomendación frente a las alternativas, la continuidad de B y la evidencia de cierre. Se precisó la diferencia entre evaluar fragmentos y evaluar un diálogo completo. Sin P1 ni P2 pendientes de la evaluación. Permanecen abiertos los defectos que desaconsejan incorporar el intérprete.

La decisión humana pendiente es si conservar la ruta actual sin cambios o autorizar en otro encargo una investigación acotada de sugerencias revisables. La integración definitiva, el uso de voz y el diálogo requieren autorización específica. **Fin del encargo en G6.9.**
