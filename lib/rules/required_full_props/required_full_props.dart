import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_dart.dart';
import 'package:analyzer_plugin/utilities/fixes/fixes.dart';
import 'package:mad_lint/utils/utils.dart';

part 'required_full_props_fix.dart';

class RequiredFullPropsRule extends AnalysisRule {
  RequiredFullPropsRule()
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
    final ClassElement? classEl = node.declaredFragment?.element;
    if (classEl == null) return;

    if (!_isEquatableish(classEl)) return;

    final Set<String> finalInstanceFields = _finalInstanceFieldNames(classEl);
    if (finalInstanceFields.isEmpty) return;

    final MethodDeclaration? propsGetter = _findPropsGetter(node);
    if (propsGetter == null) return;

    final ListLiteral? list = _extractPropsListLiteral(propsGetter);
    if (list == null) return;

    final Set<String> inProps = _collectFieldRefsFromProps(list);
    final Set<String> missing = finalInstanceFields.difference(inProps);

    if (missing.isEmpty) return;

    rule.reportAtNode(propsGetter);
  }
}

/// --- helpers ---

bool _isEquatableish(ClassElement c) {
  return c.allSupertypes.any((InterfaceType t) {
    final String? n = t.element.name;
    return n == 'Equatable' || n == 'EquatableMixin';
  });
}

Set<String> _finalInstanceFieldNames(ClassElement classEl) {
  // Берём только instance final поля (исключаем synthetic вроде getters/setters).
  final Set<String> fields = <String>{};

  for (final FieldElement field in classEl.fields) {
    final String fieldName = field.displayName;
    if (!field.isStatic &&
        field.isFinal &&
        field.isOriginDeclaration &&
        fieldName.isNotEmpty) {
      fields.add(fieldName);
    }
  }

  return fields;
}

MethodDeclaration? _findPropsGetter(ClassDeclaration node) {
  return node.classMembers.whereType<MethodDeclaration>().firstWhereOrNull(
    (MethodDeclaration m) => m.isGetter && m.name.lexeme == 'props',
  );
}

ListLiteral? _extractPropsListLiteral(MethodDeclaration propsGetter) {
  final FunctionBody body = propsGetter.body;

  Expression? expr;
  if (body is ExpressionFunctionBody) {
    expr = body.expression;
  } else if (body is BlockFunctionBody) {
    expr = body.block.statements
        .whereType<ReturnStatement>()
        .firstOrNull
        ?.expression;
  }

  if (expr is ListLiteral) return expr;
  return null;
}

/// Собираем имена полей, которые “встречаются” в props.
///
/// Поддерживает:
/// - `field`
/// - `this.field`
/// - `super.field`
/// - spread (`...super.props`) — игнорируем, это не имя поля
/// - if/for элементы — рекурсивно обходим их тела
Set<String> _collectFieldRefsFromProps(ListLiteral list) {
  final Set<String> out = <String>{};
  void visitExpr(Expression x) {
    if (x is SimpleIdentifier) {
      out.add(x.name);
      return;
    }
    if (x is PrefixedIdentifier) {
      // this.foo / super.foo
      out.add(x.identifier.name);
      return;
    }
    if (x is PropertyAccess) {
      // this.foo (как PropertyAccess в некоторых случаях)
      final String prop = x.propertyName.name;
      out.add(prop);
      return;
    }
    // На всякий: скобки/касты/условные выражения.
    if (x is ParenthesizedExpression) {
      visitExpr(x.expression);
      return;
    }
    if (x is AsExpression) {
      visitExpr(x.expression);
      return;
    }
    if (x is ConditionalExpression) {
      visitExpr(x.thenExpression);
      visitExpr(x.elseExpression);
      return;
    }
  }

  void visitCollectionElement(CollectionElement e) {
    if (e is Expression) {
      visitExpr(e);
      return;
    }
    if (e is SpreadElement) {
      // ...super.props — ничего не добавляем
      return;
    }
    if (e is IfElement) {
      visitCollectionElement(e.thenElement);
      final CollectionElement? elseEl = e.elseElement;
      if (elseEl != null) visitCollectionElement(elseEl);
      return;
    }
    if (e is ForElement) {
      visitCollectionElement(e.body);
      return;
    }
  }

  for (final CollectionElement e in list.elements) {
    visitCollectionElement(e);
  }

  return out;
}

class _RuleConstants {
  static const String name = 'required_full_props';
  static const String problem = 'All final fields must be included in props.';
}
