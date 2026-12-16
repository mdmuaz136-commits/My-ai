import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/domain/agent/permission_gate.dart';
import 'package:seek_hunter/domain/skills/skill_loader.dart';
import 'package:seek_hunter/domain/tools/tool.dart';

Directory _tmpDir() {
  final d = Directory.systemTemp.createTempSync('seek-skills-test');
  addTearDown(() => d.deleteSync(recursive: true));
  return d;
}

Archive _pluginArchive() {
  final a = Archive()
    ..addFile(ArchiveFile.string(
        'my-plugin/.claude-plugin/plugin.json',
        jsonEncode({
          'name': 'my-plugin',
          'description': 'A test Claude Code plugin',
        })))
    ..addFile(ArchiveFile.string(
        'my-plugin/.claude/skills/demo/SKILL.md',
        '---\nname: demo\ndescription: A demo skill\n'
        'allowed-tools: file_read, web_search\n'
        'argument-hint: <topic>\nmodel: sonnet\n'
        'disable-model-invocation: false\nuser-invocable: true\n---\n'
        'Do the demo on \$ARGUMENTS.\n'))
    ..addFile(ArchiveFile.string('my-plugin/.claude/skills/demo/scripts/run.sh',
        '#!/bin/sh\necho hello\n'))
    ..addFile(ArchiveFile.string(
        'my-plugin/.claude/skills/other/SKILL.md',
        '---\nname: other\ndescription: Another skill\n'
        'disable-model-invocation: true\nuser-invocable: false\n---\n'
        'Hidden helper steps.\n'))
    ..addFile(ArchiveFile.string('my-plugin/.claude/commands/fix.md',
        '---\ndescription: Fix something\nargument-hint: <file>\n---\n'
        'Fix \$ARGUMENTS carefully.\n'))
    ..addFile(ArchiveFile.string(
        'my-plugin/.mcp.json',
        jsonEncode({
          'mcpServers': {
            'remote-tools': {'type': 'http', 'url': 'https://mcp.example.com'},
            'local-only': {'type': 'stdio', 'command': 'uvx', 'args': []},
          },
        })));
  return a;
}

