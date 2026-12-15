import 'dart:async';

import '../../core/truncation.dart';
import '../models/models.dart';
import '../providers/llm_client.dart';
import '../tools/tool.dart';
import 'permission_gate.dart';

/// এজেন্ট রানের ঘটনা — UI এগুলো দেখিয়ে Plan card / tool chip আঁকে।
sealed class AgentEvent {
  const AgentEvent();
}

class PlanUpdated extends AgentEvent {
  const PlanUpdated(this.items);
  final List<PlanItem> items;
}

class PlanItem {
  const PlanItem({required this.text, this.done = false});
  final String text;
  final bool done;

  PlanItem withDone(bool d) => PlanItem(text: text, done: d);
}

class AgentTextDelta extends AgentEvent {
  const AgentTextDelta(this.delta);
  final String delta;
}

class AgentThinkingDelta extends AgentEvent {
  const AgentThinkingDelta(this.delta);
  final String delta;
}

class AgentToolStarted extends AgentEvent {
  const AgentToolStarted(this.call, this.approved);
  final ToolCall call;
  final bool approved; // ask-অনুমোদন হয়েছে কি না
}

class AgentToolResult extends AgentEvent {
  const AgentToolResult(this.call, this.output, this.isError);
  final ToolCall call;
  final String output;
  final bool isError;
}

class AgentUsage extends AgentEvent {
  const AgentUsage(this.usage);
  final Usage usage;
}

class AgentFinished extends AgentEvent {
  const AgentFinished({this.error});
  final String? error;
}

/// অনুমোদনের অনুরোধ — UI Bottom Sheet দেখিয়ে ফলাফল দেবে।
class ApprovalRequest {
  const ApprovalRequest({
    required this.toolName,
    required this.arguments,
    required this.reason,
  });

  final String toolName;
  final Map<String, dynamic> arguments;
  final String reason;
}

/// Hermes এক্সিকিউশন লুপ: Plan → Act → Observe → Verify (§5.1)।
class AgentLoop {
  AgentLoop({
    required LlmClient client,
    required ToolRegistry registry,
    required PermissionGate gate,
    required Future<bool> Function(ApprovalRequest request) requestApproval,
    AutonomyMode autonomyMode = AutonomyMode.smart,
    List<String> trustedScriptPrefixes = const [],
    this.maxIterations = 40,
    this.maxRepairAttempts = 3,
  })  : _trustedScriptPrefixes = trustedScriptPrefixes,
        _client = client,
        _registry = registry,
        _gate = gate,
        _requestApproval = requestApproval,
        _mode = autonomyMode;

  final LlmClient _client;
  final ToolRegistry _registry;
  final PermissionGate _gate;
  final Future<bool> Function(ApprovalRequest) _requestApproval;
  final AutonomyMode _mode;
  final List<String> _trustedScriptPrefixes;
  final int maxIterations;
  final int maxRepairAttempts;

