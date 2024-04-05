import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer/error/listener.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_dart.dart';
import 'package:collection/collection.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';
import 'package:mad_lint/src/copy_with/copy_with_field.dart';
import 'package:mad_lint/src/copy_with/missing_data.dart';

class FullCopyWithForStates extends DartLintRule {
  const FullCopyWithForStates() : super(code: _code);

  static const LintCode _code = LintCode(
    name: _RuleConstants.lintName,
    problemMessage: _RuleConstants.base,
  );

  @override
  List<Fix> getFixes() => <Fix>[
        _MissCopyWithFix(),
        _NotAllFieldsCopyWithFix(),
      ];

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addClassDeclaration((ClassDeclaration node) {
      if (!node.name.lexeme.endsWith(_RuleConstants.pattern)) {
        return;
      }
      final Iterable<FieldDeclaration> astFields =
          node.members.whereType<FieldDeclaration>().where((FieldDeclaration element) => !element.isStatic);
      if (astFields.isEmpty) return;
      final Iterable<MethodDeclaration> methods = node.members.whereType<MethodDeclaration>();
      final MethodDeclaration? copyWithMethod = methods.firstWhereOrNull(
        (MethodDeclaration element) => element.name.lexeme == _RuleConstants.methodName,
      );
      final List<CopyWithField> fields = _getCopyWithFields(astFields);
      if (copyWithMethod == null) {
        reporter.reportErrorForToken(
          _generateError(_RuleConstants.missCopyWithError),
          node.name,
          null,
          null,
          fields,
        );
        return;
      }
      final Set<String> constructorFields = _getConstructorFields(node);
      final MissingData missingData = MissingData(
        constructorFields: _getMissingReturnedFields(copyWithMethod, fields, constructorFields),
        paramsFields: _getMissingCopyWithParameters(copyWithMethod, fields, constructorFields),
      );
      // print(missingData);
      if (missingData.isNotEmpty) {
        reporter.reportErrorForNode(
          _generateError(_RuleConstants.notAllFieldsError),
          copyWithMethod,
          null,
          null,
          missingData,
        );
      }
    });
  }

  ErrorCode _generateError(String problem) => LintCode(
        name: _RuleConstants.lintName,
        problemMessage: problem,
        errorSeverity: ErrorSeverity.ERROR,
      );

  Set<String> _getConstructorFields(ClassDeclaration node) {
    final Set<String> fields = <String>{};
    final ConstructorDeclaration? constructor = node.members
        .firstWhereOrNull((ClassMember member) => member is ConstructorDeclaration) as ConstructorDeclaration?;
    if (constructor != null) {
      final NodeList<FormalParameter> parameters = constructor.parameters.parameters;
      for (final FormalParameter parameter in parameters) {
        final Token? nameToken = parameter.name;
        final String? name = nameToken?.lexeme;
        if (name != null && nameToken?.previous?.previous?.keyword == Keyword.THIS) {
          fields.add(name);
        }
      }
    }
    return fields;
  }

  List<CopyWithField> _getCopyWithFields(Iterable<FieldDeclaration> astFields) {
    final List<CopyWithField> fields = <CopyWithField>[];
    for (final FieldDeclaration filed in astFields) {
      final String type =
          filed.fields.type?.type?.getDisplayString(withNullability: false) ?? _RuleConstants.defaultType;
      for (final VariableDeclaration variable in filed.fields.variables) {
        fields.add(CopyWithField(name: variable.name.lexeme, type: type));
      }
    }
    return fields;
  }

  Iterable<CopyWithField> _getMissingCopyWithParameters(
    MethodDeclaration copyWithMethod,
    List<CopyWithField> fields,
    Set<String> constructor,
  ) {
    final Set<String> parameters = <String>{};
    final FormalParameterList? paramsList = copyWithMethod.parameters;
    if (paramsList != null) {
      for (final FormalParameter parameter in paramsList.parameters) {
        if (parameter is DefaultFormalParameter) {
          final String? lexeme = parameter.name?.lexeme;
          if (lexeme != null) {
            parameters.add(lexeme);
          }
        }
      }
    }
    return fields.where(
      (CopyWithField field) => !parameters.contains(field.name) && constructor.contains(field.name),
    );
  }

  Iterable<CopyWithField> _getMissingReturnedFields(
    MethodDeclaration copyWithMethod,
    List<CopyWithField> fields,
    Set<String> constructor,
  ) {
    final Set<String> returnedFields = <String>{};

    final InstanceCreationExpression? creationExpression = _CopyWithHelper.getCreationExpression(copyWithMethod);

    if (creationExpression == null) return List<CopyWithField>.empty();

    final ArgumentList argumentList = creationExpression.argumentList;

    for (final Expression argument in argumentList.arguments) {
      if (argument is NamedExpression) {
        final String fieldName = argument.name.label.name;
        returnedFields.add(fieldName);
      }
    }

    return fields.where(
      (CopyWithField field) =>
          !returnedFields.contains(field.name) &&
          constructor.contains(
            field.name,
          ),
    );
  }
}