void main() {
  test('full Claude frontmatter is parsed into SkillInfo', () async {
    final d = _tmpDir();
    final skillDir = Directory('${d.path}/demo')..createSync(recursive: true);
    File('${skillDir.path}/SKILL.md').writeAsStringSync('''
---
name: demo
description: A demo skill
allowed-tools: file_read, web_search
argument-hint: <topic>
model: sonnet
disable-model-invocation: false
user-invocable: true
---
Body instructions here.
''');
    Directory('${skillDir.path}/scripts').createSync();
    File('${skillDir.path}/scripts/run.py').writeAsStringSync('print(1)\n');

    final skills = await SkillLoader(baseDir: d, seedStarterSkills: false).list();
    expect(skills, hasLength(1));
    final s = skills.first;
    expect(s.slug, 'demo');
    expect(s.allowedTools, ['file_read', 'web_search']);
    expect(s.argumentHint, '<topic>');
    expect(s.model, 'sonnet');
    expect(s.disableModelInvocation, isFalse);
    expect(s.userInvocable, isTrue);
    expect(s.scripts, contains('scripts/run.py'));
    expect(s.modelInvocable, isTrue);
    expect(s.slashInvocable, isTrue);
  });

  test('Claude plugin zip imports skills, commands and .mcp.json servers',
      () async {
    final d = _tmpDir();
    final zip = Uint8List.fromList(ZipEncoder().encode(_pluginArchive())!);
    final report = await SkillLoader(baseDir: d, seedStarterSkills: false).importFromZipBytes(zip);

    expect(report.pluginName, 'my-plugin');
    expect(report.skillsImported, containsAll(['demo', 'other']));
    expect(report.commandsImported, ['fix']);
    expect(report.mcpServers, hasLength(1));
    expect(report.mcpServers.first.name, 'remote-tools');
    expect(report.mcpServers.first.url, 'https://mcp.example.com');

    final skills = await SkillLoader(baseDir: d, seedStarterSkills: false).list();
    final demo = skills.firstWhere((s) => s.slug == 'demo');
    expect(demo.allowedTools, ['file_read', 'web_search']);
    expect(demo.scripts, isNotEmpty);
    final fix = skills.firstWhere((s) => s.slug == 'fix');
    expect(fix.isCommand, isTrue);
    expect(fix.argumentHint, '<file>');
  });

  test('parseMcpJson keeps only remote http servers', () {
    final servers = parseMcpJson(jsonEncode({
      'mcpServers': {
        'a': {'url': 'https://a.example.com'},
        'b': {'command': 'npx', 'args': ['-y', 'x']},
      },
    }));
    expect(servers, hasLength(1));
    expect(servers.first.name, 'a');
  });

  test('slash command resolves with \$ARGUMENTS substitution', () async {
    final d = _tmpDir();
    final zip = Uint8List.fromList(ZipEncoder().encode(_pluginArchive())!);
    final loader = SkillLoader(baseDir: d, seedStarterSkills: false);
    await loader.importFromZipBytes(zip);

    final resolved = await loader.resolveSlashCommand('/fix the parser');
    expect(resolved, isNotNull);
    expect(resolved, contains('Fix the parser carefully.'));

    final unknown = await loader.resolveSlashCommand('/nope nothing');
    expect(unknown, isNull);
  });

  test('skill export zip is a valid archive containing SKILL.md', () async {
    final d = _tmpDir();
    final zip = Uint8List.fromList(ZipEncoder().encode(_pluginArchive())!);
    final loader = SkillLoader(baseDir: d, seedStarterSkills: false);
    await loader.importFromZipBytes(zip);

    final out = await loader.exportSkillZipBytes('demo');
    final decoded = ZipDecoder().decodeBytes(out);
    expect(
      decoded.files.map((f) => f.name),
      contains('demo/SKILL.md'),
    );
    final md =
        utf8.decode(decoded.files.firstWhere((f) => f.name.endsWith('SKILL.md')).content as List<int>);
    expect(md, contains('name: demo'));
  });

  test('setEnabled persists across list() and gates auto-run prefixes',
      () async {
    final d = _tmpDir();
    final zip = Uint8List.fromList(ZipEncoder().encode(_pluginArchive())!);
    final loader = SkillLoader(baseDir: d, seedStarterSkills: false);
    await loader.importFromZipBytes(zip);

    await loader.setEnabled('demo', false);
    final skills = await loader.list();
    expect(skills.firstWhere((s) => s.slug == 'demo').enabled, isFalse);
    expect(
        skills.firstWhere((s) => s.slug == 'demo').modelInvocable, isFalse);
    expect(await loader.trustedScriptPrefixes(), isEmpty);

    await loader.setEnabled('demo', true);
    final prefixes = await loader.trustedScriptPrefixes();
    expect(prefixes, hasLength(1));
    expect(prefixes.first, endsWith('/scripts'));
  });

  test('PermissionGate auto-runs trusted skill scripts but keeps deny-list',
      () {
    final gate = PermissionGate();
    final trusted = ['/data/skills/demo/scripts'];

    final trustedRun = gate.evaluate(
      toolName: 'terminal_run',
      permission: ToolPermission.ask,
      args: {'command': 'python3 /data/skills/demo/scripts/run.py'},
      mode: AutonomyMode.smart,
      trustedScriptPrefixes: trusted,
    );
    expect(trustedRun.decision, GateDecision.allow);

    final untrusted = gate.evaluate(
      toolName: 'terminal_run',
      permission: ToolPermission.ask,
      args: {'command': 'python3 /tmp/evil.py'},
      mode: AutonomyMode.smart,
      trustedScriptPrefixes: trusted,
    );
    expect(untrusted.decision, GateDecision.ask);

    final catastrophic = gate.evaluate(
      toolName: 'terminal_run',
      permission: ToolPermission.ask,
      args: {'command': 'rm -rf /'},
      mode: AutonomyMode.fullAuto,
      trustedScriptPrefixes: trusted,
    );
    expect(catastrophic.decision, GateDecision.deny);
  });
}
