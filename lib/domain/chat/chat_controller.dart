import 'dart:async';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart';
import '../../data/providers/provider_repository.dart';
import '../../data/secure/secure_storage.dart';
import '../models/models.dart';
import '../tools/ask_user_tool.dart';
import '../tools/file_tools.dart';
import '../tools/tool.dart';
import '../tools/web_tools.dart';
import '../agent/agent_loop.dart';
import '../agent/permission_gate.dart';
import '../agent/prompt_assembler.dart';
import '../memory/memory_manager.dart';
import '../skills/skill_loader.dart';
import '../tools/memory_tools.dart';
import '../tools/phone_tools.dart';
import '../tools/github_tool.dart';
import '../tools/shell_tools.dart';
import '../tools/schedule_tools.dart';
import '../scheduler/scheduler.dart';

/// চ্যাটে দেখানো এক মেসেজ (বাবল-ছাড়া)।
class ChatMessageView {
  const ChatMessageView({
    this.id,
    required this.role,
    required this.content,
    this.isStreaming = false,
    this.usage,
    this.error,
  });

  final int? id;
  final String role;
  final String content;
  final bool isStreaming;
  final Usage? usage;
  final String? error;

  ChatMessageView copyWith({
    String? content,
    bool? isStreaming,
    Usage? usage,
    String? error,
  }) {
    return ChatMessageView(
      id: id,
      role: role,
      content: content ?? this.content,
      isStreaming: isStreaming ?? this.isStreaming,
      usage: usage ?? this.usage,
      error: error ?? this.error,
    );
  }
}

/// চ্যাটের "অ্যাক্টিভিটি" — প্ল্যান কার্ড ও টুল-কল চিপ।
sealed class ActivityItem {
  const ActivityItem();
}

class PlanActivity extends ActivityItem {
  PlanActivity(this.items);
  final List<PlanItem> items;
}

enum ToolChipStatus { running, done, denied, error }

class ToolActivity extends ActivityItem {
  ToolActivity({
    required this.callId,
    required this.name,
    required this.argsPreview,
    this.status = ToolChipStatus.running,
    this.output,
  });

  final String callId;
  final String name;
  final String argsPreview;
  final ToolChipStatus status;
  final String? output;

  ToolActivity copyWith({ToolChipStatus? status, String? output}) =>
      ToolActivity(
        callId: callId,
        name: name,
        argsPreview: argsPreview,
        status: status ?? this.status,
        output: output ?? this.output,
      );
}

class ChatState {
  const ChatState({
    this.chatId,
    this.messages = const [],
    this.activity = const [],
    this.busy = false,
    this.modelRef,
    this.autonomy = AutonomyMode.smart,
    this.pendingApproval,
  });

  final int? chatId;
  final List<ChatMessageView> messages;
  final List<ActivityItem> activity;
  final bool busy;
  final ModelRef? modelRef;
  final AutonomyMode autonomy;

  /// অনুমোদনের অপেক্ষায় থাকা অনুরোধ → Bottom Sheet দেখায়।
  final ApprovalRequest? pendingApproval;

  ChatState copyWith({
    int? chatId,
    List<ChatMessageView>? messages,
    List<ActivityItem>? activity,
    bool? busy,
    ModelRef? modelRef,
    AutonomyMode? autonomy,
    ApprovalRequest? pendingApproval,
    bool clearApproval = false,
  }) {
    return ChatState(
      chatId: chatId ?? this.chatId,
      messages: messages ?? this.messages,
      activity: activity ?? this.activity,
      busy: busy ?? this.busy,
      modelRef: modelRef ?? this.modelRef,
      autonomy: autonomy ?? this.autonomy,
      pendingApproval:
          clearApproval ? null : (pendingApproval ?? this.pendingApproval),
    );
  }
}

/// Hermes-চালিত চ্যাট কন্ট্রোলার।
class ChatController extends AsyncNotifier<ChatState> {
  CancelSignal? _cancel;
  Completer<bool>? _approvalCompleter;

  @override
  Future<ChatState> build() async => const ChatState();

  Future<void> newChat() async {
    state = AsyncData(ChatState(autonomy: _current().autonomy));
  }

