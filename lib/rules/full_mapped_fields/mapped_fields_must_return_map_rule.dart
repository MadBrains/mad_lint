import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';
import 'package:mad_lint/rules/full_mapped_fields/mapped_fields_shared.dart';

class MappedFieldsMustReturnMapRule extends AnalysisRule {
  MappedFieldsMustReturnMapRule()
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
  _Visitor(this.rule);
  final AnalysisRule rule;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    if (!hasStringifyMixin(node)) return;

    final MethodDeclaration? getter = findMappedGetter(node);
    if (getter == null) return;

    final FunctionBody body = getter.body;
    if (body is! ExpressionFunctionBody) return;

    if (body.expression is! SetOrMapLiteral) {
      rule.reportAtToken(getter.name);
    }
  }
}

class _RuleConstants {
  static const String name = 'mapped_fields_must_return_map';
  static const String problem = 'Not found map inside mappedFields getter.';
}
