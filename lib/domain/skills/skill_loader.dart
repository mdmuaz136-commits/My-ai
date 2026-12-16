import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/logger.dart';

/// Upgrade 5: Claude Code / Claude AI-র স্ট্যান্ডার্ড Skill ও Plugin-এর
/// সাথে দুই-মুখী (import/export) সামঞ্জস্য।
///
/// সমর্থিত ইনপুট:
/// - একটি Skill ফোল্ডার (SKILL.md + scripts/ references/ assets/)
/// - Claude Code Plugin (`.claude-plugin/plugin.json`, `.claude/skills/`,
///   `.claude/commands/*.md`, `.mcp.json`)
/// - .zip / .skill আর্কাইভ বা GitHub URL
class SkillInfo {
  const SkillInfo({
    required this.slug,
    required this.title,
    required this.description,
    required this.folderPath,
    required this.instructions,
    required this.enabled,
    this.allowedTools = const [],
    this.argumentHint,
    this.model,
    this.disableModelInvocation = false,
    this.userInvocable = true,
    this.isCommand = false,
    this.scripts = const [],
    this.references = const [],
    this.assets = const [],
  });

  final String slug;
  final String title;
  final String description;
  final String folderPath;
  final String instructions;
  final bool enabled;
  final List<String> allowedTools;
  final String? argumentHint;
  final String? model;
  final bool disableModelInvocation;
  final bool userInvocable;
  final bool isCommand;
  final List<String> scripts;
  final List<String> references;
  final List<String> assets;

  /// এজেন্টের প্রম্পটে যাওয়া সংক্ষিপ্ত রূপ।
  String get summary => 'Skill "$title" ($slug): $description';

  /// মডেল নিজে থেকে এই স্কিল ব্যবহার করতে পারবে কি না।
  bool get modelInvocable => enabled && !disableModelInvocation;

  /// Slash-command হিসেবে দেখানো যাবে কি না।
  bool get slashInvocable => enabled && userInvocable;

  /// Claude frontmatter সব ক্ষেত্রসহ।
  String get claudeFrontmatter {
    final b = StringBuffer('---\n');
    b.writeln('name: $slug');
    if (description.isNotEmpty) b.writeln('description: $description');
    if (allowedTools.isNotEmpty) {
      b.writeln('allowed-tools: ${allowedTools.join(', ')}');
    }
    if (argumentHint != null && argumentHint!.isNotEmpty) {
      b.writeln('argument-hint: $argumentHint');
    }
    if (model != null && model!.isNotEmpty) b.writeln('model: $model');
    if (disableModelInvocation) b.writeln('disable-model-invocation: true');
    if (!userInvocable) b.writeln('user-invocable: false');
    b.writeln('---');
    return b.toString();
  }
}

/// একটি ইমপোর্টের ফলাফল — Library UI ও MCP রেজিস্ট্রি দুটোই এটা ব্যবহার করে।
class PluginImportReport {
  PluginImportReport({
    this.pluginName,
    List<String>? skillsImported,
    List<String>? commandsImported,
    List<McpServerImport>? mcpServers,
    List<String>? warnings,
  })  : skillsImported = skillsImported ?? [],
        commandsImported = commandsImported ?? [],
        mcpServers = mcpServers ?? [],
        warnings = warnings ?? [];

  String? pluginName;
  final List<String> skillsImported;
  final List<String> commandsImported;
  final List<McpServerImport> mcpServers;
  final List<String> warnings;

  bool get isEmpty =>
      skillsImported.isEmpty &&
      commandsImported.isEmpty &&
      mcpServers.isEmpty;
}

/// .mcp.json থেকে পড়া রিমোট MCP সার্ভার (Seek Hunter শুধু HTTP/SSE চালায়;
/// stdio সার্ভার হলে সৎ warning)।
class McpServerImport {
  const McpServerImport({required this.name, required this.url});

  final String name;
  final String url;
}

class SkillLoader {
  SkillLoader({Directory? baseDir, bool seedStarterSkills = true})
      : _baseDir = baseDir,
        _seedStarterSkills = seedStarterSkills;

  final Directory? _baseDir;
  final bool _seedStarterSkills;
  Directory? _dir;

