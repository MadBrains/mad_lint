import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_dart.dart';
import 'package:collection/collection.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

class EnsureDisposeCalled extends DartLintRule {
  const EnsureDisposeCalled() : super(code: _code);

  static const LintCode _code = LintCode(
    name: _RuleConstants.lintName,
    problemMessage: _RuleConstants.problem,
  );

  @override
  List<Fix> getFixes() => <Fix>[
        _AddVariableToDisposeFix(),
        _AddDisposeFix(),
      ];

  @override
  void run(
    CustomLintResolver resolver,
    DiagnosticReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addClassDeclaration((ClassDeclaration node) {
      final Set<VariableDeclaration> variablesToDispose =
          <VariableDeclaration>{};

      for (final ClassMember member in node.members) {
        if (member is FieldDeclaration) {
          final TypeAnnotation? type = member.fields.type;
          if (type != null && _hasDisposeMethod(type)) {
            for (final VariableDeclaration variable
                in member.fields.variables) {
              if (variable.initializer != null) {
                variablesToDispose.add(variable);
              }
            }
          }

          /// Check for init in Methods
        } else if (member is MethodDeclaration) {
          if (member.body is BlockFunctionBody) {
            final BlockFunctionBody methodBody =
                member.body as BlockFunctionBody;
            for (final Statement statement in methodBody.block.statements) {
              if (statement is ExpressionStatement) {
                final Expression expression = statement.expression;
                if (expression is AssignmentExpression) {
                  final Expression leftHandSide = expression.leftHandSide;
                  if (leftHandSide is SimpleIdentifier) {
                    final String variableName = leftHandSide.name;
                    final (
                      TypeAnnotation? type,
                      VariableDeclaration? variableDeclaration
                    ) = _findVariableDeclarationType(node, variableName);
                    if (variableDeclaration != null &&
                        type != null &&
                        _hasDisposeMethod(type)) {
                      variablesToDispose.add(variableDeclaration);
                    }
                  }
                }
              }
            }
          }
        }
      }

      if (variablesToDispose.isEmpty) return;

      final MethodDeclaration? dispose = node.members.firstWhereOrNull(
        (ClassMember? member) =>
            member is MethodDeclaration &&
            member.isDispose &&
            member.body is BlockFunctionBody,
      ) as MethodDeclaration?;
      if (dispose == null) {
        reporter.atNode(
          node,
          _generateError(_RuleConstants.notFoundDispose(node.name.lexeme)),
          data: _NoDisposeData(variables: variablesToDispose),
        );

        return;
      }

      final BlockFunctionBody methodBody = dispose.body as BlockFunctionBody;

      for (final VariableDeclaration variable in variablesToDispose) {
        final String variableName = variable.name.lexeme;
        final bool disposeCallFound =
            _hasDisposeCallInBody(methodBody.block, variableName);

        if (!disposeCallFound) {
          reporter.atNode(
            variable,
            _generateError(_RuleConstants.variableNotDisposed(variableName)),
            data: _NoVariableData(
              variable: variable,
              dispose: dispose,
            ),
          );
        }
      }
    });
  }

  bool _hasDisposeCallInBody(AstNode node, String variableName) {
    final _DisposeCallVisitor visitor = _DisposeCallVisitor(variableName);
    node.visitChildren(visitor);
    return visitor.found;
  }

  (TypeAnnotation?, VariableDeclaration?) _findVariableDeclarationType(
    ClassDeclaration node,
    String variableName,
  ) {
    for (final ClassMember member in node.members) {
      if (member is FieldDeclaration) {
        for (final VariableDeclaration variable in member.fields.variables) {
          if (variable.name.lexeme == variableName) {
            return (member.fields.type, variable);
          }
        }
      }
    }

    return (null, null);
  }

  bool _hasDisposeMethod(TypeAnnotation fieldType) {
    if (fieldType is NamedType) {
      final Element? element = fieldType.element;
      if (element is ClassElement) {
        return _hasDisposeMethodInHierarchy(element);
      }
    }

    return false;
  }

  bool _hasDisposeMethodInHierarchy(ClassElement? initClassElement) {
    ClassElement? classElement = initClassElement;
    while (classElement != null) {
      for (final MethodElement method in classElement.methods) {
        if (method.isDispose && method.formalParameters.isEmpty) {
          return true;
        }
      }
      classElement = classElement.supertype?.element as ClassElement?;
    }

    return false;
  }

