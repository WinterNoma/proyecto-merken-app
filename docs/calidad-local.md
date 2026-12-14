# Pulsys · Validación local

El coordinador registra la revisión base antes de repartir archivos. Al retomar, lee [el estado](../ESTADO.md) y [las reglas comunes](../AGENTS.md). Los comandos parten de la raíz.

## Preparación

Entorno comprobado en Windows con Flutter 3.50.0, Dart 3.14.0, Rust 1.96.0 con rustfmt y Clippy, Git, Python 3.14 y Ruff 0.15.10. Los SDK y dependencias deben estar disponibles en el equipo. El verificador busca Flutter en FLUTTER_ROOT, PATH o app/android/local.properties. Usa RUSTUP_TOOLCHAIN si está definido. Si faltan los paquetes Dart, desde app/ ejecuta `flutter --no-version-check pub get --offline` con el SDK local.

## Alternar entre pruebas y un APK Android

Con Flutter 3.50.0, el archivo generado de registro de complementos depende de la variante. Una prueba de integración incluye `IntegrationTestPlugin`. Gradle lo excluye en release. Al cambiar de variante, deja que Flutter regenere el registro. `--no-pub` también omite esa regeneración. Para trabajar desde la caché, comprueba antes que la resolución esté al día y que el lock se conserve. El registro se comparte entre variantes. Ejecuta los siguientes comandos de uno en uno desde `app/` con el SDK y los paquetes locales, sin otra compilación Flutter en el mismo árbol.

```powershell
$lockHash = (Get-FileHash -LiteralPath pubspec.lock).Hash
flutter --no-version-check pub get --offline
if ($LASTEXITCODE -ne 0 -or (Get-FileHash -LiteralPath pubspec.lock).Hash -ne $lockHash) { throw 'Revisar resolución local' }
dart pub check-resolution-up-to-date
if ($LASTEXITCODE -ne 0) { throw 'La resolución local aún no está actualizada' }
flutter --no-version-check build apk --release --target-platform=android-arm64,android-x64
```

La compilación desde la caché puede realizarse con el tráfico externo bloqueado. El proyecto empaqueta el puente para arm64-v8a y x86_64. Comprueba la salida con `aapt dump badging <apk>`, `apksigner verify --verbose --print-certs <apk>` y `zipalign -c -P 16 -v 4 <apk>` desde las herramientas Android del SDK. Al volver de release a pruebas en dispositivo, ejecuta de nuevo `flutter --no-version-check pub get --offline` antes de usar las pruebas con `--no-pub`. No edites el registrante a mano.

## Dos recorridos

```powershell
$base = git rev-parse HEAD
python -B tools/quality/check.py --quick --base $base
python -B tools/quality/check.py --base $base
```

Elige uno según el momento. Guarda la base al iniciar el encargo y reutiliza ese valor al cierre. Sin `--base` se compara con HEAD, útil solo si los cambios siguen sin confirmar. Una referencia inexistente o anterior a Flutter impide evaluar el cambio.

| Control | Rápido | Cierre local |
|---|---|---|
| Ruff, pruebas Python y dependencias Rust | Sí | Sí |
| Formato Rust | api y bridge | api y bridge |
| Clippy y pruebas Rust con lockfile y modo offline | api y bridge | workspace |
| Formato, análisis Dart estricto, fronteras y tamaño | Sí | Sí |
| Flutter sin resolver paquetes | Configuración y pruebas de calidad | Todo test/, incluidas las referencias visuales |

El primer fallo detiene la ejecución. La salida muestra el comando y el directorio. Comprueba aparte `cargo fmt --all -- --check` mientras se resuelve la deuda anterior. El recorrido rápido no sustituye la prueba del módulo editado.

Para cambios de puente añade regeneración controlada y verificación de ambos consumidores. La prueba de huellas solo comprueba que los dos generados coinciden. Para cambios visuales añade captura o golden. Desde app/ usa `flutter --no-version-check test --no-pub integration_test/pulse_flow_test.dart -d <dispositivo>` en un entorno de prueba. Anota sistema, ABI, red y si hubo reinicio real.

## Cómo interpretar los controles

- [Dart](../app/tool/quality.dart) analiza archivos manuales de lib, test, integration_test y tool, incluidos los nuevos. Omite generados de l10n y platform. Cuenta líneas físicas, anotaciones, constructores y callbacks. Los registros de grupos y main de pruebas quedan fuera del límite de longitud. La composición de widgets consume líneas pero no niveles de control.
- [Límites](../app/tool/quality/limits.dart) de archivo, función y anidamiento. AVISO desde 401, 51 y 4. Máximos de 600, 80 y 4. DEUDA identifica un exceso previo que no creció respecto de la misma ruta, símbolo y medida. ERROR señala un exceso nuevo o mayor. Un cambio de nombre o ruta puede exigir ya el límite. Los callbacks anónimos pueden depender del orden de aparición.
- [Dart](../app/tool/quality/boundaries.dart) revisa directivas directas y acceso a la plataforma. [Rust](../tools/quality/rust_boundaries.py) revisa dependencias directas de Cargo, incluidas las opcionales. La fachada puede usar SQLite en pruebas. Ninguno infiere todo el grafo transitivo.
- Rust mantiene los máximos configurados de 60 líneas por función, seis argumentos y cuatro niveles en api y bridge.

## Encargo y cierre

Para el encargo basta un bloque con objetivo, entradas y errores, responsable por ruta, recursos reservados, restricciones, casos existentes y condición observable de éxito. En el informe registra revisión local y cambios pendientes, evidencia por entorno, resultado y siguiente paso. Para cambios sin commit usa una huella de los archivos revisados.

Al objetar, registra ID, prioridad, ubicación, contraejemplo, impacto, prueba de cierre y dictamen. Por ejemplo, si dos lecturas comparten hora, ¿podría la tarjeta de B mostrar la evaluación de A? [El caso existente](../app/test/widgets/pages_recheck_test.dart#L10) varía el primer ID y comprueba ambas salidas. Para extenderlo a otro indicador, comprueba si basta parametrizarlo.

Si falta evidencia, conserva la duda. Si la entrega cambia, revisa el nuevo diff y repite las comprobaciones afectadas. Solo el coordinador consolida el resultado en el informe y actualiza el estado.
