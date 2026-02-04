part of 'mapped_fields_key_value_mismatch_rule.dart';

class FixMappedFieldsKeyFix extends ResolvedCorrectionProducer {
  FixMappedFieldsKeyFix({required super.context});
  static const FixKind _kind = FixKind(
    'mad_lint.fix.mappedFields.fixKey',
    DartFixKindPriority.standard,
    'Change key to match value',
  );

  @override
  FixKind get fixKind => _kind;

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  Future<void> compute(ChangeBuilder builder) async {
    final MapLiteralEntry? entry = node.thisOrAncestorOfType<MapLiteralEntry>();
    if (entry == null) return;
    if (!isKeyValueMismatch(entry)) return;

    final String valueName = (entry.value as SimpleIdentifier).name;

    await builder.addDartFileEdit(file, (DartFileEditBuilder edit) {
      edit.addSimpleReplacement(
        SourceRange(entry.offset, entry.length),
        "'$valueName': $valueName",
      );
    });
  }
}
