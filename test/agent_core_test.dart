import 'package:flutter_test/flutter_test.dart';

import 'package:seek_hunter/domain/agent/permission_gate.dart';
import 'package:seek_hunter/domain/agent/prompt_assembler.dart';
import 'package:seek_hunter/domain/models/models.dart';
import 'package:seek_hunter/domain/tools/tool.dart';

void main() {
  group('PermissionGate', () {
    final gate = PermissionGate();

    test('safe tool allowed in all modes', () {
      for (final mode in AutonomyMode.values) {
        final r = gate.evaluate(
          toolName: 'file_read',
          permission: ToolPermission.safe,
          args: const {},
          mode: mode,
        );
        expect(r.decision, GateDecision.allow);
      }
    });

    test('ask tool asks in smart mode', () {
      final r = gate.evaluate(
        toolName: 'file_write',
        permission: ToolPermission.ask,
        args: const {},
        mode: AutonomyMode.smart,
      );
      expect(r.decision, GateDecision.ask);
    });

    test('ask tool allowed in full auto', () {
      final r = gate.evaluate(
        toolName: 'file_write',
        permission: ToolPermission.ask,
        args: const {},
        mode: AutonomyMode.fullAuto,
      );
      expect(r.decision, GateDecision.allow);
    });

    test('everything asks in ask-everything mode', () {
      final r = gate.evaluate(
        toolName: 'file_write',
        permission: ToolPermission.ask,
        args: const {},
        mode: AutonomyMode.askEverything,
      );
      expect(r.decision, GateDecision.ask);
    });

    test('rm -rf / is denied even in full auto', () {
      final r = gate.evaluate(
        toolName: 'terminal_run',
        permission: ToolPermission.ask,
        args: const {'command': 'rm -rf /'},
        mode: AutonomyMode.fullAuto,
      );
      expect(r.decision, GateDecision.deny);
    });

    test('fork bomb and mkfs denied', () {
      for (final cmd in [':(){ :|:& };:', 'mkfs.ext4 /dev/sda1']) {
        final r = gate.evaluate(
          toolName: 'terminal_run',
          permission: ToolPermission.ask,
          args: {'command': cmd},
          mode: AutonomyMode.fullAuto,
        );
        expect(r.decision, GateDecision.deny, reason: cmd);
      }
    });

    test('git push still asks in full auto (terminal)', () {
      final r = gate.evaluate(
        toolName: 'terminal_run',
        permission: ToolPermission.ask,
        args: const {'command': 'git push origin main'},
        mode: AutonomyMode.fullAuto,
      );
      expect(r.decision, GateDecision.ask);
    });
  });

  group('assemblePrompt', () {
    test('injects runtime context, memory, skills and tool list', () {
      final prompt = assemblePrompt(
        now: DateTime(2026, 12, 15, 10, 30),
        deviceContext: 'battery 80%, online',
        tools: [
          const ToolSpec(
            name: 'file_read',
            description: 'Read a file',
            parametersJsonSchema: {
              'properties': {
                'path': {'type': 'string'},
              },
            },
          ),
        ],
        memoryNotes: 'User prefers Bengali.',
        matchedSkills: 'Skill: code-review',
      );
      final s = prompt.systemMessage;
      expect(s, contains('SEEK HUNTER'));
      expect(s, contains('2026-12-15 10:30'));
      expect(s, contains('battery 80%, online'));
      expect(s, contains('- file_read: Read a file args: (path: string)'));
      expect(s, contains('User prefers Bengali.'));
      expect(s, contains('Skill: code-review'));
      expect(s, contains('<memory_save>'));
      expect(s, contains('<skill_save'));
    });

    test('empty memory/skills placeholders', () {
      final prompt = assemblePrompt(
        now: DateTime(2026),
        deviceContext: 'x',
        tools: const [],
      );
      expect(prompt.systemMessage, contains('(none)'));
      expect(prompt.systemMessage, contains('no tools available'));
    });
  });
}
