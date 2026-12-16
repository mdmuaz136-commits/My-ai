
import '../memory/distillation.dart';
import '../memory/memory_manager.dart';
import 'dart:io';

import '../skills/skill_loader.dart';
import 'tool.dart';

/// memory_read — হাইব্রিড র‍্যাঙ্ক করা মেমরি (safe)।
/// `id` দিলে সেই মেমরির পুরো L2 কনটেন্ট, নাহলে কোয়েরি দিয়ে টায়ার্ড ফলাফল।
class MemoryReadTool extends AgentTool {
  MemoryReadTool(this._memory);
  final MemoryManager _memory;

  @override
  String get name => 'memory_read';
  @override
  String get description =>
      'Read long-term memory. Pass "id" for full details of one memory, '
      'or "query" to search ranked memories (L0 index + top L1 overviews).';
  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'id': {'type': 'integer', 'description': 'memory id from the index'},
          'query': {'type': 'string'},
        },
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final id = args['id'];
    if (id is int || (id is String && int.tryParse(id) != null)) {
      final full =
          await _memory.readFull(id is int ? id : int.parse(id as String));
      return full.isEmpty
          ? '(no memory with that id)'
          : '[MEMORY id=$id FULL]\n$full';
    }
    final result = await _memory.retrieve(args['query']?.toString() ?? '');
    return result.isEmpty ? '(no relevant memories)' : result;
  }
}

class MemoryWriteTool extends AgentTool {
  MemoryWriteTool(this._memory);
  final MemoryManager _memory;

  @override
  String get name => 'memory_write';
  @override
  String get description =>
      'Save a long-term user preference or fact to memory (never secrets). '
      'Duplicates are merged automatically.';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'title': {'type': 'string', 'description': 'short unique title'},
          'summary': {
            'type': 'string',
            'description': '1-line L0 index / 2-3 line L1 overview'
          },
          'content': {'type': 'string', 'description': 'full markdown (L2)'},
          'category': {
            'type': 'string',
            'description': 'profile | preference | project | topic'
          },
          'importance': {'type': 'integer', 'description': '1-5'},
        },
        'required': ['title', 'content'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final id = await _memory.save(
      title: args['title'].toString(),
      l0: (args['summary'] ?? args['title']).toString(),
      l1: args['summary']?.toString(),
      l2Content: args['content'].toString(),
      category: args['category']?.toString() ?? 'topic',
      importance: args['importance'] is int
          ? args['importance'] as int
          : int.tryParse('${args['importance']}') ?? 3,
    );
    return 'Memory saved (id=$id, duplicates merged if any).';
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
    final note = m.note;
    await memory.save(
      title: note.length <= 60 ? note : note.substring(0, 60),
      l0: note.length <= 100 ? note : '${note.substring(0, 100)}…',
      l1: note,
      l2Content: note,
      category: 'preference',
      importance: 3,
    );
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

