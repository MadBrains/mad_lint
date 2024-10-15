import 'package:mad_lint/src/copy_with/copy_with_field.dart';

class MissingData {
  const MissingData({required this.constructorFields, required this.paramsFields});

  final Iterable<CopyWithField> constructorFields;
  final Iterable<CopyWithField> paramsFields;

  bool get isNotEmpty => constructorFields.isNotEmpty || paramsFields.isNotEmpty;

  @override
  String toString() {
    return 'MissingData(constructorFields: $constructorFields, paramsFields: $paramsFields)';
  }
}
