import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart' show DiagnosticReporter;
import 'package:analyzer_plugin/utilities/change_builder/change_builder_dart.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

class StreamSubscriptionMustBeDisposed extends DartLintRule {
  const StreamSubscriptionMustBeDisposed() : super(code: _code);

  static const LintCode _code = LintCode(
    name: 'stream_subscription_must_be_disposed',
    problemMessage: 'StreamSubscription should be added to addDisposableTo(this).',
   errorSeverity: DiagnosticSeverity.ERROR,
  );

  @override
  List<Fix> getFixes() => <Fix>[_AddDisposableToFix()];

  @override
  void run(CustomLintResolver resolver, DiagnosticReporter reporter, CustomLintContext context) {
    context.registry.addMethodInvocation((MethodInvocation node) {
      if (node.methodName.name != 'listen') return;

      // Проверим, вложен ли вызов `listen()` в цепочку с `addDisposableTo(this)`
      final AstNode parent = node.parent!;
      if (parent is! MethodInvocation || parent.methodName.name != 'addDisposableTo') {
        reporter.atNode(node, _code);
      }
    });
  }
}

class _AddDisposableToFix extends DartFix {

  static const String _message = 'Add `.addDisposableTo(this)`';

  @override
  Future<void> run(
      CustomLintResolver resolver,
      ChangeReporter reporter,
      CustomLintContext context,
      Diagnostic analysisError,
      List<Diagnostic> others,
      ) async {
    context.registry.addMethodInvocation((MethodInvocation node) {
      if (!analysisError.sourceRange.intersects(node.sourceRange)) {
        return;
      }

      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: _message,
        priority: 100,
      );

      changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
        builder.addReplacement(node.sourceRange, (DartEditBuilder writer) {
          writer.write('${node.toSource()}.addDisposableTo(this)');
        });
      });
    });
  }
}
