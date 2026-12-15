
import '../memory/distillation.dart';
import '../memory/memory_manager.dart';
import 'dart:io';

import '../skills/skill_loader.dart';
import 'tool.dart';

/// memory_read / memory_write — স্থায়ী ব্যবহারকারী তথ্য (safe)।
class MemoryReadTool extends AgentTool {
  MemoryReadTool(this._memory);
  final MemoryManager _memory;

  @override
  String get name => 'memory_read';
  @override
  String get description =>
      'Search long-term memory notes relevant to the current task.';
  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'query': {'type': 'string'},
        },
        'required': ['query'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async =>
      await _memory.retrieve(args['query'].toString()) == ''
          ? '(no relevant memories)'
          : await _memory.retrieve(args['query'].toString());
}

class MemoryWriteTool extends AgentTool {
  MemoryWriteTool(this._memory);
  final MemoryManager _memory;

  @override
  String get name => 'memory_write';
  @override
  String get description =>
      'Save a long-term user preference or fact to memory (never secrets).';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'file': {'type': 'string', 'description': 'e.g. preferences, profile'},
          'content': {'type': 'string'},
        },
        'required': ['file', 'content'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final existing = await _memory.read(args['file'].toString());
    await _memory.write(
        args['file'].toString(), '$existing\n${args['content']}'.trim());
    return 'Memory saved to ${args['file']}.md';
  }
}

/// skill_load — ম্যাচ হওয়া স্কিলের পুরো ইনস্ট্রাকশন (safe)।
class SkillLoadTool extends AgentTool {
  SkillLoadTool(this._skills);
  final SkillLoader _skills;

  @override
  String get name => 'skill_load';
  @override
  String get description =>
      'Load full instructions of a skill by slug (e.g. code-review).';
  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'slug': {'type': 'string'},
        },
        'required': ['slug'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async =>
      _skills.loadBySlug(args['slug'].toString());
}

/// `<memory_save>` / `<skill_save>` প্রসেস করা — রান শেষে কন্ট্রোলার ডাকে।
/// মেমরি আপডেটে এক-ট্যাপ অনুমোদন (§5.1) — এখানে auto-approve=false হলে বাদ যায়।
Future<String> distillFromOutput(
  String output, {
  required MemoryManager memory,
  required SkillLoader skills,
  bool approveMemory = true,
}) async {
  final result = parseDistillationTags(output);
  if (result.isEmpty) return output;

  for (final m in result.memories) {
    if (!approveMemory) continue;
    final existing = await memory.read('learned');
    await memory.write('learned', '$existing\n- $m'.trim());
  }
  for (final s in result.skills) {
    final dir = await skills.dir();
    final folder = Directory('${dir.path}/${s.slug}');
    if (folder.existsSync()) continue;
    folder.createSync(recursive: true);
    File('${folder.path}/SKILL.md').writeAsStringSync(
      '---\nname: ${s.slug}\ndescription: (auto-saved skill)\n---\n'
      '${s.steps.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n')}\n',
    );
  }
  return result.cleanedText;
}

