class CopyWithField {
  const CopyWithField({
    required this.name,
    this.type = 'dynamic',
  });

  final String name;
  final String type;

  @override
  String toString() {
    return 'CopyWithField(name: $name, type: $type)';
  }
}