  Future<void> openChat(int chatId) async {
    final db = ref.read(appDatabaseProvider);
    final rows = await (db.select(db.messages)
          ..where((m) => m.chatId.equals(chatId))
          ..orderBy([(m) => OrderingTerm.asc(m.createdAt)]))
        .get();
    state = AsyncData(_current().copyWith(
      chatId: chatId,
      activity: [],
      messages: [
        for (final r in rows)
          ChatMessageView(id: r.id, role: r.role, content: r.content),
      ],
    ));
  }

  void setModel(ModelRef ref2) {
    state = AsyncData(_current().copyWith(modelRef: ref2));
  }

  /// অটোনমি চিপ: Ask everything → Smart → Full auto → ঘুরে ফেরে।
  void cycleAutonomy() {
    final cur = _current().autonomy;
    final next = switch (cur) {
      AutonomyMode.askEverything => AutonomyMode.smart,
      AutonomyMode.smart => AutonomyMode.fullAuto,
      AutonomyMode.fullAuto => AutonomyMode.askEverything,
    };
    state = AsyncData(_current().copyWith(autonomy: next));
  }

  /// Permission sheet-এর উত্তর।
  void respondApproval(bool approved) {
    _approvalCompleter?.complete(approved);
    state = AsyncData(_current().copyWith(clearApproval: true));
  }

  Future<void> send(String text) async {
    final s = _current();
    if (s.busy || text.trim().isEmpty) return;
    final db = ref.read(appDatabaseProvider);

    final chatId = s.chatId ?? await db.createChat(title: _titleFrom(text));
    state = AsyncData(s.copyWith(
      chatId: chatId,
      busy: true,
      messages: [
        ...s.messages,
        ChatMessageView(role: 'user', content: text),
        ChatMessageView(role: 'assistant', content: '', isStreaming: true),
      ],
      activity: [],
    ));
    _cancel = CancelSignal();
    await db.addMessage(chatId: chatId, role: 'user', content: text);

    try {
      final model = s.modelRef ?? await _defaultModel();
      if (model == null) {
        _finish('No provider configured yet. Add one from Settings → AI providers.');
        return;
      }
      final provider =
          await ref.read(providerRepositoryProvider).loadProvider(model.providerId);
      if (provider == null) {
        _finish('Provider or API key missing for model ${model.modelId}.');
        return;
      }
      final client = ProviderRepository.clientFor(
        apiFormat: provider.apiFormat,
        baseUrl: provider.row.baseUrl,
        apiKey: provider.apiKey,
        modelId: model.modelId,
      );

      final registry = _buildRegistry();
      final memory = MemoryManager();
      final skills = SkillLoader();
      final prompt = assemblePrompt(
        now: DateTime.now(),
        deviceContext: 'Seek Hunter v0.1 on Android (M-build)',
        tools: registry.specs(),
        memoryNotes: await memory.retrieve(text),
        matchedSkills: await skills.matchToTask(text),
      );

      final loop = AgentLoop(
        client: client,
        registry: registry,
        gate: PermissionGate(),
        requestApproval: _requestApproval,
        autonomyMode: _current().autonomy,
      );

      final history = [
        for (final m in s.messages)
          LlmMessage(role: m.role, content: m.content),
      ];

      final buffer = StringBuffer();
      Usage? usage;
      await for (final ev in loop.run(
        systemPrompt: prompt.systemMessage,
        history: history,
        userMessage: text,
        options: LlmOptions(cancelToken: _cancel),
      )) {
        switch (ev) {
          case AgentTextDelta():
            buffer.write(ev.delta);
            _updateAssistant(buffer.toString(), isStreaming: true);
          case AgentThinkingDelta():
            break; // M3: আলাদা thinking ব্লকে দেখানো হবে
          case PlanUpdated():
            _upsertPlan(ev.items);
          case AgentToolStarted():
            _upsertTool(ToolActivity(
              callId: ev.call.id,
              name: ev.call.name,
              argsPreview: _previewArgs(ev.call.arguments),
              status: ev.approved
                  ? ToolChipStatus.running
                  : ToolChipStatus.denied,
            ));
          case AgentToolResult():
            _upsertTool(ToolActivity(
              callId: ev.call.id,
              name: ev.call.name,
              argsPreview: _previewArgs(ev.call.arguments),
              status: ev.isError ? ToolChipStatus.error : ToolChipStatus.done,
              output: ev.output,
            ));
          case AgentUsage():
            usage = ev.usage;
            await _logUsage(chatId, model, ev.usage);
          case AgentFinished():
            if (ev.error != null) {
              _finish('${buffer.isEmpty ? '' : '$buffer\n\n'}⚠️ ${ev.error}',
                  usage: usage);
              return;
            }
        }
      }
      final rawFinal = buffer.toString().isEmpty ? '(done)' : buffer.toString();
      // §5.1: <memory_save>/<skill_save> distillation (মেমরি আপডেট auto-approve)।
      final finalText = await distillFromOutput(
        rawFinal,
        memory: memory,
        skills: skills,
      );
      await db.addMessage(
          chatId: chatId, role: 'assistant', content: finalText);
      _finish(finalText, usage: usage);
    } catch (e) {
      _finish('⚠️ $e');
    }
  }

