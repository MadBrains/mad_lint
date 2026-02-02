part of 'use_wildcard_for_unused_parameters_rule.dart';

class RenameUnusedParamToWildcardFix extends ResolvedCorrectionProducer {
  RenameUnusedParamToWildcardFix({required super.context});

  static const FixKind _kind = FixKind(
    'mad_lint.fix.wildcard_param.rename',
    DartFixKindPriority.standard,
    'Replace unused parameter with wildcard',
  );

  @override
  FixKind get fixKind => _kind;

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.automatically;

  @override
  Future<void> compute(ChangeBuilder builder) async {
    final FormalParameter? param = node.thisOrAncestorOfType<FormalParameter>();
    if (param == null) return;

    // Только позиционные параметры.
    if (!param.isPositional) return;

    final Token? nameTok = param.name;
    if (nameTok == null) return;

    final String name = nameTok.lexeme;
    if (name == '_' || name.startsWith('_')) return;

    await builder.addDartFileEdit(file, (DartFileEditBuilder edit) {
      edit.addSimpleReplacement(SourceRange(param.offset, param.length), '_');
    });
  }
}
