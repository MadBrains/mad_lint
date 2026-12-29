import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/error/error.dart';

class NoMagicNumberRule extends AnalysisRule {
  NoMagicNumberRule()
    : super(name: _RuleConstants.name, description: _RuleConstants.problem);

  static const LintCode code = LintCode(
    _RuleConstants.name,
    _RuleConstants.problem,
    severity: DiagnosticSeverity.WARNING, // поменяй на ERROR если хочешь
  );

  static const Set<num> _allowed = <num>{-1, 0, 1};

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    final _Visitor v = _Visitor(this);
    registry.addIntegerLiteral(this, v);
    registry.addDoubleLiteral(this, v);
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);
  final AnalysisRule rule;

  @override
  void visitIntegerLiteral(IntegerLiteral node) {
    final int? value = node.value;
    if (value == null) return;
    if (NoMagicNumberRule._allowed.contains(value)) return;

    if (_isAllowedContext(node)) return;
    rule.reportAtNode(node);
  }

  @override
  void visitDoubleLiteral(DoubleLiteral node) {
    final double value = node.value;
    if (NoMagicNumberRule._allowed.contains(value)) return;

    if (_isAllowedContext(node)) return;
    rule.reportAtNode(node);
  }

  bool _isAllowedContext(Literal lit) {
    // Быстрые проверки по непосредственным родителям
    final AstNode? parent = lit.parent;

    // 1) 100.smth() — метод-вызов, где receiver = literal
    if (parent is MethodInvocation && identical(parent.target, lit)) {
      final Element? element = parent.methodName.element;
      if (element?.enclosingElement is ExtensionElement) return true;
    }

    // 2) 100.smth — доступ к геттеру/полю, где receiver = literal
    if (parent is PropertyAccess && identical(parent.target, lit)) {
      final Element? element = parent.propertyName.element;
      if (element?.enclosingElement is ExtensionElement) return true;
    }

    // Внутри коллекции: [1, 2], {1, 2}, <int>[1], <int, int>{1:2}
    if (parent is TypedLiteral) return true;

    // Индекс: a[1]
    if (parent is IndexExpression) return true;

    // Конструкторные значения по умолчанию
    if (lit.thisOrAncestorOfType<FormalParameterDefaultClause>() != null) return true;

    // enum Foo.bar(1)
    if (lit.thisOrAncestorOfType<EnumConstantArguments>() != null) return true;

    // getter => 123 / get x => 123;
    final MethodDeclaration? m = lit.thisOrAncestorOfType<MethodDeclaration>();
    if (m != null && m.isGetter) return true;

    // switch-expression case
    if (lit.thisOrAncestorOfType<SwitchExpressionCase>() != null) return true;

    // const map literal
    final AstNode? gp = parent?.parent;
    if (gp is SetOrMapLiteral && gp.isConst) return true;

    // const constructor invocation: const Foo(123)
    final InstanceCreationExpression? ice = lit
        .thisOrAncestorOfType<InstanceCreationExpression>();
    if (ice != null) {
      if (ice.isConst) return true;

      // DateTime(2024, 1, 1)
      final Element? typeEl = ice.staticType?.element;
      if (typeEl != null && typeEl.name == 'DateTime') return true;
    }

    // Внутри объявления переменной
    if (lit.thisOrAncestorOfType<VariableDeclaration>() != null) return true;

    return false;
  }
}

class _RuleConstants {
  static const String name = 'no_magic_number';
  static const String problem =
      'Avoid using magic numbers. Extract them to named constants or variables.';
}
