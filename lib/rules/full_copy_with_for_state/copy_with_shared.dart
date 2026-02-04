import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:collection/collection.dart';
import 'package:mad_lint/utils/analyzer_extensions/class_node_extension.dart';

class CopyWithField {
  const CopyWithField({required this.name, required this.type});
  final String name;
  final String type;
}

class MissingData {
  const MissingData({
    required this.constructorFields,
    required this.paramsFields,
  });
  final List<CopyWithField> constructorFields;
  final List<CopyWithField> paramsFields;

  bool get isNotEmpty =>
      constructorFields.isNotEmpty || paramsFields.isNotEmpty;
}

class CopyWithAnalysis {
  const CopyWithAnalysis({
    required this.className,
    required this.fields,
    required this.ctorFields,
    required this.copyWithMethod,
    required this.missing,
  });

  final String className;
  final List<CopyWithField> fields;
  final Set<String> ctorFields;
  final MethodDeclaration? copyWithMethod;
  final MissingData missing;
}

class CopyWithConfig {
  static const String methodName = 'copyWith';
  static const String patternSuffix = 'State';
  static const String defaultType = 'dynamic';
}

bool isTargetStateClass(ClassDeclaration node) =>
    node.namePart.typeName.lexeme.endsWith(CopyWithConfig.patternSuffix);

List<CopyWithField> instanceFields(ClassElement classEl) {
  final List<CopyWithField> out = <CopyWithField>[];
  for (final FieldElement field in classEl.fields) {
    if (field.isStatic || !field.isOriginDeclaration) continue;
    final String typeText = field.type.getDisplayString();
    out.add(
      CopyWithField(
        name: field.displayName,
        type: typeText.isEmpty ? CopyWithConfig.defaultType : typeText,
      ),
    );
  }
  return out;
}

/// Берём поля, которые реально участвуют в создании через `this.<field>` / `super.<field>`
/// из "главного" конструктора (без имени). При желании можно расширить до всех ctor.
Set<String> constructorFieldFormals(ClassDeclaration node) {
  final ConstructorDeclaration? ctor = node.classMembers
      .whereType<ConstructorDeclaration>()
      .firstWhereOrNull((ConstructorDeclaration c) => c.name == null);
  if (ctor == null) return <String>{};

  final Set<String> out = <String>{};

  for (final FormalParameter param in ctor.parameters.parameters) {
    final FormalParameter inner = param is DefaultFormalParameter
        ? param.parameter
        : param;

    if (inner is FieldFormalParameter) {
      out.add(inner.name.lexeme);
    } else if (inner is SuperFormalParameter) {
      out.add(inner.name.lexeme);
    }
  }

  return out;
}

InstanceCreationExpression? findReturnedInstanceCreation(
  MethodDeclaration method,
) {
  final FunctionBody body = method.body;

  // => ClassName(...)
  if (body is ExpressionFunctionBody) {
    final Expression expression = body.expression;
    return expression is InstanceCreationExpression ? expression : null;
  }

  // { return ClassName(...); }
  if (body is BlockFunctionBody) {
    for (final Statement statement in body.block.statements) {
      if (statement is ReturnStatement) {
        final Expression? expression = statement.expression;
        return expression is InstanceCreationExpression ? expression : null;
      }
    }
  }

  return null;
}

MissingData computeMissing(
  MethodDeclaration copyWithMethod,
  List<CopyWithField> allFields,
  Set<String> ctorFields,
) {
  final Map<String, CopyWithField> fieldByName = <String, CopyWithField>{
    for (final CopyWithField f in allFields) f.name: f,
  };

  final List<CopyWithField> missingParams = _missingCopyWithParameters(
    copyWithMethod,
    fieldByName,
    ctorFields,
  );
  final List<CopyWithField> missingCtorArgs = _missingReturnedFields(
    copyWithMethod,
    fieldByName,
    ctorFields,
  );

  return MissingData(
    constructorFields: missingCtorArgs,
    paramsFields: missingParams,
  );
}

List<CopyWithField> _missingCopyWithParameters(
  MethodDeclaration method,
  Map<String, CopyWithField> fieldByName,
  Set<String> ctorFields,
) {
  final Set<String> params = <String>{};

  final FormalParameterList? list = method.parameters;
  if (list != null) {
    for (final FormalParameter param in list.parameters) {
      final FormalParameter inner = param is DefaultFormalParameter
          ? param.parameter
          : param;
      final String? name = inner.name?.lexeme;
      if (name != null) params.add(name);
    }
  }

  final List<CopyWithField> missing = <CopyWithField>[];
  for (final String name in ctorFields) {
    if (!params.contains(name)) {
      final CopyWithField? field = fieldByName[name];
      if (field != null) missing.add(field);
    }
  }
  return missing;
}

List<CopyWithField> _missingReturnedFields(
  MethodDeclaration method,
  Map<String, CopyWithField> fieldByName,
  Set<String> ctorFields,
) {
  final InstanceCreationExpression? creation = findReturnedInstanceCreation(
    method,
  );
  if (creation == null) return const <CopyWithField>[];

  final Set<String> returned = <String>{};
  for (final Expression arg in creation.argumentList.arguments) {
    if (arg is NamedExpression) {
      returned.add(arg.name.label.name);
    }
  }

  final List<CopyWithField> missing = <CopyWithField>[];
  for (final String name in ctorFields) {
    if (!returned.contains(name)) {
      final CopyWithField? field = fieldByName[name];
      if (field != null) missing.add(field);
    }
  }
  return missing;
}

/// Единый анализ точки входа (удобно и для rules, и для fixes)
CopyWithAnalysis? analyze(ClassDeclaration node) {
  if (!isTargetStateClass(node)) return null;

  final ClassElement? classEl = node.declaredFragment?.element;
  if (classEl == null) return null;

  final List<CopyWithField> fields = instanceFields(classEl);
  if (fields.isEmpty) return null;

  final Set<String> ctorFields = constructorFieldFormals(node);
  if (ctorFields.isEmpty) return null;

  final MethodDeclaration? copyWith = node.getMethod(CopyWithConfig.methodName);
  if (copyWith == null) {
    return CopyWithAnalysis(
      className: node.namePart.typeName.lexeme,
      fields: fields,
      ctorFields: ctorFields,
      copyWithMethod: null,
      missing: const MissingData(
        constructorFields: <CopyWithField>[],
        paramsFields: <CopyWithField>[],
      ),
    );
  }

  final MissingData missing = computeMissing(copyWith, fields, ctorFields);
  return CopyWithAnalysis(
    className: node.namePart.typeName.lexeme,
    fields: fields,
    ctorFields: ctorFields,
    copyWithMethod: copyWith,
    missing: missing,
  );
}
