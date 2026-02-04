import 'package:analyzer/dart/ast/ast.dart';
import 'package:collection/collection.dart';
import 'package:mad_lint/utils/analyzer_extensions/class_node_extension.dart';

class MappedFieldsConfig {
  static const String stringifyMixinName = 'Stringify';
  static const String mappedGetterName = 'mappedFields';
}

bool hasStringifyMixin(ClassDeclaration node) =>
    node.withClause?.mixinTypes.any(
      (NamedType t) => t.name.lexeme == MappedFieldsConfig.stringifyMixinName,
    ) ==
    true;

Iterable<FieldDeclaration> instanceFieldDecls(ClassDeclaration node) => node
    .classMembers
    .whereType<FieldDeclaration>()
    .where((FieldDeclaration f) => !f.isStatic);

Set<String> instanceFieldNames(ClassDeclaration node) {
  final Set<String> out = <String>{};
  for (final FieldDeclaration f in instanceFieldDecls(node)) {
    for (final VariableDeclaration v in f.fields.variables) {
      out.add(v.name.lexeme);
    }
  }
  return out;
}

MethodDeclaration? findMappedGetter(ClassDeclaration node) {
  return node.classMembers.whereType<MethodDeclaration>().firstWhereOrNull(
    (MethodDeclaration m) =>
        m.isGetter && m.name.lexeme == MappedFieldsConfig.mappedGetterName,
  );
}

SetOrMapLiteral? mappedGetterMapLiteral(MethodDeclaration getter) {
  final FunctionBody body = getter.body;
  if (body is! ExpressionFunctionBody) return null;
  final Expression e = body.expression;
  return e is SetOrMapLiteral ? e : null;
}

Iterable<MapLiteralEntry> mapEntries(SetOrMapLiteral map) =>
    map.elements.whereType<MapLiteralEntry>();

/// Возвращает имена полей, которые уже "присутствуют" как value = SimpleIdentifier
Set<String> mappedValueIdentifiers(SetOrMapLiteral map) {
  final Set<String> out = <String>{};
  for (final MapLiteralEntry entry in mapEntries(map)) {
    final Expression v = entry.value;
    if (v is SimpleIdentifier) out.add(v.name);
  }
  return out;
}

/// Проверка mismatch: ключ 'x' и значение x
bool isKeyValueMismatch(MapLiteralEntry entry) {
  if (entry.value is! SimpleIdentifier) return false;
  if (entry.key is! SimpleStringLiteral) return false;

  final String key = (entry.key as SimpleStringLiteral).stringValue ?? '';
  final String value = (entry.value as SimpleIdentifier).name;
  return key != value;
}
