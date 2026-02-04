part of 'missing_copy_with_rule.dart';

class AddCopyWithMethodFix extends ResolvedCorrectionProducer {
  AddCopyWithMethodFix({required super.context});

  static const FixKind _kind = FixKind(
    'mad_lint.fix.copyWith.addMethod',
    DartFixKindPriority.standard,
    'Add copyWith method',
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

    final CopyWithAnalysis? result = analyze(classDecl);
    if (result == null) return;

    if (result.copyWithMethod != null) return;

    final int insertOffset = classDecl.classRightBracket.offset;

    final StringBuffer buf = StringBuffer()
      ..writeln()
      ..writeln('  ${result.className} ${CopyWithConfig.methodName}({');

    for (final CopyWithField field in result.fields) {
      final String type = field.type.endsWith('?')
          ? field.type
          : '${field.type}?';
      buf.writeln('    $type ${field.name},');
    }

    buf
      ..writeln('  }) {')
      ..writeln('    return ${result.className}(');

    // named args
    for (final CopyWithField field in result.fields) {
      final String n = field.name;
      buf.writeln('      $n: $n ?? this.$n,');
    }

    buf
      ..writeln('    );')
      ..writeln('  }')
      ..writeln();

    await builder.addDartFileEdit(file, (DartFileEditBuilder edit) {
      edit.addSimpleInsertion(insertOffset, buf.toString());
      try {
        edit.format(classDecl.sourceRange);
      } catch (_) {}
    });
  }
}