  Future<Directory> dir() async {
    final overridden = _baseDir;
    if (overridden != null) return overridden;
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
    if (_seedStarterSkills) await ensureStarterSkills();
    final enabledMap = await _readEnabledMap(d);
    final out = <SkillInfo>[];
    for (final folder in d.listSync().whereType<Directory>()) {
      final isCommandsRoot = p.basename(folder.path) == 'commands';
      for (final skillDir in isCommandsRoot
          ? folder.listSync().whereType<Directory>()
          : <Directory>[folder]) {
        final skillFile = File(p.join(skillDir.path, 'SKILL.md'));
        if (!skillFile.existsSync()) continue;
        final content = skillFile.readAsStringSync();
        final parsed = _parseFrontmatter(content);
        final slug = p.basename(skillDir.path);
        out.add(SkillInfo(
          slug: slug,
          title: parsed['name'] ?? slug,
          description: parsed['description'] ?? '',
          folderPath: skillDir.path,
          instructions: parsed['body'] ?? '',
          enabled: enabledMap[slug] ?? true,
          allowedTools: _splitList(parsed['allowed-tools']),
          argumentHint: _emptyToNull(parsed['argument-hint']),
          model: _emptyToNull(parsed['model']),
          disableModelInvocation: parsed['disable-model-invocation'] == 'true',
          userInvocable: parsed['user-invocable'] != 'false',
          isCommand: isCommandsRoot,
          scripts: _listSubfolder(skillDir, 'scripts'),
          references: _listSubfolder(skillDir, 'references'),
          assets: _listSubfolder(skillDir, 'assets'),
        ));
      }
    }
    return out;
  }

  /// স্কিল enable/disable স্থায়ীভাবে সেভ (skills/.enabled.json)।
  Future<void> setEnabled(String slug, bool enabled) async {
    final d = await dir();
    final map = await _readEnabledMap(d);
    map[slug] = enabled;
    File(p.join(d.path, '.enabled.json'))
        .writeAsStringSync(jsonEncode(map));
  }

  Future<Map<String, bool>> _readEnabledMap(Directory d) async {
    final f = File(p.join(d.path, '.enabled.json'));
    if (!f.existsSync()) return {};
    try {
      final raw = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      return {
        for (final e in raw.entries) e.key: e.value == true,
      };
    } catch (_) {
      return {};
    }
  }

