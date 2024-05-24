import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/element/type_provider.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer/error/listener.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_dart.dart';
import 'package:collection/collection.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

class FullMappedFields extends DartLintRule {
  const FullMappedFields() : super(code: _code);

  //This is necessary to set the base name for the rule.
  // This rule is not typical, because there should be only one such static variable with an error,
  // but in this case there are different options, so you have to leave the original value for the error
  static const LintCode _code = LintCode(
    name: _RuleConstants.lintName,
    problemMessage: _RuleConstants.base,
  );

  @override
  List<Fix> getFixes() => <Fix>[
        _MissGetterFix(),
        _MissNamingFix(),
        _NotAllFieldsFix(),
      ];

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addReturnStatement((node) { });
    context.registry.addClassDeclaration((ClassDeclaration node) {
      if (node.withClause?.mixinTypes
              .any((NamedType element) => element.name2.lexeme == _RuleConstants.stringifyName) ==
          true) {
        final Iterable<MethodDeclaration> methods = node.members.whereType<MethodDeclaration>();
        final MethodDeclaration? mappedGetter = methods.firstWhereOrNull(
          (MethodDeclaration element) => element.isGetter && element.name.lexeme == _RuleConstants.mappedMethod,
        );
        final Iterable<FieldDeclaration> fields = node.members.whereType<FieldDeclaration>().where(
              (FieldDeclaration field) => !field.isStatic,
            );
        if(fields.isEmpty) return;
        final Set<String> fieldNames = <String>{};
        for (final FieldDeclaration filed in fields) {
          for (final VariableDeclaration variable in filed.fields.variables) {
            fieldNames.add(variable.name.lexeme);
          }
        }
        if (mappedGetter == null) {
          if (fields.isNotEmpty) {
            reporter.reportErrorForToken(
              _generateError(_RuleConstants.missGetterError),
              node.name,
              null,
              null,
              fieldNames,
            );
          }
          return;
        }
        final FunctionBody body = mappedGetter.body;
        if (body is ExpressionFunctionBody) {
          if (body.expression is! SetOrMapLiteral) {
            reporter.reportErrorForNode(
              _generateError(_RuleConstants.missMapError),
              mappedGetter.body,
            );
            return;
          }
          final SetOrMapLiteral expression = body.expression as SetOrMapLiteral;
          final Iterable<MapLiteralEntry> mapEntries = expression.childEntities.whereType<MapLiteralEntry>();
          final Set<String> missedFields = _checkFieldsForFull(fieldNames, mapEntries);
          if (missedFields.isNotEmpty) {
            reporter.reportErrorForNode(
              _generateError(
                _RuleConstants.notAllFieldsError,
              ),
              expression,
              null,
              null,
              missedFields,
            );
          }
          _checkKeyAndName(fieldNames, mapEntries, reporter);
        } else {
          reporter.reportErrorForNode(
            _generateError(_RuleConstants.mustBeExpressionError),
            mappedGetter.body,
          );
        }
      }
    });
  }

  ErrorCode _generateError(String problem) => LintCode(
        name: _RuleConstants.lintName,
        problemMessage: problem,
        errorSeverity: ErrorSeverity.ERROR,
      );

  Set<String> _checkFieldsForFull(Set<String> fieldNames, Iterable<MapLiteralEntry> mapEntries) {
    final Set<String> valuesNames = <String>{};
    for (final MapLiteralEntry entry in mapEntries) {
      if (entry.value is SimpleIdentifier) {
        valuesNames.add((entry.value as SimpleIdentifier).name);
      }
    }
    return fieldNames.where((String fieldName) => !valuesNames.contains(fieldName)).toSet();
  }

  void _checkKeyAndName(Set<String> fieldNames, Iterable<MapLiteralEntry> mapEntries, ErrorReporter reporter) {
    for (final MapLiteralEntry entry in mapEntries) {
      if (entry.value is SimpleIdentifier) {
        final String key = (entry.key as SimpleStringLiteral).stringValue ?? '';
        final String value = (entry.value as SimpleIdentifier).name;
        if (key != value) {
          reporter.reportErrorForNode(_generateError(_RuleConstants.missNameError), entry);
        }
      }
    }
  }
}