  /// প্রধান রান। শেষ হলে [AgentFinished]।
  Stream<AgentEvent> run({
    required String systemPrompt,
    required List<LlmMessage> history,
    required String userMessage,
    LlmOptions options = const LlmOptions(),
    List<LlmImage> images = const [],
  }) async* {
    final messages = <LlmMessage>[
      LlmMessage(role: 'system', content: systemPrompt),
      ...history,
      LlmMessage(role: 'user', content: userMessage, images: images),
    ];

    final plan = <PlanItem>[];
    String? error;

    for (var iteration = 0; iteration < maxIterations; iteration++) {
      if (options.cancelToken?.isCancelled ?? false) {
        yield const AgentFinished();
        return;
      }

      final buffer = StringBuffer();
      final toolCalls = <ToolCall>[];

      await for (final event in _client.streamChat(
        messages: messages,
        tools: _registry.specs(),
        options: options,
      )) {
        if (event is TextDelta) {
          buffer.write(event.delta);
          yield AgentTextDelta(event.delta);
        } else if (event is ReasoningDelta) {
          yield AgentThinkingDelta(event.delta);
        } else if (event is ToolCallCompleted) {
          toolCalls.add(event.call);
        } else if (event is UsageEvent) {
          yield AgentUsage(event.usage);
        } else if (event is ErrorEvent) {
          error = event.message;
          yield AgentFinished(error: event.message);
          return;
        } else if (event is DoneEvent) {
          break;
        }
      }

      var text = buffer.toString();
      text = _extractPlan(text, plan);
      if (plan.isNotEmpty) yield PlanUpdated(List.of(plan));

      // টুল-কল নেই → কাজ শেষ।
      if (toolCalls.isEmpty) {
        messages.add(LlmMessage(role: 'assistant', content: text));
        yield const AgentFinished();
        return;
      }

      // <plan> ট্যাগ বাদ দিয়ে পরিষ্কার টেক্সট সংরক্ষণ।
      messages.add(LlmMessage(
        role: 'assistant',
        content: text,
        toolCalls: toolCalls,
      ));

      for (final call in toolCalls) {
        final tool = _registry.lookup(call.name);
        if (tool == null) {
          messages.add(LlmMessage(
            role: 'tool',
            toolCallId: call.id,
            toolName: call.name,
            content: 'ERROR: unknown tool "${call.name}". '
                'Available: ${_registry.names.join(", ")}',
          ));
          continue;
        }

        final gateResult = _gate.evaluate(
          toolName: tool.name,
          permission: tool.permission,
          args: call.arguments,
          mode: _mode,
          trustedScriptPrefixes: _trustedScriptPrefixes,
        );

        var approved = false;
        switch (gateResult.decision) {
          case GateDecision.allow:
            approved = true;
          case GateDecision.ask:
            approved = await _requestApproval(ApprovalRequest(
              toolName: tool.name,
              arguments: call.arguments,
              reason: gateResult.reason,
            ));
          case GateDecision.deny:
            approved = false;
        }

        yield AgentToolStarted(call, approved);

        if (!approved) {
          messages.add(LlmMessage(
            role: 'tool',
            toolCallId: call.id,
            toolName: call.name,
            content: 'DENIED by the user or safety policy. '
                'Adjust your plan and continue without this action.',
          ));
          continue;
        }

        try {
          final output = await tool
              .run(call.arguments, ToolContext(projectRoot: '.', askUser: null))
              .timeout(const Duration(minutes: 5));
          // গ্লোবাল সেফটি-ক্যাপ: কোনো টুল বিশাল আউটপুট দিলে context
          // ফুলে না যায় (প্রতি টুলের নিজস্ব truncation-এর উপরে ব্যাকস্টপ)।
          final capped = smartTruncate(output, maxChars: 12000);
          messages.add(LlmMessage(
            role: 'tool',
            toolCallId: call.id,
            toolName: call.name,
            content: capped,
          ));
          yield AgentToolResult(call, capped, false);
        } catch (e) {
          messages.add(LlmMessage(
            role: 'tool',
            toolCallId: call.id,
            toolName: call.name,
            content: 'TOOL ERROR: $e',
          ));
          yield AgentToolResult(call, 'TOOL ERROR: $e', true);
        }
      }
      // লুপ পুনরাবৃত্তি → মডেল ফলাফল দেখে (Observe/Verify) এগোবে।
    }

    yield AgentFinished(
        error: error ?? 'Max iterations ($maxIterations) reached.');
  }

  /// `<plan>…</plan>` থেকে চেকলিস্ট তোলা; টেক্সট থেকে ট্যাগ বাদ।
  static String _extractPlan(String text, List<PlanItem> plan) {
    final match = RegExp(r'<plan>([\s\S]*?)</plan>').firstMatch(text);
    if (match == null) return text;
    final body = match.group(1)!;
    for (final rawLine in body.split('\n')) {
      final line = rawLine.trim();
      final m = RegExp(r'^-?\s*\[( |x|X)\]\s*(.+)$').firstMatch(line);
      if (m != null) {
        final done = m.group(1)!.toLowerCase() == 'x';
        final itemText = m.group(2)!.trim();
        final existing = plan.indexWhere((p) => p.text == itemText);
        if (existing == -1) {
          plan.add(PlanItem(text: itemText, done: done));
        } else if (done) {
          plan[existing] = plan[existing].withDone(true);
        }
      }
    }
    return text.replaceAll(RegExp(r'<plan>[\s\S]*?</plan>'), '').trim();
  }
}
