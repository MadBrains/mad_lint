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

class FullCopyWith extends DartLintRule {
  const FullCopyWith() : super(code: _code);

  static const LintCode _code = LintCode(
    name: _RuleConstants.lintName,
    problemMessage: _RuleConstants.base,
  );

  // @override
  // List<Fix> getFixes() => <Fix>[
  //   _MissCopyWithFix(),
  //   _NotAllFieldsCopyWithFix(),
  // ];

  @override
  void run(CustomLintResolver resolver,
      ErrorReporter reporter,
      CustomLintContext context,) {
    context.registry.addClassDeclaration((ClassDeclaration node) {
      if (!node.name.lexeme.endsWith('State')) {
        return;
      }
      final Iterable<FieldDeclaration> fields = node.members.whereType<FieldDeclaration>();
      if (fields.isEmpty) return;
      final Iterable<MethodDeclaration> methods = node.members.whereType<MethodDeclaration>();
      final MethodDeclaration? copyWithMethod = methods.firstWhereOrNull(
            (MethodDeclaration element) => element.name.lexeme == 'copyWith',
      );
      final Set<String> fieldNames = <String>{};
      for (final FieldDeclaration filed in fields) {
        for (final VariableDeclaration variable in filed.fields.variables) {
          fieldNames.add(variable.name.lexeme);
        }
      }
      if (copyWithMethod == null) {
        reporter.reportErrorForToken(
          _generateError(_RuleConstants.missCopyWithError),
          node.name,
          null,
          null,
          fieldNames,
        );
        return;
      }
      print(_getReturnedFields(copyWithMethod));
      final Set<String> parameters = _getCopyWithParameters(copyWithMethod);
      final Set<String> missedFields = _checkFieldsForFull(fieldNames, parameters);
      if (missedFields.isNotEmpty) {
        reporter.reportErrorForNode(
          _generateError(_RuleConstants.notAllFieldsError),
          copyWithMethod,
          null,
          null,
          missedFields,
        );
      }
    });
  }

  ErrorCode _generateError(String problem) =>
      LintCode(
        name: _RuleConstants.lintName,
        problemMessage: problem,
        errorSeverity: ErrorSeverity.ERROR,
      );

  Set<String> _getCopyWithParameters(MethodDeclaration copyWithMethod) {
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
    return parameters;
  }

  Set<String> _checkFieldsForFull(Set<String> fieldNames, Set<String> parameters) {
    return fieldNames.where((String fieldName) => !parameters.contains(fieldName)).toSet();
  }

  Set<String> _getReturnedFields(MethodDeclaration copyWithMethod) {
    final Set<String> returnedFields = <String>{};
    final FunctionBody body = copyWithMethod.body;

    if (body is BlockFunctionBody) {
      final BlockFunctionBody blockBody = body;
      final Block block = blockBody.block;

      for (final Statement statement in block.statements) {
        if (statement is ReturnStatement) {
          print('TUT');
          final Expression? expression = statement.expression;
          if (expression is! InstanceCreationExpression) {
            print('TRUP% ${expression.runtimeType}');
            continue;
          }
          final InstanceCreationExpression creationExpression = expression;
          final ArgumentList argumentList = creationExpression.argumentList;

          for (final Expression argument in argumentList.arguments) {
            if (argument is NamedExpression) {
              final String fieldName = argument.name.label.name;
              returnedFields.add(fieldName);
            }
          }
        }
      }
    }
    return returnedFields;
  }
}


// class _MissCopyWithFix extends DartFix {
//   @override
//   Future<void> run(
//       CustomLintResolver resolver,
//       ChangeReporter reporter,
//       CustomLintContext context,
//       AnalysisError analysisError,
//       List<AnalysisError> others,
//       ) async {
//     final TypeProvider typeProvider = (await resolver.getResolvedUnitResult()).typeProvider;
//     context.registry.addClassDeclaration((ClassDeclaration node) {
//       if (!analysisError.sourceRange.intersects(node.sourceRange) ||
//           analysisError.message != _RuleConstants.missCopyWithError) return;
//       if (analysisError.data is! Set<String>) return;
//       final Set<String> fields = analysisError.data as Set<String>;
//       final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
//         message: _RuleConstants.missCopyWithFix,
//         priority: 0,
//       );
//       changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
//         builder.addInsertion(
//           node.end - 1,
//               (DartEditBuilder editBuilder) async {
//             editBuilder.writeln('\nLocationBlocState copyWith({');
//             for (final String field in fields) {
//               editBuilder.writeln('  ${typeProvider.getType(field)}? $field,');
//             }
//             editBuilder.write('}) {\n');
//             editBuilder.write('  return LocationBlocState(');
//             for (final String field in fields) {
//               editBuilder.writeln("$field: $field ?? this.$field,");
//             }
//             editBuilder.write(');\n}');
//           },
//         );
//         try {
//           builder.format(node.sourceRange);
//         } catch (e) {
//           // Write error in log
//           stdout.write(e);
//         }
//       });
//     });
//   }
// }
//
// class _NotAllFieldsCopyWithFix extends DartFix {
//   @override
//   void run(
//       CustomLintResolver resolver,
//       ChangeReporter reporter,
//       CustomLintContext context,
//       AnalysisError analysisError,
//       List<AnalysisError> others,
//       ) {
//     context.registry.addMethodDeclaration((MethodDeclaration method) {
//       if (!analysisError.sourceRange.intersects(method.sourceRange) ||
//           analysisError.message != _RuleConstants.notAllFieldsError) {
//         return;
//       }
//       final ClassDeclaration classNode = method.parent as ClassDeclaration;
//       final Set<String> fields = _getFieldsFromClass(classNode);
//       final Set<String> parameters = _getCopyWithParameters(method);
//       final Set<String> missedFields = parameters.where((param) => !fields.contains(param)).toSet();
//       final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
//         message: _RuleConstants.notAllFieldsFix,
//         priority: 0,
//       );
//       changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
//         final StringBuffer buffer = StringBuffer();
//         for (final String field in missedFields) {
//           buffer.writeln("  $field: $field ?? this.$field,");
//         }
//         builder.addSimpleInsertion(method.end - 1, buffer.toString());
//         try {
//           builder.format(method.sourceRange);
//         } catch (e) {
//           // Write error in log
//           stdout.write(e);
//         }
//       });
//     });
//   }
//
//   Set<String> _getCopyWithParameters(MethodDeclaration copyWithMethod) {
//     final Set<String> parameters = <String>{};
//     for (final FormalParameter parameter in copyWithMethod.parameters.parameters) {
//       if (parameter is SimpleFormalParameter && parameter.defaultValue == null) {
//         parameters.add(parameter.identifier.name);
//       }
//     }
//     return parameters;
//   }
//
//   Set<String> _getFieldsFromClass(ClassDeclaration classNode) {
//     final Set<String> fields = <String>{};
//     for (final ClassMember member in classNode.members) {
//       if (member is FieldDeclaration) {
//         for (final VariableDeclaration variable in member.fields.variables) {
//           fields.add(variable.name.name);
//         }
//       }
//     }
//     return fields;
//   }
// }

class _RuleConstants {
  static const String base = 'I found CopyWith';

  static const String lintName = 'full_copy_with';
  static const String missCopyWithError = 'Not found copyWith method.';
  static const String notAllFieldsError = 'Not all fields added in copyWith method.';

  static const String missCopyWithFix = 'Add copyWith method';
  static const String notAllFieldsFix = 'Add missed fields in copyWith method';
}