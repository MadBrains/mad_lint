part of 'required_full_props.dart';

class RequiredFullPropsFix extends ResolvedCorrectionProducer {
  RequiredFullPropsFix({required super.context});
  static const FixKind _kind = FixKind(
    'mad_lint.fix.requiredFullProps.addMissing',
    DartFixKindPriority.standard,
    'Add missing fields to props.',
  );

  @override
  FixKind get fixKind => _kind;

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  Future<void> compute(ChangeBuilder builder) async {
    final MethodDeclaration? propsGetter = node
        .thisOrAncestorOfType<MethodDeclaration>();
    if (propsGetter == null) return;

    final ClassDeclaration? classDecl = propsGetter
        .thisOrAncestorOfType<ClassDeclaration>();
    if (classDecl == null) return;

    final ClassElement? classEl = classDecl.declaredFragment?.element;
    if (classEl == null) return;

    if (!_isEquatableish(classEl)) return;

    final ListLiteral? list = _extractPropsListLiteral(propsGetter);
    if (list == null) return;

    final Set<String> allFields = _finalInstanceFieldNames(classEl);
    if (allFields.isEmpty) return;

    final Set<String> inProps = _collectFieldRefsFromProps(list);
    final Set<String> missing = allFields.difference(inProps);
    if (missing.isEmpty) return;

    // Определим стиль: если где-то в props есть this.foo, будем писать this.<field>.
    final bool usesThisStyle = _propsUsesThisPrefix(list);

    // Если в списке есть ...super.props, добавим после него; иначе — перед ']'
    final int insertOffset =
        _findOffsetAfterSuperPropsSpread(list) ?? list.rightBracket.offset;

    final String insertion = _buildInsertion(
      list: list,
      fields: missing.toList()..sort(),
      usesThisStyle: usesThisStyle,
      insertAtEnd: insertOffset == list.rightBracket.offset,
    );

    await builder.addDartFileEdit(file, (DartFileEditBuilder editBuilder) {
      editBuilder.addSimpleInsertion(insertOffset, insertion);
      try {
        editBuilder.format(classDecl.sourceRange);
      } catch (_) {}
    });
  }

  /// --- fix helpers ---

  bool _propsUsesThisPrefix(ListLiteral list) {
    bool found = false;

    void visitExpr(Expression x) {
      if (x is PrefixedIdentifier && x.prefix.name == 'this') {
        found = true;
        return;
      }
      if (x is PropertyAccess) {
        final Expression? target = x.target;
        if (target is ThisExpression) {
          found = true;
          return;
        }
      }
      if (x is ParenthesizedExpression) visitExpr(x.expression);
      if (x is AsExpression) visitExpr(x.expression);
    }

    void visitEl(CollectionElement e) {
      if (e is Expression) visitExpr(e);
      if (e is IfElement) {
        visitEl(e.thenElement);
        final CollectionElement? elseEl = e.elseElement;
        if (elseEl != null) visitEl(elseEl);
      }
      if (e is ForElement) visitEl(e.body);
    }

    for (final CollectionElement e in list.elements) {
      visitEl(e);
      if (found) break;
    }
    return found;
  }

  /// Ищем `...super.props` и возвращаем offset сразу ПОСЛЕ этого spread-элемента.
  int? _findOffsetAfterSuperPropsSpread(ListLiteral list) {
    for (final CollectionElement e in list.elements) {
      if (e is! SpreadElement) continue;
      final Expression expr = e.expression;

      // ...super.props
      if (expr is PropertyAccess &&
          expr.target is SuperExpression &&
          expr.propertyName.name == 'props') {
        // Вставка после spread, но до возможной запятой/пробелов.
        // Обычно норм: e.end.
        return e.end;
      }
    }
    return null;
  }

  String _buildInsertion({
    required ListLiteral list,
    required List<String> fields,
    required bool usesThisStyle,
    required bool insertAtEnd,
  }) {
    final Token? beforeRightBracket = list.rightBracket.previous;

    final bool listEndsWithComma =
        beforeRightBracket != null && beforeRightBracket.lexeme == ',';

    final String prefixComma = (() {
      if (!insertAtEnd) {
        // вставляем после spread. Если после spread уже есть запятая (редко), не добавляем.
        return ', ';
      }
      // вставка в конец
      if (list.elements.isEmpty) return '';
      return listEndsWithComma ? ' ' : ', ';
    })();

    final String items = fields
        .map((String f) => usesThisStyle ? 'this.$f' : f)
        .join(', ');
    return '$prefixComma$items';
  }
}
