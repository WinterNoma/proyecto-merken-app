import 'dart:convert';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';

enum Metric { fileLines, functionLines, controlDepth }

final class Measurement {
  const Measurement({
    required this.metric,
    required this.symbol,
    required this.line,
    required this.value,
  });

  final Metric metric;
  final String symbol;
  final int line;
  final int value;
}

List<Measurement> measureDart(String path, String source) {
  final parsed = parseString(
    content: source,
    path: path,
    throwIfDiagnostics: false,
  );
  if (parsed.errors.isNotEmpty) {
    final error = parsed.errors.first;
    throw FormatException('$path: ${error.message}', source, error.offset);
  }

  final visitor = _Measurements(
    parsed.lineInfo,
    isTestFile:
        path.endsWith('_test.dart') &&
        (path.startsWith('test/') || path.startsWith('integration_test/')),
  );
  parsed.unit.accept(visitor);
  return [
    Measurement(
      metric: Metric.fileLines,
      symbol: '<file>',
      line: 1,
      value: const LineSplitter().convert(source).length,
    ),
    ...visitor.results,
  ];
}

final class _Scope {
  _Scope(this.symbol);

  final String symbol;
  int depth = 0;
  int maximumDepth = 0;
}

final class _Measurements extends GeneralizingAstVisitor<void> {
  _Measurements(this.lines, {required this.isTestFile});

  final LineInfo lines;
  final bool isTestFile;
  final results = <Measurement>[];
  final _occurrences = <String, int>{};
  _Scope? _scope;

  @override
  void visitNode(AstNode node) {
    final name = _callableName(node);
    if (name != null) {
      _measureCallable(node, name);
      return;
    }
    final scope = _scope;
    if (scope == null || !_addsControlLevel(node)) {
      node.visitChildren(this);
      return;
    }
    scope.depth++;
    if (scope.depth > scope.maximumDepth) scope.maximumDepth = scope.depth;
    node.visitChildren(this);
    scope.depth--;
  }

  void _measureCallable(AstNode node, String name) {
    final outer = _scope;
    final prefix = outer?.symbol ?? _owner(node);
    final qualified = prefix == null ? name : '$prefix.$name';
    final occurrence = _occurrences.update(
      qualified,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
    final symbol = occurrence == 1 ? qualified : '$qualified#$occurrence';
    final scope = _Scope(symbol);
    _scope = scope;
    node.visitChildren(this);
    _scope = outer;

    final first = lines.getLocation(node.offset).lineNumber;
    if (!isTestFile || !_isTestRegistration(node)) {
      final last = lines.getLocation(node.end - 1).lineNumber;
      results.add(
        Measurement(
          metric: Metric.functionLines,
          symbol: symbol,
          line: first,
          value: last - first + 1,
        ),
      );
    }
    results.add(
      Measurement(
        metric: Metric.controlDepth,
        symbol: symbol,
        line: first,
        value: scope.maximumDepth,
      ),
    );
  }
}

bool _isTestRegistration(AstNode node) {
  if (node is FunctionDeclaration) {
    return node.parent is CompilationUnit && node.name.lexeme == 'main';
  }
  if (node is! FunctionExpression) return false;
  final arguments = node.parent;
  if (arguments is! ArgumentList) return false;
  final call = arguments.parent;
  return call is MethodInvocation &&
      call.methodName.name == 'group' &&
      arguments.arguments.indexOf(node) == 1 &&
      _onlyRegistersCases(node.body);
}

bool _onlyRegistersCases(AstNode node) => switch (node) {
  BlockFunctionBody() => _onlyRegistersCases(node.block),
  ExpressionFunctionBody() => _onlyRegistersCases(node.expression),
  Block() =>
    node.statements.isNotEmpty && node.statements.every(_onlyRegistersCases),
  IfStatement() =>
    _onlyRegistersCases(node.thenStatement) &&
        (node.elseStatement == null ||
            _onlyRegistersCases(node.elseStatement!)),
  ForStatement() => _onlyRegistersCases(node.body),
  ExpressionStatement() => _onlyRegistersCases(node.expression),
  MethodInvocation() => const {
    'test',
    'testWidgets',
    'group',
    'setUp',
    'tearDown',
    'setUpAll',
    'tearDownAll',
  }.contains(node.methodName.name),
  _ => false,
};

String? _owner(AstNode node) {
  final owner = node.thisOrAncestorOfType<CompilationUnitMember>();
  return switch (owner) {
    ClassDeclaration() => owner.namePart.typeName.lexeme,
    EnumDeclaration() => owner.namePart.typeName.lexeme,
    MixinDeclaration() => owner.name.lexeme,
    ExtensionDeclaration() => owner.name?.lexeme ?? '<extension>',
    ExtensionTypeDeclaration() => owner.primaryConstructor.typeName.lexeme,
    _ => null,
  };
}

String? _callableName(AstNode node) => switch (node) {
  ConstructorDeclaration() => node.name?.lexeme ?? 'new',
  PrimaryConstructorDeclaration() => node.constructorName?.name.lexeme ?? 'new',
  MethodDeclaration() => node.name.lexeme + (node.isSetter ? '=' : ''),
  FunctionDeclaration() => node.name.lexeme + (node.isSetter ? '=' : ''),
  FunctionExpression() when node.parent is! FunctionDeclaration =>
    _callbackName(node),
  _ => null,
};

String _callbackName(FunctionExpression node) {
  final parent = node.parent;
  if (parent is NamedExpression) return parent.name.label.name;
  if (parent is VariableDeclaration) return parent.name.lexeme;
  if (parent is! ArgumentList) return '<callback>';
  final invocation = parent.parent;
  if (invocation is! MethodInvocation) return '<callback>';
  final method = invocation.methodName.name;
  if (method != 'test' && method != 'testWidgets' && method != 'group') {
    return '$method(callback)';
  }
  final title = parent.arguments.first;
  final label = title is StringLiteral ? title.stringValue : null;
  return '$method(${label ?? title.toSource()})';
}

bool _addsControlLevel(AstNode node) {
  final parent = node.parent;
  if (node is IfStatement) {
    return parent is! IfStatement || parent.elseStatement != node;
  }
  if (node is IfElement) {
    return parent is! IfElement || parent.elseElement != node;
  }
  return node is ForStatement ||
      node is ForElement ||
      node is WhileStatement ||
      node is DoStatement ||
      node is SwitchStatement ||
      node is SwitchExpression ||
      node is ConditionalExpression ||
      node is TryStatement;
}
