import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';

/// Extracts exact source strings from `.i18n` and `.i18nWith` expressions.
///
/// This is a syntax-only scan: literals and same-file `const` string aliases
/// are
/// supported. Imported constants, mutable values and interpolation fail
/// clearly rather than silently dropping translations from the source index.
Set<String> extractI18nStrings(String source, {String path = 'input.dart'}) {
  final ParseStringResult parsed = parseString(
    content: source,
    path: path,
    throwIfDiagnostics: false,
  );
  if (parsed.errors.isNotEmpty) {
    final int offset = parsed.errors.first.offset;
    final CharacterLocation location = parsed.lineInfo.getLocation(offset);
    throw FormatException(
      '$path:${location.lineNumber}:${location.columnNumber}: '
      'Invalid Dart syntax: ${parsed.errors.first.message}',
      source,
      offset,
    );
  }
  final _SourceVisitor visitor = _SourceVisitor(parsed, source, path);
  parsed.unit.accept(visitor);
  return visitor.strings;
}

class _SourceVisitor extends RecursiveAstVisitor<void> {
  _SourceVisitor(this.parsed, this.source, this.path);

  final ParseStringResult parsed;
  final String source;
  final String path;
  final Set<String> strings = <String>{};

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (_isTranslation(node.propertyName.name)) {
      _record(node.realTarget, node);
    }
    super.visitPropertyAccess(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (_isTranslation(node.identifier.name)) _record(node.prefix, node);
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'i18nWith' && node.realTarget != null) {
      _record(node.realTarget, node);
    }
    super.visitMethodInvocation(node);
  }

  bool _isTranslation(String name) => name == 'i18n' || name == 'i18nWith';

  void _record(Expression? target, AstNode access) {
    final String? value = target == null
        ? null
        : _constantString(target, <VariableDeclaration>{});
    if (value == null) {
      _fail(
        access,
        'Translation source must be a string literal or a same-file const '
        'string. Use a literal template with .i18nWith for dynamic values.',
      );
    }
    if (value.isEmpty) _fail(access, 'Translation source must not be empty.');
    strings.add(value);
  }

  String? _constantString(
    Expression expression,
    Set<VariableDeclaration> resolving,
  ) {
    if (expression is StringLiteral) return expression.stringValue;
    if (expression is ParenthesizedExpression) {
      return _constantString(expression.expression, resolving);
    }
    if (expression is BinaryExpression && expression.operator.lexeme == '+') {
      final String? left = _constantString(expression.leftOperand, resolving);
      final String? right = _constantString(expression.rightOperand, resolving);
      return left == null || right == null ? null : '$left$right';
    }
    VariableDeclaration? declaration;
    if (expression is SimpleIdentifier) {
      declaration = _findBinding(expression.name, expression)?.variable;
    } else if (expression is PrefixedIdentifier) {
      declaration = _staticField(expression, expression.identifier.name);
    }
    if (declaration == null || !declaration.isConst) return null;
    final Expression? initializer = declaration.initializer;
    if (initializer == null || !resolving.add(declaration)) return null;
    final String? value = _constantString(initializer, resolving);
    resolving.remove(declaration);
    return value;
  }

  VariableDeclaration? _staticField(PrefixedIdentifier use, String name) {
    // A local value named like a class must not resolve to that class's field.
    if (_findBinding(use.prefix.name, use) != null) return null;
    for (final CompilationUnitMember declaration in parsed.unit.declarations) {
      if (declaration is ClassDeclaration &&
          declaration.namePart.typeName.lexeme == use.prefix.name) {
        return _memberBinding(declaration.body, name)?.variable;
      }
    }
    return null;
  }

  _Binding? _findBinding(String name, AstNode use) {
    for (AstNode? scope = use.parent; scope != null; scope = scope.parent) {
      _Binding? binding;
      if (scope is Block) {
        binding = _statementBinding(scope.statements, name);
      } else if (scope is FunctionExpression) {
        binding = _parameterBinding(scope.parameters, name);
      } else if (scope is MethodDeclaration) {
        binding = _parameterBinding(scope.parameters, name);
      } else if (scope is ConstructorDeclaration) {
        binding = _parameterBinding(scope.parameters, name);
      } else if (scope is ClassBody) {
        binding = _memberBinding(scope, name);
      } else if (scope is CompilationUnit) {
        for (final CompilationUnitMember declaration in scope.declarations) {
          if (declaration is TopLevelVariableDeclaration) {
            binding = _variableBinding(declaration.variables.variables, name);
          } else if (declaration is FunctionDeclaration &&
              declaration.name.lexeme == name) {
            binding = const _Binding.blocked();
          }
          if (binding != null) break;
        }
      } else if (scope is CatchClause) {
        if (scope.exceptionParameter?.name.lexeme == name ||
            scope.stackTraceParameter?.name.lexeme == name) {
          binding = const _Binding.blocked();
        }
      } else if (scope is ForStatement) {
        binding = _loopBinding(scope.forLoopParts, name);
      } else if (scope is ForElement) {
        binding = _loopBinding(scope.forLoopParts, name);
      } else if (scope is IfStatement &&
          (_contains(scope.thenStatement, use) ||
              _contains(scope.caseClause, use))) {
        binding = _patternBinding(scope.caseClause, name);
      } else if (scope is SwitchPatternCase) {
        binding =
            _statementBinding(scope.statements, name) ??
            _patternBinding(scope.guardedPattern, name);
      } else if (scope is SwitchExpressionCase) {
        binding = _patternBinding(scope.guardedPattern, name);
      }
      if (binding != null) return binding;
    }
    return null;
  }

  _Binding? _statementBinding(Iterable<Statement> statements, String name) {
    for (final Statement statement in statements) {
      _Binding? binding;
      if (statement is VariableDeclarationStatement) {
        binding = _variableBinding(statement.variables.variables, name);
      } else if (statement is FunctionDeclarationStatement &&
          statement.functionDeclaration.name.lexeme == name) {
        binding = const _Binding.blocked();
      } else if (statement is PatternVariableDeclarationStatement) {
        binding = _patternBinding(statement.declaration, name);
      }
      if (binding != null) return binding;
    }
    return null;
  }

  _Binding? _memberBinding(ClassBody body, String name) {
    for (final ClassMember member in body.members) {
      if (member is FieldDeclaration) {
        final _Binding? binding = _variableBinding(
          member.fields.variables,
          name,
        );
        if (binding != null) return binding;
      } else if (member is MethodDeclaration && member.name.lexeme == name) {
        return const _Binding.blocked();
      }
    }
    return null;
  }

  _Binding? _parameterBinding(FormalParameterList? parameters, String name) {
    if (parameters == null) return null;
    for (final FormalParameter parameter in parameters.parameters) {
      if (parameter.name?.lexeme == name) return const _Binding.blocked();
    }
    return null;
  }

  _Binding? _variableBinding(
    Iterable<VariableDeclaration> variables,
    String name,
  ) {
    for (final VariableDeclaration variable in variables) {
      if (variable.name.lexeme == name) return _Binding(variable);
    }
    return null;
  }

  _Binding? _loopBinding(ForLoopParts parts, String name) {
    final _LoopBindingVisitor visitor = _LoopBindingVisitor(name);
    parts.accept(visitor);
    return visitor.binding;
  }

  _Binding? _patternBinding(AstNode? pattern, String name) {
    if (pattern == null) return null;
    final _PatternBindingVisitor visitor = _PatternBindingVisitor(name);
    pattern.accept(visitor);
    return visitor.found ? const _Binding.blocked() : null;
  }

  bool _contains(AstNode? ancestor, AstNode use) =>
      ancestor != null &&
      use.offset >= ancestor.offset &&
      use.end <= ancestor.end;

  Never _fail(AstNode node, String message) {
    final CharacterLocation location = parsed.lineInfo.getLocation(node.offset);
    throw FormatException(
      '$path:${location.lineNumber}:${location.columnNumber}: $message',
      source,
      node.offset,
    );
  }
}

class _Binding {
  const _Binding(this.variable);
  const _Binding.blocked() : variable = null;

  final VariableDeclaration? variable;
}

class _PatternBindingVisitor extends RecursiveAstVisitor<void> {
  _PatternBindingVisitor(this.name);

  final String name;
  bool found = false;

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) {
    if (node.name.lexeme == name) found = true;
  }
}

class _LoopBindingVisitor extends _PatternBindingVisitor {
  _LoopBindingVisitor(super.name);

  _Binding? binding;

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    if (node.name.lexeme == name) binding = _Binding(node);
  }

  @override
  void visitDeclaredIdentifier(DeclaredIdentifier node) {
    if (node.name.lexeme == name) binding = const _Binding.blocked();
  }

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) {
    if (node.name.lexeme == name) binding = const _Binding.blocked();
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    // Declarations inside iterator closures are not loop-scope bindings.
  }
}
