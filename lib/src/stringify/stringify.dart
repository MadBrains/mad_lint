import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_dart.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';
import 'package:mad_lint/src/stringify/stringify_constants.dart';

export 'full_mapped_fields.dart';

class Stringify extends DartLintRule {
  Stringify._(this._keyword, String rule)
      : super(
          code:
              LintCode(name: '${StringifyConstants.rulePrefix}$rule', problemMessage: StringifyConstants.notFoundError),
        );

  factory Stringify.events() => Stringify._(
        StringifyConstants.eventKeyword,
        StringifyConstants.eventsRule,
      );

  factory Stringify.states() => Stringify._(
        StringifyConstants.stateKeyword,
        StringifyConstants.statesRule,
      );

  factory Stringify.dtos() => Stringify._(
        StringifyConstants.dtoKeyword,
        StringifyConstants.dtosRule,
      );

  factory Stringify.models() => Stringify._(
        StringifyConstants.modelKeyword,
        StringifyConstants.modelsRule,
      );

  final String _keyword;

  @override
  List<Fix> getFixes() => <Fix>[
        _StringifyFix(),
      ];

  @override
  void run(CustomLintResolver resolver, ErrorReporter reporter, CustomLintContext context) {
    context.registry.addClassDeclaration((ClassDeclaration node) {
      final Iterable<FieldDeclaration> fields = node.members.whereType<FieldDeclaration>();
      if (node.name.lexeme.toLowerCase().endsWith(_keyword) &&
          node.abstractKeyword == null &&
          node.interfaceKeyword == null &&
          fields.isNotEmpty &&
          node.withClause?.mixinTypes
                  .any((NamedType element) => element.name2.lexeme == StringifyConstants.stringifyMixinName) !=
              true) {
        reporter.atToken(node.name, code);
      }
    });
  }
}

class _StringifyFix extends DartFix {
  @override
  void run(
    CustomLintResolver resolver,
    ChangeReporter reporter,
    CustomLintContext context,
    AnalysisError analysisError,
    List<AnalysisError> others,
  ) {
    const String withClauseString = 'with';
    context.registry.addClassDeclaration((ClassDeclaration node) {
      if (!analysisError.sourceRange.intersects(node.sourceRange) ||
          analysisError.message != StringifyConstants.notFoundError) {
        return;
      }
      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: StringifyConstants.notFoundFix,
        priority: 0,
      );
      final WithClause? clause = node.withClause;
      if (clause == null) {
        int offset = node.name.offset + node.name.length;
        final ExtendsClause? extendsClause = node.extendsClause;
        if (extendsClause != null) {
          offset = extendsClause.offset + extendsClause.length;
        }
        changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
          builder.addSimpleInsertion(
            offset,
            ' $withClauseString ${StringifyConstants.stringifyMixinName}',
          );
        });
      } else {
        final List<String> mixins = clause.mixinTypes.map((NamedType e) => e.name2.lexeme).toList()
          ..add(StringifyConstants.stringifyMixinName);
        final String mixinsString = mixins.join(',');
        changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
          builder.addSimpleReplacement(clause.sourceRange, '$withClauseString $mixinsString');
          try {
            builder.format(node.sourceRange);
          } catch (e) {
            // Write error in log
            stdout.write(e);
          }
        });
      }
    });
  }
}
