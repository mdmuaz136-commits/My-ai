import 'package:flutter_test/flutter_test.dart';

import 'package:seek_hunter/domain/agent/agent_loop.dart';
import 'package:seek_hunter/domain/agent/permission_gate.dart';
import 'package:seek_hunter/domain/models/models.dart';
import 'package:seek_hunter/domain/providers/llm_client.dart';
import 'package:seek_hunter/domain/tools/tool.dart';

/// নিয়ন্ত্রিত উত্তর দেওয়া নকল ক্লায়েন্ট — লুপ টেস্টের জন্য।
class FakeLlmClient implements LlmClient {
  FakeLlmClient(this.turns);

  /// প্রতিটি কলে পরপর এই ইভেন্ট-তালিকাগুলো দেবে।
  final List<List<LlmEvent>> turns;
  int _i = 0;
  final List<List<LlmMessage>> receivedMessages = [];

  @override
  Stream<LlmEvent> streamChat({
    required List<LlmMessage> messages,
    List<ToolSpec> tools = const [],
    LlmOptions options = const LlmOptions(),
  }) {
    receivedMessages.add(List.of(messages));
    final events = turns[_i.clamp(0, turns.length - 1)];
    _i++;
    return Stream.fromIterable(events);
  }
}

class EchoTool extends AgentTool {
  EchoTool({this.permission = ToolPermission.safe});
  @override
  String get name => 'echo';
  @override
  String get description => 'Echo back the input.';
  @override
  final ToolPermission permission;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'text': {'type': 'string'},
        },
        'required': ['text'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async =>
      'echo:${args['text']}';
}

void main() {
  test('loop finishes when model answers without tool calls', () async {
    final client = FakeLlmClient([
      [const TextDelta('Hello!'), const DoneEvent()],
    ]);
    final loop = AgentLoop(
      client: client,
      registry: ToolRegistry(),
      gate: PermissionGate(),
      requestApproval: (_) async => false,
    );

    final events = await loop
        .run(systemPrompt: 'sys', history: const [], userMessage: 'hi')
        .toList();

    expect(events.whereType<AgentFinished>(), hasLength(1));
    expect(events.whereType<AgentTextDelta>().map((e) => e.delta).join(),
        'Hello!');
  });

  test('loop executes approved safe tool and feeds result back', () async {
    final registry = ToolRegistry()..register(EchoTool());
    final client = FakeLlmClient([
      [
        const ToolCallCompleted(
            ToolCall(id: '1', name: 'echo', arguments: {'text': 'yo'})),
        const DoneEvent(stopReason: 'tool_calls'),
      ],
      [
        const TextDelta('done'),
        const DoneEvent(),
      ],
    ]);
    final loop = AgentLoop(
      client: client,
      registry: registry,
      gate: PermissionGate(),
      requestApproval: (_) async => true,
    );

    final events = await loop
        .run(systemPrompt: 'sys', history: const [], userMessage: 'use echo')
        .toList();

    final results = events.whereType<AgentToolResult>().toList();
    expect(results, hasLength(1));
    expect(results.single.output, 'echo:yo');
    expect(results.single.isError, isFalse);

    // দ্বিতীয় কলে tool result মেসেজ মডেলের কাছে ফেরত গেছে কি না।
    final secondCallMessages = client.receivedMessages[1];
    expect(
      secondCallMessages.any((m) => m.role == 'tool' && m.content == 'echo:yo'),
      isTrue,
    );
  });

  test('denied ask-tool produces DENIED note and loop continues', () async {
    final registry = ToolRegistry()
      ..register(EchoTool(permission: ToolPermission.ask));
    final client = FakeLlmClient([
      [
        const ToolCallCompleted(
            ToolCall(id: '2', name: 'echo', arguments: {'text': 'x'})),
        const DoneEvent(stopReason: 'tool_calls'),
      ],
      [const TextDelta('ok'), const DoneEvent()],
    ]);
    final loop = AgentLoop(
      client: client,
      registry: registry,
      gate: PermissionGate(),
      requestApproval: (_) async => false,
      autonomyMode: AutonomyMode.smart,
    );

    final events = await loop
        .run(systemPrompt: 's', history: const [], userMessage: 'go')
        .toList();

    expect(events.whereType<AgentToolStarted>().single.approved, isFalse);
    final secondMessages = client.receivedMessages[1];
    expect(
      secondMessages.any((m) => m.role == 'tool' && m.content.contains('DENIED')),
      isTrue,
    );
  });

  test('max iterations reached yields finished with error', () async {
    final registry = ToolRegistry()..register(EchoTool());
    // প্রতি ধাপে টুল-কল করতেই থাকবে।
    final client = FakeLlmClient([
      [
        const ToolCallCompleted(
            ToolCall(id: '9', name: 'echo', arguments: {'text': 'loop'})),
        const DoneEvent(stopReason: 'tool_calls'),
      ],
    ]);
    final loop = AgentLoop(
      client: client,
      registry: registry,
      gate: PermissionGate(),
      requestApproval: (_) async => true,
      maxIterations: 3,
    );

    final events = await loop
        .run(systemPrompt: 's', history: const [], userMessage: 'go')
        .toList();

    final finished = events.whereType<AgentFinished>().single;
    expect(finished.error, contains('Max iterations'));
  });

  test('plan extraction parses and clears <plan> block', () async {
    final client = FakeLlmClient([
      [
        const TextDelta(
            '<plan>\n- [ ] step one\n- [x] step two\n</plan>\nWorking…'),
        const DoneEvent(),
      ],
    ]);
    final loop = AgentLoop(
      client: client,
      registry: ToolRegistry(),
      gate: PermissionGate(),
      requestApproval: (_) async => false,
    );

    final events = await loop
        .run(systemPrompt: 's', history: const [], userMessage: 'plan it')
        .toList();

    final plan = events.whereType<PlanUpdated>().single;
    expect(plan.items, hasLength(2));
    expect(plan.items[0].done, isFalse);
    expect(plan.items[1].done, isTrue);
    // ডেল্টায় কাঁচা টেক্সট আসে; পরিষ্কার টেক্সট মডেলের history-তে যায়।
    final text = events.whereType<AgentTextDelta>().map((e) => e.delta).join();
    expect(text, contains('Working…'));
  });
}