  /// প্রম্পটে যাওয়া সংক্ষিপ্ত ম্যাচ (কীওয়ার্ড স্কোরিং) — শুধু
  /// model-invocable ও enabled স্কিল।
  Future<String> matchToTask(String task) async {
    final skills = await list();
    final usable = skills.where((s) => s.modelInvocable).toList();
    if (usable.isEmpty) return '';
    final keywords =
        task.toLowerCase().split(RegExp(r'[^a-z0-9\u0980-\u09FF]+')).toSet();
    String? best;
    var bestScore = 0;
    for (final s in usable) {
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

  /// Chat-এর `/` autocomplete — সব enabled, user-invocable স্কিল ও command।
  Future<List<SkillInfo>> slashCommands() async {
    final skills = await list();
    return skills.where((s) => s.slashInvocable).toList()
      ..sort((a, b) => a.slug.compareTo(b.slug));
  }

  /// `/name arguments` ইনপুট নিয়ে $ARGUMENTS বদলে সম্পূর্ণ প্রম্পট ফেরত।
  /// মেলে না হলে null — তখন লেখাটা সাধারণ মেসেজ হিসেবেই যায়।
  Future<String?> resolveSlashCommand(String input) async {
    final m = RegExp(r'^/([A-Za-z0-9_-]+)\s*([\s\S]*)$').firstMatch(input.trim());
    if (m == null) return null;
    final name = m.group(1)!.toLowerCase();
    final args = m.group(2)?.trim() ?? '';
    for (final s in await slashCommands()) {
      if (s.slug.toLowerCase() != name && s.title.toLowerCase() != name) {
        continue;
      }
      if (s.isCommand) {
        return s.instructions.replaceAll('\$ARGUMENTS', args);
      }
      return '${s.instructions}\n\nUser arguments: $args';
    }
    return null;
  }

  // ===== Import =====

  /// ZIP বা .skill আর্কাইভ থেকে ইমপোর্ট (Claude Plugin লেআউট বোঝে)।
  Future<PluginImportReport> importFromZipBytes(List<int> bytes) async {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (e) {
      return PluginImportReport(
          warnings: ['Not a valid zip archive: $e']);
    }
    return _importEntries(
      names: [for (final f in archive.files) f.name],
      read: (name) {
        final f = archive.files.firstWhere((f) => f.name == name);
        return f.content as List<int>;
      },
    );
  }

  /// একটি ফোল্ডার (Claude Plugin বা Skill) থেকে ইমপোর্ট।
  Future<PluginImportReport> importFromFolder(Directory root) async {
    final files = <String, List<int>>{};
    for (final e in root.listSync(recursive: true).whereType<File>()) {
      final rel = p.relative(e.path, from: root.path);
      files[rel] = e.readAsBytesSync();
    }
    return _importEntries(
      names: files.keys.toList(),
      read: (name) => files[name]!,
    );
  }

  /// GitHub URL (repo বা repo/tree/branch/subpath) থেকে zip নামিয়ে ইমপোর্ট।
  Future<PluginImportReport> importFromGitHub(String url, {Dio? dio}) async {
    final parsed = _parseGitHubUrl(url);
    if (parsed == null) {
      return PluginImportReport(warnings: ['Not a valid GitHub URL: $url']);
    }
    final (owner, repo, branch, subPath) = parsed;
    final client = dio ?? Dio();
    client.options.receiveTimeout = const Duration(minutes: 5);
    Response<List<int>> res;
    try {
      res = await client.get<List<int>>(
        'https://codeload.github.com/$owner/$repo/zip/refs/heads/$branch',
        options: Options(responseType: ResponseType.bytes),
      );
    } catch (e) {
      return PluginImportReport(warnings: ['GitHub download failed: $e']);
    }
    final report = await importFromZipBytes(res.data ?? const []);
    if (subPath != null && subPath.isNotEmpty) {
      report.warnings.add(
          'Imported the whole repository; the sub-path "$subPath" could not '
          'be isolated inside a zip download.');
    }
    return report;
  }

  (String, String, String, String?)? _parseGitHubUrl(String url) {
    final m = RegExp(
            r'github\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)'
            r'(?:/(?:tree|blob)/([^/]+)(?:/(.+))?)?/?$')
        .firstMatch(url.trim());
    if (m == null) return null;
    var branch = m.group(3) ?? 'main';
    if (branch == 'HEAD') branch = 'main';
    return (m.group(1)!, m.group(2)!, branch, m.group(4));
  }

  Future<PluginImportReport> _importEntries({
    required List<String> names,
    required List<int> Function(String name) read,
  }) async {
    final report = PluginImportReport();
    final d = await dir();
    final fileMap = {
      for (final n in names)
        if (!n.endsWith('/')) n: n,
    };

    // 1) Plugin manifest (একাধিক nested হলে প্রথমটা)।
    final pluginEntry = fileMap.keys
        .where((n) => n.contains('.claude-plugin/plugin.json'))
        .toList()
      ..sort();
    if (pluginEntry.isNotEmpty) {
      try {
        final manifest =
            jsonDecode(utf8.decode(read(pluginEntry.first))) as Map;
        report.pluginName = manifest['name']?.toString();
      } catch (_) {}
    }

    // 2) .mcp.json — সব রিমোট সার্ভার রেজিস্ট্রিতে যাবে।
    for (final n in fileMap.keys) {
      if (p.basename(n) != '.mcp.json') continue;
      try {
        final servers = parseMcpJson(utf8.decode(read(n)));
        report.mcpServers.addAll(servers);
      } catch (e) {
        report.warnings.add('Failed to parse ${p.basename(n)}: $e');
      }
    }

    // 3) প্রতিটি SKILL.md → একটি skill ফোল্ডার।
    final skillEntries = fileMap.keys
        .where((n) => p.basename(n) == 'SKILL.md' && !_isCommandEntry(n))
        .toList()
      ..sort();
    for (final entry in skillEntries) {
      final relDir = p.dirname(entry);
      final slug = p.basename(relDir) == '.'
          ? (report.pluginName ?? 'imported-skill')
          : p.basename(relDir);
      try {
        final dest = Directory(p.join(d.path, _safeSlug(slug)))
          ..createSync(recursive: true);
        for (final n in fileMap.keys) {
          if (n != entry && !n.startsWith('$relDir/')) continue;
          final sub = n == entry ? 'SKILL.md' : p.relative(n, from: relDir);
          final out = File(p.join(dest.path, sub));
          out.parent.createSync(recursive: true);
          out.writeAsBytesSync(read(n));
        }
        report.skillsImported.add(slug);
      } catch (e) {
        report.warnings.add('Failed to import skill "$slug": $e');
      }
    }

    // 4) commands/*.md → প্রতিটি একটি slash command।
    final commandEntries =
        fileMap.keys.where(_isCommandEntry).toList()..sort();
    for (final entry in commandEntries) {
      final name = p.basenameWithoutExtension(entry);
      try {
        final dest = Directory(p.join(d.path, 'commands', _safeSlug(name)))
          ..createSync(recursive: true);
        final md = utf8.decode(read(entry));
        final parsed = _parseFrontmatter(md);
        final fm = StringBuffer('---\n');
        fm.writeln('name: $name');
        final desc = parsed['description'];
        if (desc != null && desc.isNotEmpty) fm.writeln('description: $desc');
        final hint = parsed['argument-hint'];
        if (hint != null && hint.isNotEmpty) {
          fm.writeln('argument-hint: $hint');
        }
        if (parsed['allowed-tools'] != null) {
          fm.writeln('allowed-tools: ${parsed['allowed-tools']}');
        }
        fm.writeln('---\n');
        fm.writeln(parsed['body'] ?? md);
        File(p.join(dest.path, 'SKILL.md')).writeAsStringSync(fm.toString());
        report.commandsImported.add(name);
      } catch (e) {
        report.warnings.add('Failed to import command "$name": $e');
      }
    }

    AppLog.d(
        'skills',
        'imported: ${report.skillsImported.length} skills, '
        '${report.commandsImported.length} commands, '
        '${report.mcpServers.length} mcp servers');
    return report;
  }

  static bool _isCommandEntry(String name) {
    final parts = p.split(name);
    for (var i = 0; i < parts.length - 1; i++) {
      if (parts[i] == 'commands' &&
          parts[i + 1].endsWith('.md') &&
          i + 1 == parts.length - 1) {
        return true;
      }
    }
    return false;
  }

  static String _safeSlug(String s) =>
      s.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-').toLowerCase();

  // ===== Export =====

  /// একটি স্কিলকে Claude-স্ট্যান্ডার্ড .zip বানায় (slug/ রুট ফোল্ডারসহ)।
  Future<List<int>> exportSkillZipBytes(String slug) async {
    final d = await dir();
    final folder = Directory(p.join(d.path, slug));
    final skillFile = File(p.join(folder.path, 'SKILL.md'));
    if (!skillFile.existsSync()) {
      throw StateError('Skill "$slug" not found.');
    }
    final archive = Archive();
    for (final f
        in folder.listSync(recursive: true).whereType<File>()) {
      final rel = p.relative(f.path, from: folder.path);
      if (p.basename(rel) == '.enabled.json') continue;
      final bytes = f.readAsBytesSync();
      archive.addFile(ArchiveFile('$slug/$rel', bytes.length, bytes));
    }
    return ZipEncoder().encode(archive)!;
  }

  /// Enabled স্কিলের স্ক্রিপ্ট ফোল্ডার prefix — এগুলোর ভেতরের স্ক্রিপ্ট
  /// sandbox-এ অটো-রান পাবে (PermissionGate-এ ব্যবহৃত)।
  Future<List<String>> trustedScriptPrefixes() async {
    final out = <String>[];
    for (final s in await list()) {
      if (s.enabled && s.scripts.isNotEmpty) {
        out.add(p.join(s.folderPath, 'scripts'));
      }
    }
    return out;
  }
}

/// Claude `.mcp.json` পার্স (public — টেস্টে ব্যবহৃত)।
/// stdio (command) সার্ভার সৎভাবে বাদ যায় — সেগুলোর নাম warning-এ যায় না,
/// শুধু url যোগ্যগুলো ফেরত দেয়।
List<McpServerImport> parseMcpJson(String content) {
  final decoded = jsonDecode(content);
  if (decoded is! Map) return [];
  final servers = decoded['mcpServers'];
  if (servers is! Map) return [];
  final out = <McpServerImport>[];
  for (final e in servers.entries) {
    final conf = e.value;
    if (conf is! Map) continue;
    final url = conf['url'];
    if (url is String && url.startsWith('http')) {
      out.add(McpServerImport(name: e.key.toString(), url: url));
    }
  }
  return out;
}

List<String> _listSubfolder(Directory skillDir, String name) {
  final dir = Directory(p.join(skillDir.path, name));
  if (!dir.existsSync()) return const [];
  return [
    for (final f in dir.listSync(recursive: true).whereType<File>())
      p.relative(f.path, from: skillDir.path),
  ];
}

List<String> _splitList(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  return [
    for (final part in raw.split(','))
      if (part.trim().isNotEmpty) part.trim(),
  ];
}

String? _emptyToNull(String? v) =>
    (v == null || v.trim().isEmpty) ? null : v.trim();

/// সহজ frontmatter পার্স (name/description/body + Claude ক্ষেত্র)।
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
