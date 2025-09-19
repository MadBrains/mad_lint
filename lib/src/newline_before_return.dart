import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/error/listener.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

class NewLineBeforeReturn extends DartLintRule {
  const NewLineBeforeReturn() : super(code: _code);

  static const LintCode _code = LintCode(
    name: _RuleConstants.lintName,
    problemMessage: _RuleConstants.problem,
  );

  @override
  void run(CustomLintResolver resolver, DiagnosticReporter reporter, CustomLintContext context) {
    context.registry.addReturnStatement((ReturnStatement node) {
      final AstNode? parent = node.parent;

      if (parent is Block && node.returnKeyword.previous != parent.beginToken) {
        final LineInfo lineInfo = resolver.lineInfo;
        final int previousTokenLine = lineInfo.getLocation(node.returnKeyword.previous!.end).lineNumber;
        final int tokenLine = lineInfo.getLocation(_optimalToken(node.returnKeyword, lineInfo).offset).lineNumber;

        if (!(tokenLine > previousTokenLine + 1)) {
          reporter.atNode(node, _code, arguments: <Object>[_RuleConstants.problem]);
        }
      }
    });
  }
}

Token _optimalToken(Token token, LineInfo lineInfo) {
  Token optimalToken = token;

  Token? commentToken = _latestCommentToken(token);
  while (commentToken != null &&
      lineInfo.getLocation(commentToken.end).lineNumber + 1 >= lineInfo.getLocation(optimalToken.offset).lineNumber) {
    optimalToken = commentToken;
    commentToken = commentToken.previous;
  }

  return optimalToken;
}

Token? _latestCommentToken(Token token) {
  Token? latestCommentToken = token.precedingComments;
  while (latestCommentToken?.next != null) {
    latestCommentToken = latestCommentToken?.next;
  }

  return latestCommentToken;
}

class _RuleConstants {
  static const String lintName = 'newline_before_return';
  static const String problem = 'Missing blank line before return.';
}
