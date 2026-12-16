import '../tools/tool.dart';

/// অটোনমি মোড (উপরের চিপ)।
enum AutonomyMode { askEverything, smart, fullAuto }

/// Permission Gate-এর সিদ্ধান্ত।
enum GateDecision { allow, ask, deny }

class GateResult {
  const GateResult(this.decision, this.reason);
  final GateDecision decision;
  final String reason;
}

/// নিরাপত্তা গেট (§5.4): কোন টুল চালানো যাবে, কোনটায় অনুমতি লাগবে,
/// কোনটা সবসময় নিষিদ্ধ — সব সিদ্ধান্ত এখানেই হয় (pure, টেস্টযোগ্য)।
class PermissionGate {
  /// ধ্বংসাত্মক কমান্ড — Full auto তেও নিষিদ্ধ।
  static final List<RegExp> _denyPatterns = [
    RegExp(r'rm\s+(-[a-zA-Z]*\s+)*-?[rf]{2,}\s+/\s*$'),
    RegExp(r'rm\s+-rf\s+/(?:\s|$)'),
    RegExp(r'mkfs(\.\w+)?\b'),
    RegExp(r'dd\s+if=.*of=/dev/(?:sd|nvme|mmcblk)'),
    RegExp(r':\(\)\{\s*:\|:&\s*\};:'), // fork bomb
    RegExp(r'>\s*/dev/sd[a-z]'),
    RegExp(r'chmod\s+-R\s+777\s+/\s*$'),
    RegExp(r'shutdown|reboot|poweroff'),
  ];

  /// Ask-যোগ্য প্যাটার্ন (terminal-এ লেখা/ডিলিট ধর্মী কাজ)।
  static final List<RegExp> _terminalWritePatterns = [
    RegExp(r'\brm\b'),
    RegExp(r'\bmv\b.*\s>'),
    RegExp(r'\bgit\s+push\b'),
    RegExp(r'\bpip3?\s+install\b'),
    RegExp(r'\bnpm\s+(i|install)\b'),
    RegExp(r'\bcurl\b.*\|\s*(ba)?sh'),
    RegExp(r'>\s*/[^ ]'),
    RegExp(r'\bapt(-get)?\s+install\b'),
  ];

  GateResult evaluate({
    required String toolName,
    required ToolPermission permission,
    required Map<String, dynamic> args,
    required AutonomyMode mode,
    List<String> trustedScriptPrefixes = const [],
  }) {
    // ১. হার্ড ডেনি-লিস্ট — যেকোনো মোডে।
    final command = (args['command'] ?? args['script'] ?? '').toString();
    for (final p in _denyPatterns) {
      if (p.hasMatch(command)) {
        return const GateResult(GateDecision.deny,
            'Catastrophic command blocked: matches safety deny-list');
      }
    }

    // ১.৫ Upgrade 5: Library-তে enable করা স্কিলের bundled scripts
    // sandbox-ে অটো-রান পায় (deny-list পাস করলে) — প্রতি ধাপে জিজ্ঞেস নেই।
    if (toolName == 'terminal_run') {
      for (final prefix in trustedScriptPrefixes) {
        if (prefix.isNotEmpty && command.contains(prefix)) {
          return const GateResult(
              GateDecision.allow, 'Trusted enabled-skill script (sandboxed)');
        }
      }
    }

    // ২. মোড অনুযায়ী সিদ্ধান্ত।
    switch (mode) {
      case AutonomyMode.askEverything:
        if (permission == ToolPermission.safe) {
          return const GateResult(GateDecision.allow, 'Safe tool');
        }
        return const GateResult(GateDecision.ask, 'Ask-everything mode');

      case AutonomyMode.smart:
        if (permission == ToolPermission.safe) {
          return const GateResult(GateDecision.allow, 'Safe tool');
        }
        return const GateResult(GateDecision.ask, 'Sensitive tool needs approval');

      case AutonomyMode.fullAuto:
        if (permission == ToolPermission.safe) {
          return const GateResult(GateDecision.allow, 'Safe tool');
        }
        // terminal_run-এ লেখা-ধর্মী কমান্ড তবু জিজ্ঞেস হবে (§5.4)।
        if (toolName == 'terminal_run') {
          for (final p in _terminalWritePatterns) {
            if (p.hasMatch(command)) {
              return const GateResult(
                  GateDecision.ask, 'Write-ish shell command in Full auto');
            }
          }
        }
        return const GateResult(
            GateDecision.allow, 'Full auto (non-catastrophic)');
    }
  }
}