class _MissGetterFix extends DartFix {
  @override
  Future<void> run(
    CustomLintResolver resolver,
    ChangeReporter reporter,
    CustomLintContext context,
    AnalysisError analysisError,
    List<AnalysisError> others,
  ) async {
    final TypeProvider typeProvider = (await resolver.getResolvedUnitResult()).typeProvider;
    context.registry.addClassDeclaration((ClassDeclaration node) {
      if (!analysisError.sourceRange.intersects(node.sourceRange) ||
          analysisError.message != _RuleConstants.missGetterError) return;
      if (analysisError.data is! Set<String>) return;
      final Set<String> fields = analysisError.data as Set<String>;
      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: _RuleConstants.missGetterFix,
        priority: 80,
      );
      changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
        builder.addInsertion(
          node.end - 1,
          (DartEditBuilder editBuilder) async {
            editBuilder.writeln('\n@override');
            editBuilder.writeGetterDeclaration(
              _RuleConstants.mappedMethod,
              bodyWriter: () {
                editBuilder.write(' => <String, dynamic>{');
                for (final String field in fields) {
                  editBuilder.writeln("'$field': $field,");
                }
                editBuilder.write('};');
              },
              returnType: typeProvider.mapType(typeProvider.stringType, typeProvider.dynamicType),
            );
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

class _MissNamingFix extends DartFix {
  @override
  void run(
    CustomLintResolver resolver,
    ChangeReporter reporter,
    CustomLintContext context,
    AnalysisError analysisError,
    List<AnalysisError> others,
  ) {
    context.registry.addMapLiteralEntry((MapLiteralEntry entry) {
      if (!analysisError.sourceRange.intersects(entry.sourceRange) ||
          analysisError.message != _RuleConstants.missNameError) return;
      final String fieldName = (entry.value as SimpleIdentifier).name;
      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: '${_RuleConstants.missNameFix} $fieldName',
        priority: 80,
      );
      changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
        builder.addSimpleReplacement(
          SourceRange(entry.offset, entry.length),
          "'$fieldName': $fieldName",
        );
      });
    });
  }
}

class _NotAllFieldsFix extends DartFix {
  @override
  void run(
    CustomLintResolver resolver,
    ChangeReporter reporter,
    CustomLintContext context,
    AnalysisError analysisError,
    List<AnalysisError> others,
  ) {
    context.registry.addExpressionFunctionBody((ExpressionFunctionBody body) {
      if (!analysisError.sourceRange.intersects(body.sourceRange) ||
          analysisError.message != _RuleConstants.notAllFieldsError) {
        return;
      }
      if (body.expression is! SetOrMapLiteral) return;
      if (analysisError.data is! Set<String>) return;
      final SetOrMapLiteral expression = body.expression as SetOrMapLiteral;
      final Set<String> fields = analysisError.data as Set<String>;
      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: _RuleConstants.notAllFieldsFix,
        priority: 80,
      );
      changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
        final StringBuffer buffer = StringBuffer(
          expression.endToken.previous?.type == TokenType.COMMA ||
                  expression.childEntities.whereType<MapLiteralEntry>().isEmpty
              ? ''
              : ',',
        );
        for (final String field in fields) {
          buffer.writeln("'$field': $field,");
        }
        builder.addSimpleInsertion(expression.end - 1, buffer.toString());
        try {
          builder.format(body.sourceRange);
        } catch (e) {
          // Write error in log
          stdout.write(e);
        }
      });
    });
  }
}

class _RuleConstants {
  static const String base = 'I found Stringify';

  static const String stringifyName = 'Stringify';
  static const String mappedMethod = 'mappedFields';

  static const String lintName = 'full_mapped_fields';
  static const String missGetterError = 'Not found mappedFields getter.';
  static const String notAllFieldsError = 'Not all fields added in mappedFields getter.';
  static const String missMapError = 'Not found map inside mappedFields getter.';
  static const String missNameError = 'Key and value mismatch.';
  static const String mustBeExpressionError = 'Getter body must be expression.';

  static const String missGetterFix = 'Add mappedFields getter';
  static const String notAllFieldsFix = 'Add missed field in mappedFields getter';
  static const String missNameFix = 'Change key to';
}
