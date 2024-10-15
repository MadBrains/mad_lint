import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/error/listener.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

class NoMagicNumber extends DartLintRule {
  const NoMagicNumber() : super(code: _code);

  static const LintCode _code = LintCode(
    name: _RuleConstants.lintName,
    problemMessage: _RuleConstants.problem,
  );

  static const Iterable<num> _allowedMagicNumbers = <num>[-1, 0, 1];

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addLiteral((Literal node) {
      if (_isMagicNumber(node) &&
          _isNotInsideVariable(node) &&
          _isNotInsideCollectionLiteral(node) &&
          _isNotInsideConstMap(node) &&
          _isNotInsideConstConstructor(node) &&
          _isNotInDateTime(node) &&
          _isNotInsideIndexExpression(node) &&
          _isNotInsideEnumConstantArguments(node) &&
          _isNotInsideGetter(node) &&
          _isNotInsideSwitch(node) &&
          _isNotInsideConstructorDefaultParameter(node)) {
        reporter.atNode(
          node,
          _code,
          arguments: <Object>[_RuleConstants.problem],
        );
      }
    });
  }

  bool _isMagicNumber(Literal l) {
    return (l is DoubleLiteral && !_allowedMagicNumbers.contains(l.value)) ||
        (l is IntegerLiteral && !_allowedMagicNumbers.contains(l.value));
  }

  bool _isNotInsideVariable(Literal l) =>
      l.thisOrAncestorMatching(
        (AstNode ancestor) => ancestor is VariableDeclaration,
      ) ==
      null;

  bool _isNotInDateTime(Literal l) =>
      l.thisOrAncestorMatching(
        (AstNode a) =>
            a is InstanceCreationExpression && a.staticType?.getDisplayString() == 'DateTime',
      ) ==
      null;

  bool _isNotInsideEnumConstantArguments(Literal l) =>
      l.thisOrAncestorMatching(
        (AstNode ancestor) => ancestor is EnumConstantArguments,
      ) ==
      null;

  bool _isNotInsideCollectionLiteral(Literal l) => l.parent is! TypedLiteral;

  bool _isNotInsideConstMap(Literal l) {
    final AstNode? grandParent = l.parent?.parent;
    return !(grandParent is SetOrMapLiteral && grandParent.isConst);
  }

  bool _isNotInsideConstConstructor(Literal l) =>
      l.thisOrAncestorMatching(
        (AstNode ancestor) => ancestor is InstanceCreationExpression && ancestor.isConst,
      ) ==
      null;

  bool _isNotInsideIndexExpression(Literal l) => l.parent is! IndexExpression;

  bool _isNotInsideGetter(Literal l) =>
      l.thisOrAncestorMatching(
        (AstNode ancestor) => ancestor is MethodDeclaration && ancestor.isGetter,
      ) ==
      null;

  bool _isNotInsideSwitch(Literal l) =>
      l.thisOrAncestorMatching(
        (AstNode ancestor) => ancestor is SwitchExpressionCase,
      ) ==
      null;

  bool _isNotInsideConstructorDefaultParameter(Literal l) =>
      l.thisOrAncestorMatching(
        (AstNode ancestor) => ancestor is DefaultFormalParameter,
      ) ==
      null;
}

class _RuleConstants {
  static const String lintName = 'no_magic_number';
  static const String problem = 'Avoid using magic numbers. Extract them to named constants or variables.';
}
