part of 'mapped_fields_not_all_fields_rule.dart';

class AddMissingMappedFieldsFix extends ResolvedCorrectionProducer {
  AddMissingMappedFieldsFix({required super.context});
  static const FixKind _kind = FixKind(
    'mad_lint.fix.mappedFields.addMissingFields',
    DartFixKindPriority.standard,
    'Add missed field in mappedFields getter',
  );

  @override
  FixKind get fixKind => _kind;

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  Future<void> compute(ChangeBuilder builder) async {
    final MethodDeclaration? getter = node
        .thisOrAncestorOfType<MethodDeclaration>();
    if (getter == null) return;
    if (!getter.isGetter ||
        getter.name.lexeme != MappedFieldsConfig.mappedGetterName) {
      return;
    }

    final ClassDeclaration? classDecl = getter
        .thisOrAncestorOfType<ClassDeclaration>();
    if (classDecl == null) return;

    final Set<String> fields = instanceFieldNames(classDecl);
    if (fields.isEmpty) return;

    final SetOrMapLiteral? map = mappedGetterMapLiteral(getter);
    if (map == null) return;

    final Set<String> existing = mappedValueIdentifiers(map);
    final List<String> missing = fields.difference(existing).toList()..sort();
    if (missing.isEmpty) return;

    final Token rb = map.rightBracket;
    final Token? prev = rb.previous;
    final bool hasTrailingComma = prev != null && prev.type == TokenType.COMMA;

    final bool needsComma = !hasTrailingComma && mapEntries(map).isNotEmpty;
    final StringBuffer buf = StringBuffer(needsComma ? ',' : '');
    for (final String f in missing) {
      buf.writeln();
      buf.write("    '$f': $f,");
    }
    buf.writeln();

    await builder.addDartFileEdit(file, (DartFileEditBuilder edit) {
      edit.addSimpleInsertion(rb.offset, buf.toString());
      try {
        edit.format(getter.sourceRange);
      } catch (_) {}
    });
  }
}
