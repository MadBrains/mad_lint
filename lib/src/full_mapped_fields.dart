import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer/error/listener.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_dart.dart';
import 'package:collection/collection.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

class FullMappedFields extends DartLintRule {
  const FullMappedFields() : super(code: _code);

  static const LintCode _code = LintCode(
    name: _lintName,
    problemMessage: 'I found Stringify',
  );

  static const String _stringifyName = 'Stringify';
  static const String _mappedMethod = 'mappedFields';

  static const String _lintName = 'full_mapped_fields';
  static const String _notAllFieldsError = 'Not all fields added in mappedFields getter.';
  static const String _missMapError = 'Not found map inside mappedFields getter.';
  static const String _missNameError = 'Key and value mismatch.';
  static const String _mustBeExpressionError = 'Getter body must be expression.';

  @override
  List<Fix> getFixes() => <Fix>[
        _MissNamingFix(),
        _NotAllFieldsFix(),
      ];

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addClassDeclaration((ClassDeclaration node) {
      if (node.withClause?.mixinTypes.any((NamedType element) => element.name2.lexeme == _stringifyName) == true) {
        final Iterable<MethodDeclaration> methods = node.members.whereType<MethodDeclaration>();
        final MethodDeclaration? mappedGetter = methods
            .firstWhereOrNull((MethodDeclaration element) => element.isGetter && element.name.lexeme == _mappedMethod);
        if (mappedGetter != null) {
          final FunctionBody body = mappedGetter.body;
          if (body is ExpressionFunctionBody) {
            if (body.expression is! SetOrMapLiteral) {
              reporter.reportErrorForNode(
                _generateError(_missMapError),
                mappedGetter.body,
              );
              return;
            }
            final SetOrMapLiteral expression = body.expression as SetOrMapLiteral;
            final Iterable<MapLiteralEntry> mapEntries = expression.childEntities.whereType<MapLiteralEntry>();
            final Iterable<FieldDeclaration> fields = node.members.whereType<FieldDeclaration>();
            final Set<String> fieldNames = <String>{};
            for (final FieldDeclaration filed in fields) {
              for (final VariableDeclaration variable in filed.fields.variables) {
                fieldNames.add(variable.name.lexeme);
              }
            }
            final Set<String> missedFields = _checkFieldsForFull(fieldNames, mapEntries);
            if (missedFields.isNotEmpty) {
              reporter.reportErrorForNode(
                _generateError(_notAllFieldsError),
                expression,
                null,
                null,
                missedFields,
              );
            }
            _checkKeyAndName(fieldNames, mapEntries, reporter);
          } else {
            reporter.reportErrorForNode(
              _generateError(_mustBeExpressionError),
              mappedGetter.body,
            );
          }
        }
      }
    });
  }

  ErrorCode _generateError(String problem) => LintCode(
        name: _lintName,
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
          reporter.reportErrorForNode(_generateError(_missNameError), entry);
        }
      }
    }
  }
}

class _MissNamingFix extends DartFix {
  static const String _missNameError = 'Key and value mismatch.';

  @override
  void run(
    CustomLintResolver resolver,
    ChangeReporter reporter,
    CustomLintContext context,
    AnalysisError analysisError,
    List<AnalysisError> others,
  ) {
    context.registry.addMapLiteralEntry((MapLiteralEntry entry) {
      if (!analysisError.sourceRange.intersects(entry.sourceRange) || analysisError.message != _missNameError) return;
      final String fieldName = (entry.value as SimpleIdentifier).name;
      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: 'Change key to $fieldName',
        priority: 100,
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
  static const String _notAllFieldsError = 'Not all fields added in mappedFields getter.';

  @override
  void run(
    CustomLintResolver resolver,
    ChangeReporter reporter,
    CustomLintContext context,
    AnalysisError analysisError,
    List<AnalysisError> others,
  ) {
    context.registry.addExpressionFunctionBody((ExpressionFunctionBody body) {
      if (!analysisError.sourceRange.intersects(body.sourceRange) || analysisError.message != _notAllFieldsError) {
        return;
      }
      if (body.expression is! SetOrMapLiteral) return;
      if (analysisError.data is! Set<String>) return;
      final SetOrMapLiteral expression = body.expression as SetOrMapLiteral;
      final Set<String> fields = analysisError.data as Set<String>;
      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: 'Add missed field in mappedFields getter',
        priority: 100,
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
        } catch(e){
          // Write error in log
          stdout.write(e);
        }
      });
    });
  }
}
