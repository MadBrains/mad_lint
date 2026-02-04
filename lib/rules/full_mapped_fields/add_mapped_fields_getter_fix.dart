part of 'missing_mapped_fields_getter_rule.dart';

class AddMappedFieldsGetterFix extends ResolvedCorrectionProducer {
  AddMappedFieldsGetterFix({required super.context});
  static const FixKind _kind = FixKind(
    'mad_lint.fix.mappedFields.addGetter',
    DartFixKindPriority.standard,
    'Add mappedFields getter',
  );

  @override
  FixKind get fixKind => _kind;

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  Future<void> compute(ChangeBuilder builder) async {
    final ClassDeclaration? classDecl = node
        .thisOrAncestorOfType<ClassDeclaration>();
    if (classDecl == null) return;

    if (!hasStringifyMixin(classDecl)) return;

    if (findMappedGetter(classDecl) != null) return;

    final List<String> fields = instanceFieldNames(classDecl).toList()..sort();
    if (fields.isEmpty) return;

    final int insertOffset = classDecl.classRightBracket.offset;
    final StringBuffer buf = StringBuffer()
      ..writeln()
      ..writeln('  @override')
      ..writeln(
        '  Map<String, dynamic> get ${MappedFieldsConfig.mappedGetterName} => <String, dynamic>{',
      );
    for (final String f in fields) {
      buf.writeln("    '$f': $f,");
    }
    buf
      ..writeln('  };')
      ..writeln();

    await builder.addDartFileEdit(file, (DartFileEditBuilder edit) {
      edit.addSimpleInsertion(insertOffset, buf.toString());
      try {
        edit.format(classDecl.sourceRange);
      } catch (_) {}
    });
  }
}
