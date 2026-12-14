import 'dart:convert';
import 'dart:io';

import 'quality/boundaries.dart';
import 'quality/limits.dart';
import 'quality/metrics.dart';

const _folders = ['lib', 'test', 'integration_test', 'tool'];

void main(List<String> arguments) {
  if (arguments.length > 1 || !File('lib/app.dart').existsSync()) {
    stderr.writeln(
      'Desde app/ ejecuta dart tool/quality.dart [referencia-local]',
    );
    exitCode = 2;
    return;
  }
  try {
    final reference = _git([
      'rev-parse',
      '--verify',
      '--end-of-options',
      '${arguments.firstOrNull ?? 'HEAD'}^{commit}',
    ]).trim();
    final previousPaths = _git([
      'ls-tree',
      '-rz',
      '--name-only',
      reference,
      '--',
      ..._folders,
    ]).split('\x00').toSet();
    if (!previousPaths.contains('lib/app.dart')) {
      throw const FormatException('La referencia no contiene la app Flutter.');
    }
    final summary = _Summary();
    for (final path in _dartPaths()) {
      summary.inspect(
        path,
        previousSource: () => previousPaths.contains(path)
            ? _git(['show', '$reference:app/$path'])
            : null,
      );
    }
    summary.report(reference);
    if (summary.errors > 0) exitCode = 1;
  } on Exception catch (error) {
    stderr.writeln('No se pudo verificar la calidad local. $error');
    exitCode = 2;
  }
}

String _git(List<String> arguments) {
  final result = Process.runSync(
    'git',
    arguments,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  if (result.exitCode != 0) {
    throw ProcessException('git', arguments, '${result.stderr}');
  }
  return result.stdout as String;
}

List<String> _dartPaths() {
  final paths = <String>[];
  for (final folder in _folders) {
    for (final file in Directory(
      folder,
    ).listSync(recursive: true, followLinks: false)) {
      final path = file.path.replaceAll('\\', '/');
      if (file is! File || !path.endsWith('.dart')) continue;
      if (path.startsWith('lib/platform/generated/') ||
          path.startsWith('lib/l10n/generated/')) {
        continue;
      }
      paths.add(path);
    }
  }
  return paths..sort();
}

final class _Summary {
  int files = 0;
  int errors = 0;
  int warnings = 0;
  int existing = 0;

  void inspect(String path, {required String? Function() previousSource}) {
    final source = File(path).readAsStringSync();
    files++;
    if (path.startsWith('lib/')) {
      for (final issue in checkBoundaries(path, source)) {
        stderr.writeln('ERROR $issue');
        errors++;
      }
    }
    final current = measureDart(path, source);
    late final original = previousSource();
    late final baseline = original == null
        ? <Measurement>[]
        : measureDart(path, original);
    for (final measure in current) {
      final verdict = evaluate(measure);
      if (verdict == Verdict.pass) continue;
      if (verdict == Verdict.warn) {
        warnings++;
        stdout.writeln('AVISO ${_location(path, measure)}');
        continue;
      }
      final prior = baseline
          .where(
            (item) =>
                item.metric == measure.metric && item.symbol == measure.symbol,
          )
          .firstOrNull;
      final detail =
          '${_location(path, measure)} (máximo ${limits[measure.metric]!.maximum}, antes ${prior?.value ?? 'nuevo'})';
      if (evaluate(measure, previous: prior?.value) == Verdict.existing) {
        existing++;
        stdout.writeln('DEUDA $detail');
      } else {
        errors++;
        stderr.writeln(
          'ERROR $detail. Divide por responsabilidad antes de continuar.',
        );
      }
    }
  }

  String _location(String path, Measurement measure) =>
      '$path:${measure.line} ${measure.symbol} ${measure.metric.name}=${measure.value}';

  void report(String reference) {
    stdout.writeln(
      'Dart frente a $reference · $files archivos · $warnings avisos · '
      '$existing excesos previos · $errors errores',
    );
  }
}
