import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/source/source_range.dart';

extension SyntacticEntitySourceRange on SyntacticEntity {
  /// A [SourceRange] based on [offset] + [length]
  SourceRange get sourceRange => SourceRange(offset, length);
}
