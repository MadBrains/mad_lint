import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_dart.dart';
import 'package:collection/collection.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

class RequiredFullProps extends DartLintRule {
  const RequiredFullProps() : super(code: _code);

  static const LintCode _code = LintCode(
    name: 'required_full_props',
    problemMessage: _notAllFieldsError,
    errorSeverity: DiagnosticSeverity.ERROR,
  );

  static const String _notAllFieldsError =
      'All final fields must be included in props. '
      'Fix is available only on the first field with this issue.';

  @override
  List<Fix> getFixes() => <Fix>[_NotAllFieldsFix()];

  @override
  void run(
    CustomLintResolver resolver,
    DiagnosticReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addClassDeclaration((ClassDeclaration node) {
      final ClassElement? classElement = node.declaredFragment?.element;
      if (classElement == null) return;

      final bool isEquatable = classElement.allSupertypes.any(
        (InterfaceType t) => t.element.name == 'Equatable',
      );
      if (!isEquatable) return;

      final Set<String> finalFields = <String>{
        for (final FieldElement field in classElement.fields)
          if (!field.isStatic && field.isFinal) field.name ?? '',
      };

      final MethodDeclaration? propsGetter =
          node.members.whereType<MethodDeclaration>().firstWhereOrNull(
                (MethodDeclaration m) => m.name.lexeme == 'props' && m.isGetter,
              );
      if (propsGetter == null) return;

      final FunctionBody propsBody = propsGetter.body;
      if (propsBody is! ExpressionFunctionBody &&
          propsBody is! BlockFunctionBody) {
        return;
      }

      final Expression? propsExpression = propsBody is ExpressionFunctionBody
          ? propsBody.expression
          : (propsBody as BlockFunctionBody)
              .block
              .statements
              .whereType<ReturnStatement>()
              .firstOrNull
              ?.expression;

      if (propsExpression is! ListLiteral) return;

      final Set<String> inProps = <String>{
        for (final CollectionElement e in propsExpression.elements)
          if (e is Identifier) e.name,
      };

      final Set<String> missing = finalFields.difference(inProps);
      for (final String name in missing) {
        final VariableDeclaration? fieldNode = node.members
            .whereType<FieldDeclaration>()
            .expand((FieldDeclaration f) => f.fields.variables)
            .firstWhereOrNull(
              (VariableDeclaration v) => v.name.lexeme == name,
            );
        if (fieldNode != null) {
          reporter.atNode(fieldNode, _code);
        }
      }
    });
  }
}

class _NotAllFieldsFix extends DartFix {
  static const String _message = 'Add missing fields to props.';

  @override
  void run(
    CustomLintResolver resolver,
    ChangeReporter reporter,
    CustomLintContext context,
    Diagnostic analysisError,
    List<Diagnostic> others,
  ) {
    context.registry.addClassDeclaration((ClassDeclaration classDecl) {
      final bool isFirst = others
          .where((Diagnostic e) => e.diagnosticCode == analysisError.diagnosticCode)
          .every((Diagnostic e) => analysisError.offset <= e.offset);

      if (!isFirst) return;
      // Пропускаем, если это не тот класс, где ошибка
      if (!analysisError.sourceRange.intersects(classDecl.sourceRange)) return;

      final ClassElement? classElement = classDecl.declaredFragment?.element;
      if (classElement == null) return;

      // Ищем все final-поля, кроме static
      final Set<String> allFields = <String>{
        for (final FieldElement f in classElement.fields)
          if (!f.isStatic && f.isFinal) f.name ?? '',
      };

      // Ищем геттер props
      final MethodDeclaration? propsGetter =
          classDecl.members.whereType<MethodDeclaration>().firstWhereOrNull(
                (MethodDeclaration m) => m.name.lexeme == 'props' && m.isGetter,
              );
      if (propsGetter == null) return;

      if (propsGetter.body is! ExpressionFunctionBody) return;
      final ExpressionFunctionBody body =
          propsGetter.body as ExpressionFunctionBody;

      final Expression expr = body.expression;
      if (expr is! ListLiteral) return;

      final Set<String> currentFields = <String>{
        for (final CollectionElement e in expr.elements)
          if (e is SimpleIdentifier) e.name,
      };

      final Set<String> missingFields = allFields.difference(currentFields);
      if (missingFields.isEmpty) return;

      final ChangeBuilder changeBuilder = reporter.createChangeBuilder(
        message: _message,
        priority: 80,
      );

      changeBuilder.addDartFileEdit((DartFileEditBuilder builder) {
        final bool needsComma = expr.elements.isNotEmpty;
        final StringBuffer buffer = StringBuffer();
        if (needsComma) buffer.write(', ');
        buffer.writeAll(missingFields, ', ');

        builder.addSimpleInsertion(expr.rightBracket.offset, buffer.toString());

        try {
          builder.format(classDecl.sourceRange);
        } catch (_) {}
      });
    });
  }
}
