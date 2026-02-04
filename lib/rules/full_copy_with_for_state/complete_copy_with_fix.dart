part of 'incomplete_copy_with_rule.dart';

class CompleteCopyWithFix extends ResolvedCorrectionProducer {
  CompleteCopyWithFix({required super.context});
  static const FixKind _kind = FixKind(
    'mad_lint.fix.copyWith.complete',
    DartFixKindPriority.standard,
    'Add missed fields in copyWith method',
  );

  @override
  FixKind get fixKind => _kind;

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  Future<void> compute(ChangeBuilder builder) async {
    final MethodDeclaration? method = node
        .thisOrAncestorOfType<MethodDeclaration>();
    if (method == null) return;
    if (method.name.lexeme != CopyWithConfig.methodName) return;

    final ClassDeclaration? classDecl = method
        .thisOrAncestorOfType<ClassDeclaration>();
    if (classDecl == null) return;

    final CopyWithAnalysis? result = analyze(classDecl);
    if (result == null) return;

    final MethodDeclaration? copyWith = result.copyWithMethod;
    if (copyWith == null) return;

    final MissingData missing = result.missing;
    if (!missing.isNotEmpty) return;

    final FormalParameterList? paramsList = copyWith.parameters;
    final InstanceCreationExpression? creation = findReturnedInstanceCreation(
      copyWith,
    );

    await builder.addDartFileEdit(file, (DartFileEditBuilder edit) {
      // 1) дополняем параметры
      if (paramsList != null && missing.paramsFields.isNotEmpty) {
        // Для именованных параметров нужно вставлять перед rightDelimiter (}),
        // а не перед rightParenthesis ())
        final Token? rightDelimiter = paramsList.rightDelimiter;
        final Token endToken = rightDelimiter ?? paramsList.rightParenthesis;
        final Token? prev = endToken.previous;
        final bool needsComma =
            prev != null &&
            prev.type != TokenType.COMMA &&
            paramsList.parameters.isNotEmpty;

        final StringBuffer buf = StringBuffer();
        // Если нет фигурных скобок для именованных параметров, добавляем их
        final bool hasNamedBraces = rightDelimiter != null;
        if (!hasNamedBraces) {
          buf.write('{');
        } else if (needsComma) {
          buf.write(', ');
        }

        for (final CopyWithField f in missing.paramsFields) {
          final String t = f.type.endsWith('?') ? f.type : '${f.type}?';
          buf.writeln('$t ${f.name},');
        }

        if (!hasNamedBraces) {
          buf.write('}');
        }
        edit.addSimpleInsertion(endToken.offset, buf.toString());
      }

      // 2) дополняем аргументы конструктора
      if (creation != null && missing.constructorFields.isNotEmpty) {
        final ArgumentList args = creation.argumentList;
        final Token endToken = args.rightParenthesis;
        final Token? prev = endToken.previous;

        final bool needsComma =
            prev != null &&
            prev.type != TokenType.COMMA &&
            args.arguments.isNotEmpty;

        final StringBuffer buf = StringBuffer(needsComma ? ', ' : '');
        for (final CopyWithField f in missing.constructorFields) {
          final String n = f.name;
          buf.writeln('$n: $n ?? this.$n,');
        }

        edit.addSimpleInsertion(endToken.offset, buf.toString());
      }

      try {
        edit.format(method.sourceRange);
      } catch (_) {}
    });
  }
}
