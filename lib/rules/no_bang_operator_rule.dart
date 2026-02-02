import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

class NoBangOperatorRule extends AnalysisRule {
  NoBangOperatorRule()
      : super(
    name: _RuleConstants.name,
    description: _RuleConstants.problem,
  );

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
    registry.addPostfixExpression(this, _Visitor(this));
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  const _Visitor(this.rule);
  final AnalysisRule rule;

  @override
  void visitPostfixExpression(PostfixExpression node) {
    if (node.operator.type == TokenType.BANG) {
      rule.reportAtToken(node.operator);
    }
  }
}

class _RuleConstants {
  static const String name = 'no_bang_operator';
  static const String problem =
      'Avoid using the null-assertion operator (!). Prefer null-safe alternatives.';
}
