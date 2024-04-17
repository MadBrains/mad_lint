# Mad Linter

## Rules

**full_mapped_fields** - проверка наличия всех полей в геттере при использовании миксина Stringify
**stringify_events** - предупреждение об отсутствие миксина stringify у классов <name>Event
**stringify_states** - предупреждение об отсутствие миксина stringify у классов <name>State
**stringify_dtos** - предупреждение об отсутствие миксина stringify у классов <name>Dto
**stringify_models** - предупреждение об отсутствие миксина stringify у классов <name>Model

**full_copy_with** - проверка наличия всех полей в методе copyWith у классов <name>State

## Настройка analysis_options.yaml
```
analyzer:
   plugins:
     - custom_lint
```

Если вы не хотите использовать все правила, то можно прописать конкретные следующим образом:
```
custom_lint:
  enable_all_lint_rules: false
  rules:
    - lint_rule
```

Отключение конкретного правила:
```
custom_lint:
  rules:
    - lint_rule: false
```


## P.S
Не ругайтесь на него, он еще совсем маленький и иногда может подвисать.
Просто подождите немного. 
Спасибо)