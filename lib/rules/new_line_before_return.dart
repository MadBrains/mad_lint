import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer/source/line_info.dart';

class NewLineBeforeReturnRule extends AnalysisRule {
  NewLineBeforeReturnRule()
    : super(name: _RuleConstants.lintName, description: _RuleConstants.problem);

  static const LintCode code = LintCode(
    _RuleConstants.lintName,
    _RuleConstants.problem,
  );

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    final _Visitor visitor = _Visitor(this, context);
    registry.addReturnStatement(this, visitor);
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  const _Visitor(this.rule, this.context);

  final AnalysisRule rule;
  final RuleContext context;

  @override
  void visitReturnStatement(ReturnStatement node) {
    final AstNode? parent = node.parent;
    final Token returnKeyword = node.returnKeyword;

    if (parent is! Block) return;
    if (returnKeyword.previous == null) return;
    if (returnKeyword.previous == parent.beginToken) return;

    final CompilationUnit? unit = context.currentUnit?.unit;
    final LineInfo? lineInfo = unit?.lineInfo;
    if (lineInfo == null) return;
    final int? prevOffset = returnKeyword.previous?.end;
    if (prevOffset == null) return;

    final int previousTokenLine = lineInfo.getLocation(prevOffset).lineNumber;

    final Token optimal = _optimalToken(returnKeyword, lineInfo);
    final int tokenLine = lineInfo.getLocation(optimal.offset).lineNumber;

    if (!(tokenLine > previousTokenLine + 1)) {
      rule.reportAtNode(node);
    }
  }
}

Token _optimalToken(Token token, LineInfo lineInfo) {
  Token optimalToken = token;

  Token? commentToken = _latestCommentToken(token);
  while (commentToken != null &&
      lineInfo.getLocation(commentToken.end).lineNumber + 1 >=
          lineInfo.getLocation(optimalToken.offset).lineNumber) {
    optimalToken = commentToken;
    commentToken = commentToken.previous;
  }

  return optimalToken;
}

Token? _latestCommentToken(Token token) {
  Token? latest = token.precedingComments;
  while (latest?.next != null) {
    latest = latest?.next;
  }
  return latest;
}

class _RuleConstants {
  static const String lintName = 'newline_before_return';
  static const String problem = 'Missing blank line before return.';
}
