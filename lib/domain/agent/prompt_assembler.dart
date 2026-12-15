import 'package:intl/intl.dart';

import '../models/models.dart';
import 'soul.dart';

/// Dynamic Context layer (§5.1) — প্রতি API কলের আগে system prompt তৈরি।
/// Pure ফাংশন — ইউনিট টেস্টযোগ্য।
class AssembledPrompt {
  const AssembledPrompt({required this.systemMessage});

  final String systemMessage;
}

AssembledPrompt assemblePrompt({
  required DateTime now,
  required String deviceContext,
  required List<ToolSpec> tools,
  String soulPrompt = defaultSoulPrompt,
  String memoryNotes = '',
  String matchedSkills = '',
}) {
  final toolLines = tools.isEmpty
      ? '(no tools available for this run)'
      : [
          for (final t in tools)
            '- ${t.name}: ${t.description} '
                'args: ${_schemaSummary(t.parametersJsonSchema)}',
        ].join('\n');

  final system = StringBuffer()
    ..writeln(soulPrompt.trim())
    ..writeln()
    ..writeln('## RUNTIME CONTEXT (INJECTED BY ANDROID HARNESS)')
    ..writeln('- Current Date & Time: '
        '${DateFormat('yyyy-MM-dd HH:mm').format(now)} (local)')
    ..writeln('- Device & App State: $deviceContext')
    ..writeln('- Available Tools:')
    ..writeln(toolLines)
    ..writeln()
    ..writeln('## PERSISTENT USER MEMORY')
    ..writeln(memoryNotes.isEmpty ? '(none)' : memoryNotes)
    ..writeln()
    ..writeln('## REUSABLE SKILLS (MATCHED TO CURRENT TASK)')
    ..writeln(matchedSkills.isEmpty ? '(none matched)' : matchedSkills)
    ..writeln()
    ..writeln('## MEMORY & SKILL EXTRACTION FORMAT (OPTIONAL END TAGS)')
    ..writeln('When a task reveals a long-term user preference or a reusable '
        'workflow, append at the very end:')
    ..writeln('<memory_save>Key fact or preference to remember</memory_save>')
    ..writeln('<skill_save name="skill_slug">1. Step one... '
        '2. Step two...</skill_save>');

  return AssembledPrompt(systemMessage: system.toString());
}

/// JSON Schema থেকে সংক্ষিপ্ত আর্গুমেন্ট তালিকা, যেমন: (query: string)।
String _schemaSummary(Map<String, dynamic> schema) {
  final props = schema['properties'];
  if (props is! Map<String, dynamic> || props.isEmpty) return '()';
  final parts = props.entries.map((e) {
    final type = (e.value is Map<String, dynamic>)
        ? (e.value as Map<String, dynamic>)['type'] ?? '?'
        : '?';
    return '${e.key}: $type';
  });
  return '(${parts.join(', ')})';
}