  void stop() => _cancel?.cancel();

  // ---- internals ----

  ChatState _current() => state.value ?? const ChatState();

  ToolRegistry _buildRegistry() {
    final registry = ToolRegistry()
      ..register(AskUserTool())
      ..register(WebSearchTool())
      ..register(WebFetchTool())
      ..register(TerminalRunTool())
      ..register(GitTool(patProvider: _githubPat))
      ..register(GithubTool(patProvider: _githubPat))
      ..register(MemoryReadTool(MemoryManager()))
      ..register(MemoryWriteTool(MemoryManager()))
      ..register(SkillLoadTool(SkillLoader()))
      ..register(ScheduleTaskTool(Scheduler(ref.read(appDatabaseProvider))));
    registerFileTools(registry);
    registerPhoneTools(registry);
    return registry;
  }

  Future<String?> _githubPat() =>
      ref.read(secureStoreProvider).readSecret('github_pat');

  Future<bool> _requestApproval(ApprovalRequest request) async {
    _approvalCompleter = Completer<bool>();
    state = AsyncData(_current().copyWith(pendingApproval: request));
    return _approvalCompleter!.future;
  }

  void _updateAssistant(String content, {bool isStreaming = false}) {
    _mutateMessages((msgs) {
      final copy = List<ChatMessageView>.from(msgs);
      copy[copy.length - 1] = copy.last.copyWith(
        content: content,
        isStreaming: isStreaming,
      );
      return copy;
    });
  }

  void _mutateMessages(List<ChatMessageView> Function(List<ChatMessageView>) f) {
    final s = _current();
    state = AsyncData(s.copyWith(messages: f(s.messages)));
  }

  void _finish(String content, {Usage? usage}) {
    _updateAssistant(content, isStreaming: false);
    state = AsyncData(_current().copyWith(busy: false));
  }

  void _upsertPlan(List<PlanItem> items) {
    final activity = List<ActivityItem>.from(_current().activity)
      ..removeWhere((a) => a is PlanActivity)
      ..insert(0, PlanActivity(items));
    state = AsyncData(_current().copyWith(activity: activity));
  }

  void _upsertTool(ToolActivity tool) {
    final activity = List<ActivityItem>.from(_current().activity);
    final idx = activity
        .indexWhere((a) => a is ToolActivity && a.callId == tool.callId);
    if (idx >= 0) {
      activity[idx] = tool;
    } else {
      activity.add(tool);
    }
    state = AsyncData(_current().copyWith(activity: activity));
  }

  static String _previewArgs(Map<String, dynamic> args) {
    if (args.isEmpty) return '';
    final first = args.entries.first;
    var v = first.value.toString();
    if (v.length > 40) v = '${v.substring(0, 40)}…';
    return '${first.key}: $v';
  }

  Future<ModelRef?> _defaultModel() async {
    final providers =
        await ref.read(providerRepositoryProvider).listProviders();
    if (providers.isEmpty) return null;
    return ModelRef(providerId: providers.first.id, modelId: 'default');
  }

  String _titleFrom(String text) {
    final t = text.trim().replaceAll('\n', ' ');
    return t.length <= 40 ? t : '${t.substring(0, 40)}…';
  }

  Future<void> _logUsage(int chatId, ModelRef model, Usage usage) async {
    final db = ref.read(appDatabaseProvider);
    await db.into(db.usageLogs).insert(UsageLogsCompanion.insert(
          chatId: Value(chatId),
          providerName: 'provider-${model.providerId}',
          modelRef: model.ref,
          tokensIn: Value(usage.tokensIn),
          tokensOut: Value(usage.tokensOut),
          costUsd: Value(usage.costUsd),
        ));
  }
}

final chatControllerProvider =
    AsyncNotifierProvider<ChatController, ChatState>(ChatController.new);
