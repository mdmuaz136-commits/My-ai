import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import '../../data/db/database.dart';
import '../../data/providers/provider_repository.dart';
import '../../domain/models/models.dart';

/// চ্যাট স্টেট: বর্তমান চ্যাটের মেসেজ, স্ট্রিমিং, স্টপ।
class ChatMessageView {
  const ChatMessageView({
    this.id,
    required this.role,
    required this.content,
    this.thinking,
    this.usage,
    this.isStreaming = false,
    this.error,
  });

  final int? id; // DB-তে সেভ হলে id
  final String role;
  final String content;
  final StringBuffer? thinking; // কোলাপ্সড "Thinking…" ব্লকের জন্য
  final Usage? usage;
  final bool isStreaming;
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
      thinking: thinking,
      usage: usage ?? this.usage,
      isStreaming: isStreaming ?? this.isStreaming,
      error: error ?? this.error,
    );
  }
}

class ChatState {
  const ChatState({
    this.chatId,
    this.messages = const [],
    this.busy = false,
    this.modelRef,
  });

  final int? chatId;
  final List<ChatMessageView> messages;
  final bool busy;
  final ModelRef? modelRef;

  ChatState copyWith({
    int? chatId,
    List<ChatMessageView>? messages,
    bool? busy,
    ModelRef? modelRef,
  }) {
    return ChatState(
      chatId: chatId ?? this.chatId,
      messages: messages ?? this.messages,
      busy: busy ?? this.busy,
      modelRef: modelRef ?? this.modelRef,
    );
  }
}

class ChatController extends AsyncNotifier<ChatState> {
  CancelSignal? _cancel;

  @override
  Future<ChatState> build() async {
    return const ChatState();
  }

  Future<void> newChat() async {
    state = const AsyncData(ChatState());
  }

  /// পুরনো চ্যাট খোলা (ড্রয়ার থেকে)।
  Future<void> openChat(int chatId) async {
    final db = ref.read(appDatabaseProvider);
    final rows = await (db.select(db.messages)
          ..where((m) => m.chatId.equals(chatId))
          ..orderBy([(m) => OrderingTerm.asc(m.createdAt)]))
        .get();
    state = AsyncData(ChatState(
      chatId: chatId,
      messages: [
        for (final r in rows)
          ChatMessageView(id: r.id, role: r.role, content: r.content),
      ],
    ));
  }

  /// মডেল পাল্টানো — হিস্টোরি থাকে (§4.5)।
  Future<void> setModel(ModelRef ref) async {
    final s = state.value;
    if (s == null) return;
    state = AsyncData(s.copyWith(modelRef: ref));
  }

  Future<void> send(String text) async {
    final s = state.value;
    if (s == null || s.busy || text.trim().isEmpty) return;
    final db = ref.read(appDatabaseProvider);

    final chatId = s.chatId ?? await db.createChat(title: _titleFrom(text));
    final userMsg = ChatMessageView(role: 'user', content: text);
    final assistantMsg = ChatMessageView(
        role: 'assistant', content: '', isStreaming: true, thinking: StringBuffer());

    state = AsyncData(s.copyWith(
      chatId: chatId,
      busy: true,
      messages: [...s.messages, userMsg, assistantMsg],
    ));

    _cancel = CancelSignal();
    await db.addMessage(chatId: chatId, role: 'user', content: text);

    try {
      final model = s.modelRef ?? await _defaultModel();
      if (model == null) {
        _finishAssistant('No provider configured yet. Add one in Settings.');
        return;
      }
      final provider = await ref.read(providerRepositoryProvider).loadProvider(model.providerId);
      if (provider == null) {
        _finishAssistant('Provider or API key missing for model ${model.modelId}.');
        return;
      }

      final client = ProviderRepository.clientFor(
        apiFormat: provider.apiFormat,
        baseUrl: provider.row.baseUrl,
        apiKey: provider.apiKey,
        modelId: model.modelId,
      );

      final history = [
        LlmMessage(role: 'system', content: _systemPrompt()),
        for (final m in s.messages) LlmMessage(role: m.role, content: m.content),
        LlmMessage(role: 'user', content: text),
      ];

      final buffer = StringBuffer();
      Usage? usage;
      await for (final event in client.streamChat(
        messages: history,
        options: LlmOptions(cancelToken: _cancel),
      )) {
        if (event is TextDelta) {
          buffer.write(event.delta);
          _updateAssistant((m) => m.copyWith(content: buffer.toString()));
        } else if (event is ReasoningDelta) {
          assistantMsg.thinking?.write(event.delta);
        } else if (event is UsageEvent) {
          usage = event.usage;
          await _logUsage(chatId, model, usage);
        } else if (event is ErrorEvent) {
          _finishAssistant('⚠️ ${event.message}');
          return;
        } else if (event is DoneEvent) {
          break;
        }
      }
      await db.addMessage(chatId: chatId, role: 'assistant', content: buffer.toString());
      _finishAssistant(buffer.toString(), usage: usage);
    } catch (e) {
      _finishAssistant('⚠️ $e');
    }
  }

  /// Stop বাটন — চলমান স্ট্রিম বাতিল।
  void stop() {
    _cancel?.cancel();
  }

  void _updateAssistant(ChatMessageView Function(ChatMessageView) f) {
    final s = state.value;
    if (s == null || s.messages.isEmpty) return;
    final msgs = List<ChatMessageView>.from(s.messages);
    msgs[msgs.length - 1] = f(msgs.last);
    state = AsyncData(s.copyWith(messages: msgs));
  }

  void _finishAssistant(String content, {Usage? usage}) {
    _updateAssistant((m) => m.copyWith(content: content, isStreaming: false, usage: usage));
    state = AsyncData(state.value!.copyWith(busy: false));
  }

  Future<ModelRef?> _defaultModel() async {
    final providers = await ref.read(providerRepositoryProvider).listProviders();
    if (providers.isEmpty) return null;
    // সাধারণ ডিফল্ট: প্রথম প্রোভাইডারের প্রথম মডেল (M3-এ সেটিংস থেকে হবে)।
    return ModelRef(providerId: providers.first.id, modelId: 'default');
  }

  String _systemPrompt() =>
      'You are Seek Hunter, a helpful personal AI agent. '
      'Reply in the same language as the user (Bengali when they write Bengali).';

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
