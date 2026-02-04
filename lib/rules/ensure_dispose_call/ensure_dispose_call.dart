import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_dart.dart';
import 'package:analyzer_plugin/utilities/fixes/fixes.dart';
import 'package:mad_lint/utils/analyzer_extensions/class_node_extension.dart';
import 'package:mad_lint/utils/utils.dart';

part 'add_dispose_method_fix.dart';
part 'add_missing_dispose_calls_fix.dart';

class EnsureDisposeCalledRule extends AnalysisRule {
  EnsureDisposeCalledRule()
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

    final Set<String> fieldsNeedingDispose = _fieldsNeedingDispose(
      classEl,
      node,
    );
    if (fieldsNeedingDispose.isEmpty) return;

    final MethodDeclaration? disposeMethod = node.getMethod('dispose');

    if (disposeMethod == null || disposeMethod.body is! BlockFunctionBody) {
      // Репортим один диагностик на класс: "нет dispose"
      rule.reportAtToken(node.namePart.typeName);
      return;
    }

    final Set<String> disposedNames = _collectDisposedFieldNames(
      disposeMethod.body as BlockFunctionBody,
    );

    final Set<String> missing = fieldsNeedingDispose.difference(disposedNames);
    if (missing.isEmpty) return;

    // Репортим один диагностик на dispose: “не всё disposed”
    rule.reportAtToken(disposeMethod.name);
  }
}

/// --- helpers ---

bool _typeHasDispose(DartType t) {
  // Быстрый и довольно точный способ: метод dispose() у типа/его supertypes.
  // Для интерфейсных типов:
  final Element? element = t.element;
  if (element is InterfaceElement) {
    return _interfaceHasDispose(element);
  }
  return false;
}

bool _interfaceHasDispose(InterfaceElement element) {
  InterfaceElement? cur = element;
  while (cur != null) {
    for (final MethodElement m in cur.methods) {
      if (m.name == 'dispose' && m.formalParameters.isEmpty) return true;
    }
    cur = cur.supertype?.element;
  }
  return false;
}

Set<String> _collectDisposedFieldNames(BlockFunctionBody body) {
  final _DisposeCallCollector visitor = _DisposeCallCollector();
  body.block.visitChildren(visitor);
  return visitor.disposed;
}

/// Собирает имена полей, для которых встречается вызов dispose().
class _DisposeCallCollector extends RecursiveAstVisitor<void> {
  final Set<String> disposed = <String>{};

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'dispose') {
      final String? name = _extractTargetName(node.target);
      if (name != null) disposed.add(name);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitCascadeExpression(CascadeExpression node) {
    // x..dispose()
    final String? targetName = _extractTargetName(node.target);
    for (final Expression section in node.cascadeSections) {
      if (section is MethodInvocation && section.methodName.name == 'dispose') {
        if (targetName != null) disposed.add(targetName);
      }
    }
    super.visitCascadeExpression(node);
  }

  String? _extractTargetName(Expression? target) {
    if (target == null) return null;

    // x.dispose()
    if (target is SimpleIdentifier) return target.name;

    // this.x.dispose()
    if (target is PropertyAccess) {
      final Expression? t = target.target;
      if (t is ThisExpression || t is SuperExpression) {
        return target.propertyName.name;
      }
    }

    // this.x как PrefixedIdentifier в некоторых AST
    if (target is PrefixedIdentifier) {
      final SimpleIdentifier p = target.prefix;
      if (p.name == 'this' || p.name == 'super') return target.identifier.name;
    }

    // x?.dispose(), x!.dispose()
    if (target is ParenthesizedExpression) {
      return _extractTargetName(target.expression);
    }
    if (target is PostfixExpression && target.operator.lexeme == '!') {
      return _extractTargetName(target.operand);
    }

    return null;
  }
}

Set<String> _fieldsNeedingDispose(
  ClassElement classEl,
  ClassDeclaration classDecl,
) {
  final Map<String, FieldElement> disposableFields = <String, FieldElement>{
    for (final FieldElement field in classEl.fields)
      if (!field.isStatic &&
          field.isOriginDeclaration &&
          _typeHasDispose(field.type))
        field.displayName: field,
  };

  if (disposableFields.isEmpty) return const <String>{};

  final Set<String> initialized = <String>{};

  /// 1️⃣ initializer у поля
  for (final FieldDeclaration member in classDecl.getFields()) {
    for (final VariableDeclaration v in member.fields.variables) {
      if (v.initializer != null &&
          disposableFields.containsKey(v.name.lexeme)) {
        initialized.add(v.name.lexeme);
      }
    }
  }

  /// 2️⃣ initializer list конструктора
  for (final ConstructorDeclaration ctor
      in classDecl.classMembers.whereType<ConstructorDeclaration>()) {
    for (final ConstructorInitializer init in ctor.initializers) {
      if (init is ConstructorFieldInitializer) {
        final String name = init.fieldName.name;
        if (disposableFields.containsKey(name)) {
          initialized.add(name);
        }
      }
    }
  }

  /// 3️⃣ присваивания в методах
  classDecl.visitChildren(
    _FieldAssignmentVisitor(disposableFields.keys.toSet(), initialized.add),
  );

  return initialized;
}

class _FieldAssignmentVisitor extends RecursiveAstVisitor<void> {
  _FieldAssignmentVisitor(this.fields, this.onFound);

  final Set<String> fields;
  final void Function(String) onFound;

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final String? name = _extractAssignedFieldName(node.leftHandSide);
    if (name != null && fields.contains(name)) {
      onFound(name);
    }
    super.visitAssignmentExpression(node);
  }

  String? _extractAssignedFieldName(Expression lhs) {
    // x = ...
    if (lhs is SimpleIdentifier) return lhs.name;

    // this.x = ...
    if (lhs is PropertyAccess && lhs.target is ThisExpression) {
      return lhs.propertyName.name;
    }

    // this.x ??= ...
    if (lhs is PrefixedIdentifier && lhs.prefix.name == 'this') {
      return lhs.identifier.name;
    }

    return null;
  }
}

class _RuleConstants {
  static const String name = 'ensure_dispose_called';
  static const String problem =
      'Ensure that instances with a dispose method are properly disposed in dispose().';
}
