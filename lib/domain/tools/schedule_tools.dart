import 'tool.dart';
import '../scheduler/scheduler.dart';

/// M8 (§11): এজেন্ট নিজেই শিডিউল টাস্ক তৈরি করতে পারে —
/// args: title, prompt, kind ('once'|'daily'|'weekly'|'custom'), spec
/// (once → epoch-millis; daily → 'HH:mm'; weekly → '<1-7>,HH:mm';
/// custom → 'every:<minutes>')।
class ScheduleTaskTool extends AgentTool {
  ScheduleTaskTool(this._scheduler);

  final Scheduler _scheduler;

  @override
  String get name => 'schedule_task';

  @override
  String get description =>
      'Create a scheduled task that runs this agent later. '
      'kind: once|daily|weekly|custom. spec: once=epoch-millis, '
      "daily='HH:mm', weekly='<1-7>,HH:mm' (1=Mon), custom='every:<minutes>'.";

  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'required': ['title', 'prompt', 'kind'],
        'properties': {
          'title': {'type': 'string'},
          'prompt': {'type': 'string'},
          'kind': {
            'type': 'string',
            'enum': ['once', 'daily', 'weekly', 'custom'],
          },
          'spec': {'type': 'string'},
        },
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final title = (args['title'] as String?)?.trim() ?? '';
    final prompt = (args['prompt'] as String?)?.trim() ?? '';
    final kind = (args['kind'] as String?)?.trim() ?? '';
    if (title.isEmpty || prompt.isEmpty || kind.isEmpty) {
      return 'Error: title, prompt and kind are required.';
    }
    final spec = (args['spec'] as String?)?.trim();
    try {
      final id = await _scheduler.addTask(
        title: title,
        prompt: prompt,
        kind: kind,
        spec: spec,
      );
      return 'Scheduled task #$id created ($kind${spec == null ? '' : ' $spec'}). '
          'It will run in the background when due.';
    } catch (e) {
      return 'Error: could not create task — $e';
    }
  }
}
