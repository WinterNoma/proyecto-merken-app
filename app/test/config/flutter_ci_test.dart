import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulsys/platform/generated/frb_generated.dart' show RustLib;

void main() {
  test('local Dart and Rust bindings describe the same bridge', () {
    final rust = File('../crates/bridge/src/frb_generated.rs')
        .readAsStringSync();
    final hashes = RegExp(
      r'^pub\(crate\) const FLUTTER_RUST_BRIDGE_CODEGEN_CONTENT_HASH: i32 = (-?\d+);',
      multiLine: true,
    ).allMatches(rust);
    expect(
      hashes,
      hasLength(1),
      reason: 'Missing or ambiguous Rust bridge hash',
    );
    expect(
      int.parse(hashes.single.group(1)!),
      RustLib.instance.rustContentHash,
    );
  });

  test('manual Flutter and Android files have no template instructions', () {
    for (final file in <String>[
      'pubspec.yaml',
      'android/app/build.gradle.kts',
      'android/app/src/main/AndroidManifest.xml',
    ]) {
      final content = File(file).readAsStringSync();
      expect(content, isNot(contains('TODO:')), reason: file);
      expect(content, isNot(contains('The following')), reason: file);
      expect(content, isNot(contains('To learn more')), reason: file);
    }
  });
}
