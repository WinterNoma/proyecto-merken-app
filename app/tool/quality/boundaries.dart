import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

const _contract = 'lib/platform/pulsys_api.dart';
const _nativePackages = {
  'ffi',
  'flutter_rust_bridge',
  'rust_builder',
  'path_provider',
  'shared_preferences',
  'flutter_secure_storage',
  'sqlite3',
  'sqflite',
  'sqflite_common',
  'drift',
};

List<String> checkBoundaries(String path, String source) {
  final parsed = parseString(
    content: source,
    path: path,
    throwIfDiagnostics: false,
  );
  final findings = <String>[];
  final origin = path.toLowerCase();
  void report(int offset, String target, String reason) {
    final line = parsed.lineInfo.getLocation(offset).lineNumber;
    findings.add('$path:$line «$target» $reason');
  }

  for (final literal in parsed.unit.directives.expand(_targets)) {
    final target = literal.stringValue;
    if (target == null) continue;
    final uri = Uri.tryParse(target);
    if (uri == null) continue;
    final reason = _violation(origin, uri);
    if (reason != null) report(literal.offset, target, reason);
  }
  if (!_nativeLayer(origin)) {
    final channels = _ChannelUsage(report);
    for (final declaration in parsed.unit.declarations) {
      declaration.accept(channels);
    }
  }
  return findings;
}

final class _ChannelUsage extends RecursiveAstVisitor<void> {
  _ChannelUsage(this.report);

  final void Function(int offset, String target, String reason) report;
  static const _channels = {
    'MethodChannel',
    'EventChannel',
    'BasicMessageChannel',
  };

  void _check(int offset, String name) {
    if (_channels.contains(name)) {
      report(
        offset,
        name,
        'abre un canal nativo fuera de la plataforma. '
        'Usa PulsysApi y crea el canal en platform/device.',
      );
    }
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    _check(node.offset, node.name);
  }

  @override
  void visitNamedType(NamedType node) {
    _check(node.name.offset, node.name.lexeme);
    super.visitNamedType(node);
  }
}

Iterable<StringLiteral> _targets(Directive directive) sync* {
  if (directive is UriBasedDirective) yield directive.uri;
  if (directive is NamespaceDirective) {
    for (final branch in directive.configurations) {
      yield branch.uri;
    }
  }
  if (directive case PartOfDirective(uri: final uri?)) yield uri;
}

String? _violation(String path, Uri uri) {
  if (uri.scheme == 'file') {
    return 'usa una ruta del equipo. Usa una URI relativa o package:pulsys.';
  }
  final target = _localPath(path, uri);
  if (!_nativeLayer(path)) {
    if (_nativeDependency(uri) ||
        (target.startsWith('lib/platform/') && target != _contract) ||
        target.startsWith('lib/storage/')) {
      return 'expone una implementación nativa fuera de la plataforma. '
          'Usa PulsysApi y deja el acceso nativo en el adaptador.';
    }
  }
  if (target == 'lib/main.dart' || target == 'lib/app.dart') {
    if (path != 'lib/main.dart') {
      return 'invierte la dependencia del arranque. Inyecta lo necesario desde main.';
    }
  }
  if (path.startsWith('lib/platform/') && _isPresentation(target)) {
    return 'acopla la plataforma a la presentación. Devuelve datos mediante PulsysApi.';
  }
  if (path.startsWith('lib/design/') && target.startsWith('lib/features/')) {
    return 'acopla el diseño a una pantalla. Recibe sus datos como parámetros.';
  }
  if ((path.startsWith('lib/design/') || path.startsWith('lib/features/')) &&
      target.startsWith('lib/routing/')) {
    return 'invierte la dependencia de navegación. Recibe una acción desde el router.';
  }
  return null;
}

bool _nativeLayer(String path) =>
    path == 'lib/main.dart' ||
    (path.startsWith('lib/platform/') && path != _contract);

bool _isPresentation(String path) =>
    path == 'lib/app.dart' ||
    path.startsWith('lib/features/') ||
    path.startsWith('lib/routing/') ||
    path.startsWith('lib/design/');

bool _nativeDependency(Uri uri) => switch (uri.scheme) {
  'dart' => uri.path == 'ffi' || uri.path == 'io',
  'package' => _nativePackages.contains(uri.pathSegments.firstOrNull),
  _ => false,
};

String _localPath(String path, Uri uri) {
  final segments = switch (uri.scheme) {
    'package' when uri.pathSegments.firstOrNull?.toLowerCase() == 'pulsys' => [
      'lib',
      ...uri.pathSegments.skip(1),
    ],
    '' => Uri(path: '/$path').resolveUri(uri).pathSegments,
    _ => const <String>[],
  };
  return segments.where((part) => part.isNotEmpty).join('/').toLowerCase();
}
