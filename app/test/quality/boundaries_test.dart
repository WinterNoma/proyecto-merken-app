import 'package:flutter_test/flutter_test.dart';

import '../../tool/quality/boundaries.dart';

const _screen = 'lib/features/pulse/pulse_screen.dart';

void main() {
  test('UI can use the public contract, widgets and localization', () {
    expect(
      checkBoundaries(_screen, '''
        // import 'dart:io';
        import 'package:flutter/painting.dart';
        import 'package:flutter/services.dart';
        import '../../platform/pulsys_api.dart';
        export 'package:pulsys/l10n/generated/app_localizations.dart';
        part 'pulse_form.dart';
        final key = LogicalKeyboardKey.enter;
        final copy = Clipboard.setData(const ClipboardData(text: 'MethodChannel'));
      '''),
      isEmpty,
    );
    expect(
      checkBoundaries('lib/main.dart', '''
        import 'app.dart';
        import 'platform/device/app_environment.dart';
        import 'platform/rust_adapter.dart';
      '''),
      isEmpty,
    );
    expect(
      checkBoundaries('lib/platform/rust_adapter.dart', '''
        import 'dart:io';
        import 'package:flutter/services.dart';
        import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';
        import 'generated/api.dart';
        const channel = MethodChannel('native');
      '''),
      isEmpty,
    );
  });

  test('every conditional target is checked on its own line', () {
    final findings = checkBoundaries(_screen, '''
import 'pulse_format.dart'
    if (dart.library.io) '../../platform/device/rust_session.dart'
    if (dart.library.ffi) 'package:pulsys/platform/generated/api.dart';
export 'package:pulsys/platform/pulsys_api.dart'
    if (dart.library.io) 'dart:io';
''');
    expect(findings, [
      startsWith('$_screen:2 '),
      startsWith('$_screen:3 '),
      startsWith('$_screen:5 '),
    ]);
    expect(findings, everyElement(contains('Usa PulsysApi')));
  });

  test('only platform internals and startup can use native dependencies', () {
    for (final uri in [
      'dart:ffi',
      'dart:io',
      'package:flutter_rust_bridge/flutter_rust_bridge.dart',
      'package:sqflite/sqflite.dart',
      'package:pulsys/platform/rust_adapter.dart',
      'package:pulsys/design/../platform/generated/api.dart',
      'package:pulsys/Platform/RUST_ADAPTER.dart',
      'file:///C:/Pulsys/app/lib/platform/rust_adapter.dart',
    ]) {
      for (final path in [
        _screen,
        'lib/design/theme.dart',
        'lib/routing/app_shell.dart',
        'lib/platform/pulsys_api.dart',
        'lib/shared/native.dart',
      ]) {
        final findings = checkBoundaries(path, "export '$uri';");
        expect(findings, [contains(uri)], reason: path);
      }
    }
  });

  test('direct calls, prefixed constructors and channel types are native', () {
    const source = '''
import 'package:flutter/services.dart' as native;
import 'package:flutter/services.dart' show MethodChannel;
final method = MethodChannel('pulse');
const events = native.EventChannel('events');
native.BasicMessageChannel<String>? messages;
''';
    final findings = checkBoundaries('lib/shared/native.dart', source);
    expect(findings, [
      contains(':3 «MethodChannel»'),
      contains(':4 «EventChannel»'),
      contains(':5 «BasicMessageChannel»'),
    ]);
    expect(findings, everyElement(contains('Usa PulsysApi')));
  });

  test('parts and re-exports cannot reverse layer dependencies', () {
    const cases = {
      _screen: "part '../../platform/./device/../rust_adapter.dart';",
      'lib/shared/native.dart': "export '../PLATFORM/generated/api.dart';",
      'lib/platform/device/session.dart':
          "part of 'package:pulsys/features/pulse/pulse_screen.dart';",
      'lib/design/theme.dart':
          "import '../features/history/history_screen.dart';",
      'lib/features/body/body_screen.dart':
          "import '../../routing/app_router.dart';",
      'lib/routing/app_shell.dart': "export '../app.dart';",
      'lib/platform/rust_adapter.dart': "import '../main.dart';",
    };
    for (final entry in cases.entries) {
      final findings = checkBoundaries(entry.key, entry.value);
      expect(findings, [startsWith('${entry.key}:1 ')], reason: entry.value);
    }
  });
}
