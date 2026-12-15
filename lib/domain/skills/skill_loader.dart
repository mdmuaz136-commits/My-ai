import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// স্কিল (§9): ফোল্ডার + SKILL.md (frontmatter: name, description)।
/// Progressive loading: পুরো ইনস্ট্রাকশন skill_load টুলে চাপা পড়ে।
class SkillInfo {
  const SkillInfo({
    required this.slug,
    required this.title,
    required this.description,
    required this.folderPath,
    required this.instructions,
    required this.enabled,
  });

  final String slug;
  final String title;
  final String description;
  final String folderPath;
  final String instructions;
  final bool enabled;

  /// এজেন্টের প্রম্পটে যাওয়া সংক্ষিপ্ত রূপ।
  String get summary => 'Skill "$title" ($slug): $description';
}

class SkillLoader {
  Directory? _dir;

  Future<Directory> dir() async {
    final existing = _dir;
    if (existing != null) return existing;
    final docs = await getApplicationDocumentsDirectory();
    final d = Directory(p.join(docs.path, 'skills'));
    if (!d.existsSync()) d.createSync(recursive: true);
    _dir = d;
    return d;
  }

  /// প্রথম চালুতে ৩টি starter skill বসানো (§9)।
  Future<void> ensureStarterSkills() async {
    final d = await dir();
    final seed = <String, String>{
      'code-review': '''---
name: code-review
description: Careful review of code in this project with prioritized findings
---
1. List all changed or key files with file_list.
2. Read each file with file_read.
3. Find bugs, security issues, and readability problems.
4. Report findings in order: critical bugs, security, then style.
5. Suggest the smallest safe fix for each finding.
''',
      'project-scaffold': '''---
name: project-scaffold
description: Create a small new project structure inside the active project
---
1. Ask the user for project type and name via ask_user.
2. Create folders and entry files with file_write.
3. Write a short README.md explaining how to run it.
4. Verify with file_list.
''',
      'research-report': '''---
name: research-report
description: Research a topic on the web and produce a structured Bengali/English report
---
1. Break the topic into 3-5 sub-questions.
2. Use web_search for each sub-question.
3. Read the top 2-3 pages with web_fetch.
4. Write a structured report with sources.
5. Save it as a .md file with file_write if the user asked.
''',
    };
    for (final entry in seed.entries) {
      final folder = Directory(p.join(d.path, entry.key));
      if (!folder.existsSync()) {
        folder.createSync(recursive: true);
        File(p.join(folder.path, 'SKILL.md')).writeAsStringSync(entry.value);
      }
    }
  }

  Future<List<SkillInfo>> list() async {
    final d = await dir();
    await ensureStarterSkills();
    final out = <SkillInfo>[];
    for (final folder in d.listSync().whereType<Directory>()) {
      final skillFile = File(p.join(folder.path, 'SKILL.md'));
      if (!skillFile.existsSync()) continue;
      final content = skillFile.readAsStringSync();
      final parsed = _parseFrontmatter(content);
      out.add(SkillInfo(
        slug: p.basename(folder.path),
        title: parsed['name'] ?? p.basename(folder.path),
        description: parsed['description'] ?? '',
        folderPath: folder.path,
        instructions: parsed['body'] ?? '',
        enabled: true,
      ));
    }
    return out;
  }

  /// প্রম্পটে যাওয়া সংক্ষিপ্ত ম্যাচ (কীওয়ার্ড স্কোরিং)।
  Future<String> matchToTask(String task) async {
    final skills = await list();
    if (skills.isEmpty) return '';
    final keywords = task.toLowerCase().split(RegExp(r'[^a-z0-9\u0980-\u09FF]+')).toSet();
    String? best;
    var bestScore = 0;
    for (final s in skills) {
      final text = '${s.title} ${s.description} ${s.slug}'.toLowerCase();
      var score = 0;
      for (final k in keywords) {
        if (k.length > 2 && text.contains(k)) score++;
      }
      if (score > bestScore) {
        bestScore = score;
        best = s.summary;
      }
    }
    return best ?? '';
  }

  /// skill_load: পুরো ইনস্ট্রাকশন ফেরত।
  Future<String> loadBySlug(String slug) async {
    final d = await dir();
    final file = File(p.join(d.path, slug, 'SKILL.md'));
    if (!file.existsSync()) return 'ERROR: skill "$slug" not found.';
    return file.readAsStringSync();
  }
}

/// সহজ frontmatter পার্স (name/description/body)।
Map<String, String> _parseFrontmatter(String content) {
  final result = <String, String>{};
  var body = content;
  final m = RegExp(r'^---\s*\n([\s\S]*?)\n---\s*\n?').firstMatch(content);
  if (m != null) {
    body = content.substring(m.end);
    for (final line in m.group(1)!.split('\n')) {
      final kv = line.split(':');
      if (kv.length >= 2) {
        result[kv.first.trim()] = kv.sublist(1).join(':').trim();
      }
    }
  }
  result['body'] = body.trim();
  return result;
}
