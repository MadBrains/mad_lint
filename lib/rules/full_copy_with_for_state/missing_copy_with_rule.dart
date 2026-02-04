import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_dart.dart';
import 'package:analyzer_plugin/utilities/fixes/fixes.dart';
import 'package:mad_lint/rules/full_copy_with_for_state/copy_with_shared.dart';
import 'package:mad_lint/utils/analyzer_extensions/class_node_extension.dart';

part 'add_copy_with_fix.dart';

class MissingCopyWithForStatesRule extends AnalysisRule {
  MissingCopyWithForStatesRule()
    : super(name: _RuleConstants.name, description: _RuleConstants.problem);

  static const LintCode code = LintCode(
    _RuleConstants.name,
    _RuleConstants.problem,
    severity: DiagnosticSeverity.ERROR,
  );

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    registry.addClassDeclaration(this, _Visitor(this));
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  const _Visitor(this.rule);
  final AnalysisRule rule;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final CopyWithAnalysis? result = analyze(node);
    if (result == null) return;

    if (result.copyWithMethod == null) {
      rule.reportAtToken(node.namePart.typeName);
    }
  }
}

class _RuleConstants {
  static const String name = 'missing_copy_with_for_states';
  static const String problem = 'Not found copyWith method.';
}