class _MissCopyWithFix extends DartFix {
  @override
  Future<void> run(
    CustomLintResolver resolver,
    ChangeReporter reporter,
    CustomLintContext context,
    AnalysisError analysisError,
    List<AnalysisError> others,
  ) async {
    context.registry.addClassDeclaration((ClassDeclaration node) {
      if (!analysisError.sourceRange.intersects(node.sourceRange) ||
          analysisError.message != _RuleConstants.missCopyWithError) return;
      if (analysisError.data is! Iterable<CopyWithField>) return;
      final Iterable<CopyWithField> fields = analysisError.data as Iterable<CopyWithField>;
      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: _RuleConstants.missCopyWithFix,
        priority: 0,
      );
      changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
        builder.addInsertion(
          node.end - 1,
          (DartEditBuilder editBuilder) async {
            editBuilder.writeln('\n${node.name.lexeme} ${_RuleConstants.methodName}({');
            for (final CopyWithField field in fields) {
              editBuilder.writeln('\t${field.type}? ${field.name},');
            }
            editBuilder.write('}) {\n');
            editBuilder.write('  return ${node.name.lexeme}(');
            for (final CopyWithField field in fields) {
              final String name = field.name;
              editBuilder.writeln('$name: $name ?? this.$name,');
            }
            editBuilder.write(');\n}');
          },
        );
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

class _NotAllFieldsCopyWithFix extends DartFix {
  @override
  void run(
    CustomLintResolver resolver,
    ChangeReporter reporter,
    CustomLintContext context,
    AnalysisError analysisError,
    List<AnalysisError> others,
  ) {
    context.registry.addMethodDeclaration((MethodDeclaration method) {
      if (analysisError.message != _RuleConstants.notAllFieldsError ||
          method.sourceRange != analysisError.sourceRange ||
          analysisError.data is! MissingData) {
        return;
      }
      final Token? endToken = method.parameters?.rightDelimiter;
      final Token? commaToken = endToken?.previous;
      if (endToken == null) return;
      final MissingData missedFields = analysisError.data as MissingData;
      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: _RuleConstants.notAllFieldsFix,
        priority: 0,
      );
      changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
        final StringBuffer buffer = StringBuffer(
          commaToken?.type == TokenType.COMMA ? '' : ',',
        );
        for (final CopyWithField field in missedFields.paramsFields) {
          buffer.writeln(' ${field.type}? ${field.name},');
        }

        builder.addSimpleInsertion(endToken.end - 1, buffer.toString());

        final InstanceCreationExpression? creationExpression = _CopyWithHelper.getCreationExpression(method);

        if (creationExpression != null) {
          final Token constructorEndToken = creationExpression.argumentList.rightParenthesis;
          final Token? constructorCommaToken = constructorEndToken.previous;
          final StringBuffer constructorBuffer = StringBuffer(
            constructorCommaToken?.type == TokenType.COMMA || creationExpression.argumentList.arguments.isEmpty
                ? ''
                : ',',
          );
          for (final CopyWithField field in missedFields.constructorFields) {
            final String name = field.name;
            constructorBuffer.writeln(' $name: $name ?? this.$name,');
          }
          builder.addSimpleInsertion(constructorEndToken.end - 1, constructorBuffer.toString());
        }

        try {
          builder.format(method.sourceRange);
        } catch (e) {
          // Write error in log
          stdout.write(e);
        }
      });
    });
  }
}

class _CopyWithHelper {
  static InstanceCreationExpression? getCreationExpression(MethodDeclaration method) {
    final FunctionBody body = method.body;
    if (body is BlockFunctionBody) {
      final BlockFunctionBody blockBody = body;
      final Block block = blockBody.block;

      for (final Statement statement in block.statements) {
        if (statement is ReturnStatement) {
          final Expression? expression = statement.expression;
          if (expression is! InstanceCreationExpression) {
            continue;
          }

          return expression;
        }
      }
    }

    return null;
  }
}

class _RuleConstants {
  static const String base = 'I found CopyWith';

  static const String lintName = 'full_copy_with';
  static const String missCopyWithError = 'Not found copyWith method.';
  static const String notAllFieldsError = 'Not all fields added in copyWith method.';

  static const String missCopyWithFix = 'Add copyWith method';
  static const String notAllFieldsFix = 'Add missed fields in copyWith method';

  static const String methodName = 'copyWith';
  static const String pattern = 'State';
  static const String defaultType = 'dynamic';
}
