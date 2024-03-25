import 'package:custom_lint_builder/custom_lint_builder.dart';
import 'package:mad_lint/src/full_copy_with_for_state.dart';
import 'package:mad_lint/src/rules.dart';

PluginBase createPlugin() => _ExampleLinter();

class _ExampleLinter extends PluginBase {

  @override
  List<LintRule> getLintRules(CustomLintConfigs configs) => <LintRule>[
    const FullMappedFields(),
    const FullCopyWith(),
    Stringify.events(),
    Stringify.states(),
    Stringify.dtos(),
    Stringify.models(),
  ];
}