  DiagnosticCode _generateError(String problem) => LintCode(
        name: _RuleConstants.lintName,
        problemMessage: problem,
        errorSeverity: DiagnosticSeverity.ERROR,
      );
}

class _NoDisposeData {
  _NoDisposeData({required this.variables});

  final Set<VariableDeclaration> variables;
}

class _NoVariableData {
  _NoVariableData({required this.variable, required this.dispose});

  final VariableDeclaration variable;
  final MethodDeclaration dispose;
}

class _AddVariableToDisposeFix extends DartFix {
  @override
  void run(
    CustomLintResolver resolver,
    ChangeReporter reporter,
    CustomLintContext context,
    Diagnostic analysisError,
    List<Diagnostic> others,
  ) {
    context.registry.addVariableDeclaration((VariableDeclaration variable) {
      if (!analysisError.sourceRange.intersects(variable.sourceRange) ||
          analysisError.data is! _NoVariableData) {
        return;
      }

      final _NoVariableData data = analysisError.data as _NoVariableData;

      final BlockFunctionBody methodBody =
          data.dispose.body as BlockFunctionBody;
      final String variableName = data.variable.name.lexeme;
      final int insertOffset = methodBody.block.leftBracket.offset + 1;
      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: _RuleConstants.addVariableToDispose(variableName),
        priority: 100,
      );

      changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
        final String disposeInvocation = '$variableName.dispose();';
        builder.addInsertion(insertOffset, (DartEditBuilder editBuilder) {
          editBuilder.write('\n\t\t$disposeInvocation');
        });
      });
    });
  }
}

class _AddDisposeFix extends DartFix {
  @override
  void run(
    CustomLintResolver resolver,
    ChangeReporter reporter,
    CustomLintContext context,
    Diagnostic analysisError,
    List<Diagnostic> others,
  ) {
    context.registry.addClassDeclaration((ClassDeclaration node) {
      if (!analysisError.sourceRange.intersects(node.sourceRange) ||
          analysisError.data is! _NoDisposeData) {
        return;
      }

      final _NoDisposeData data = analysisError.data as _NoDisposeData;

      final MethodDeclaration? build = node.members.firstWhereOrNull(
        (ClassMember element) =>
            element is MethodDeclaration && element.name.lexeme == 'build',
      ) as MethodDeclaration?;

      if (build == null) return;

      final int insertOffset = build.offset;
      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: _RuleConstants.addDisposeMethod,
        priority: 100,
      );

      changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
        final StringBuffer buffer =
            StringBuffer('@override\n\tvoid dispose(){\n');
        for (final VariableDeclaration variable in data.variables) {
          final String variableName = variable.name.lexeme;
          final String disposeInvocation = '$variableName.dispose();';
          builder.addInsertion(insertOffset, (DartEditBuilder editBuilder) {
            buffer.writeln('\t\t$disposeInvocation');
          });
        }
        buffer.writeln('\t\tsuper.dispose();\n\t}');
        builder.addSimpleInsertion(insertOffset, buffer.toString());
        try {
          builder.format(node.sourceRange);
        } catch (e) {
          // Write error in log
          stdout.write(e);
        }
      });
    });
  }
}

class _DisposeCallVisitor extends RecursiveAstVisitor<void> {
  _DisposeCallVisitor(this.variableName);

  final String variableName;
  bool found = false;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.target is SimpleIdentifier &&
        (node.target as SimpleIdentifier).name == variableName &&
        node.methodName.name == 'dispose') {
      found = true;
    }
    super.visitMethodInvocation(node);
  }
}

class _RuleConstants {
  static const String lintName = 'ensure_dispose_called';
  static const String problem =
      'Ensure that instances with a dispose method are properly disposed in the dispose method.';

  static String notFoundDispose(String className) =>
      'Class "$className" does not implement dispose method to dispose instances.';

  static String variableNotDisposed(String variable) =>
      'Instance "$variable" is not disposed. '
      'Make sure to call "$variable.dispose()" in the dispose method.';

  static String addVariableToDispose(String variable) =>
      'Add $variable to dispose()';

  static String addDisposeMethod = 'Add dispose method';
}

extension on MethodDeclaration {
  bool get isDispose => name.lexeme == 'dispose';
}

extension on MethodElement {
  bool get isDispose => name == 'dispose';
}
