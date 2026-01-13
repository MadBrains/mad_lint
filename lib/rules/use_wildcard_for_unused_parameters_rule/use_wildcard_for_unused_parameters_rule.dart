import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_dart.dart';
import 'package:analyzer_plugin/utilities/fixes/fixes.dart';

part 'rename_unused_param_to_wildcard_fix.dart';

class UseWildcardForUnusedParametersRule extends AnalysisRule {
  UseWildcardForUnusedParametersRule()
    : super(name: _RuleConstants.name, description: _RuleConstants.problem);

  static const LintCode code = LintCode(
    _RuleConstants.name,
    _RuleConstants.problem,
  );

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    registry.addFunctionExpression(this, _Visitor(this));
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  const _Visitor(this.rule);

  final AnalysisRule rule;

  @override
  void visitFunctionExpression(FunctionExpression node) {
    final FormalParameterList? params = node.parameters;
    if (params == null) return;

    final _UsedElementsCollector used = _UsedElementsCollector()
      ..collect(node.body);

    final String bodySource = node.body.toSource();
    for (final FormalParameter param in params.parameters) {
      if (!param.isPositional) continue;
      final String? name = param.name?.lexeme;
      if (name == null) continue;
      if (name == '_' || name.startsWith('_')) continue;

      final FormalParameterElement? paramEl = param.declaredFragment?.element;

      if (paramEl != null) {
        if (!used.contains(paramEl)) {
          rule.reportAtNode(param);
        }
      } else {
        final bool mentioned = RegExp(
          r'\b' + RegExp.escape(name) + r'\b',
        ).hasMatch(bodySource);
        if (!mentioned) {
          rule.reportAtNode(param);
        }
      }
    }
  }
}

class _UsedElementsCollector extends RecursiveAstVisitor<void> {
  final Set<Object> _used = <Object>{};

  void collect(FunctionBody body) => body.visitChildren(this);

  bool contains(Object el) => _used.contains(el);

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.element case final Element element) {
      _used.add(element);
    }
    super.visitSimpleIdentifier(node);
  }
}

class _RuleConstants {
  static const String name = 'use_wildcard_for_unused_parameters';
  static const String problem =
      'Unused positional parameters should be named "_" to indicate they are intentionally unused.';
}
