# G6 · Evaluación local de inteligencia artificial

**PARCIAL, en curso.** G6.1–3 recupera los experimentos y mide defectos reproducibles. El límite del encargo es la recomendación de G6.9. Sin integración, voz, entrenamiento, descargas ni cambios de producto. Solo datos sintéticos. Las señales del catálogo se puntúan como contrato de software. Su aplicabilidad clínica está **NO VERIFICADA**.

## G6.1 · Qué medía el trabajo anterior

Se contrastaron la decisión de arquitectura, el contrato de extracción, las últimas revisiones de Astra, Sol e Hydrogen, los informes de entrenamiento v2 y el piloto con los artefactos presentes. Son referencias locales anteriores al encargo sin seguimiento en Git. Se conservan sin cambios. Los archivos de G6 viven en [experiments/g6](../experiments/g6/).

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

**PASÓ** la comprobación SHA-256 y bytes de los 17 GGUF del [inventario](../experiments/g6/models.json), 13.169.473.248 bytes en total. Doce del piloto en `externo/`, más la base de control y cuatro exportaciones en `D:/Pulsys/gguf`. Sin publicar pesos. Qwen3 0.6B Q4_K_M ocupa 396.705.472 bytes, SHA-256 `ac2d97712095a558e31573f62f466a3f9d93990898b0ec79d7c974c1780d524a`. El control reexportado ocupa 484.219.744 bytes. El GGUF `space-health-base` se evalúa como base Qwen3 1.7B sin adaptador. Excluidos el entrenamiento de humo, voz y otros adaptadores.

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
