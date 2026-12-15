/// `<memory_save>` ও `<skill_save>` ট্যাগ পার্সার (§5.1 distillation)।
/// Pure — টেস্টযোগ্য।
class DistilledMemory {
  const DistilledMemory(this.note);
  final String note;
}

class DistilledSkill {
  const DistilledSkill({required this.slug, required this.steps});
  final String slug;
  final List<String> steps;
}

class DistillationResult {
  const DistillationResult({
    this.memories = const [],
    this.skills = const [],
    this.cleanedText = '',
  });

  final List<DistilledMemory> memories;
  final List<DistilledSkill> skills;
  final String cleanedText;

  bool get isEmpty => memories.isEmpty && skills.isEmpty;
}

DistillationResult parseDistillationTags(String modelOutput) {
  final memories = <DistilledMemory>[];
  for (final m
      in RegExp(r'<memory_save>([\s\S]*?)</memory_save>')
          .allMatches(modelOutput)) {
    final note = m.group(1)!.trim();
    if (note.isNotEmpty) memories.add(DistilledMemory(note));
  }

  final skills = <DistilledSkill>[];
  for (final m
      in RegExp(r'<skill_save\s+name="([^"]+)">([\s\S]*?)</skill_save>')
          .allMatches(modelOutput)) {
    final slug = m.group(1)!.trim();
    final body = m.group(2)!.trim();
    final steps = [
      for (final line in body.split('\n'))
        ..._splitNumbered(line.trim()),
    ];
    if (slug.isNotEmpty && steps.isNotEmpty) {
      skills.add(DistilledSkill(slug: slug, steps: steps));
    }
  }

  final cleaned = modelOutput
      .replaceAll(RegExp(r'<memory_save>[\s\S]*?</memory_save>'), '')
      .replaceAll(RegExp(r'<skill_save\s+name="[^"]+">[\s\S]*?</skill_save>'), '')
      .trim();

  return DistillationResult(
      memories: memories, skills: skills, cleanedText: cleaned);
}

/// এক লাইনে "1. a. 2. b." এলেও আলাদা ধাপ করা।
List<String> _splitNumbered(String line) {
  if (line.isEmpty) return const [];
  final matches =
      RegExp(r'\d+[.)]\s*').allMatches(line).toList();
  if (matches.length <= 1) {
    return [line.replaceFirst(RegExp(r'^\d+[.)]\s*'), '')];
  }
  final steps = <String>[];
  for (var i = 0; i < matches.length; i++) {
    final start = matches[i].end;
    final end = i + 1 < matches.length ? matches[i + 1].start : line.length;
    final step = line.substring(start, end).trim();
    if (step.isNotEmpty) steps.add(step);
  }
  return steps;
}
