part of 'stream_subscription_must_be_disposed.dart';

class AddDisposableToFix extends ResolvedCorrectionProducer {
  AddDisposableToFix({required super.context});

  static const FixKind _kind = FixKind(
    'mad_lint.fix.addDisposableToThis',
    DartFixKindPriority.standard,
    'Add `.addDisposableTo(this)`',
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  FixKind get fixKind => _kind;

  @override
  Future<void> compute(ChangeBuilder builder) async {
    final AstNode node = this.node;
    if (node is! MethodInvocation) return;
    if (node.methodName.name != 'listen') return;

    final AstNode? parent = node.parent;
    if (parent is MethodInvocation &&
        parent.methodName.name == 'addDisposableTo') {
      return;
    }

    await builder.addDartFileEdit(file, (DartFileEditBuilder editBuilder) {
      editBuilder.addInsertion(node.end, (DartEditBuilder writer) {
        writer.write('.addDisposableTo(this)');
      });
    });
  }
}
