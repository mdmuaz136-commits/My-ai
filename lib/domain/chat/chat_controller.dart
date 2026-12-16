import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/error_messages.dart';
import '../../data/db/database.dart';
import '../../data/native/native_bridge.dart';
import '../../data/providers/provider_repository.dart';
import '../../data/secure/secure_storage.dart';
import '../models/models.dart';
import '../providers/llm_client.dart';
import '../tools/ask_user_tool.dart';
import '../tools/file_tools.dart';
import '../tools/file_generate.dart';
import '../tools/image_generate_tool.dart';
import '../tools/deep_research_tool.dart';
import '../tools/canvas_tool.dart';
import '../tools/browser_tools.dart';
import '../tools/youtube_tool.dart';
import '../tools/chart_tool.dart';
import '../tools/tool.dart';
import '../tools/web_tools.dart';
import '../agent/agent_loop.dart';
import '../agent/permission_gate.dart';
import '../agent/prompt_assembler.dart';
import '../agent/soul.dart';
import '../memory/memory_manager.dart';
import '../ondevice/engine.dart';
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
    this.generatedFilePath,
    this.imagePath,
    this.imagePrompt,
    this.imageBackend,
    this.researchOutput,
    this.canvasId,
    this.canvasTitle,
    this.canvasPath,
    this.canvasVersion,
    this.chartPath,
    this.chartType,
    this.chartTitle,
    this.chartDataJson,
  });

  final int? id;
  final String role;
  final String content;
  final bool isStreaming;
  final Usage? usage;
  final String? error;

  /// file_generate টুল সফল হলে তৈরি ফাইলের পাথ — চ্যাটে "File Ready" কার্ড।
  final String? generatedFilePath;

  /// image_generate সফল হলে ছবির পাথ — ইনলাইন ImageResultCard।
  final String? imagePath;
  final String? imagePrompt;
  final String? imageBackend;

  /// deep_research চলাকালীন/শেষে আউটপুট — ResearchProgressCard।
  final String? researchOutput;

  /// canvas টুল সফল হলে — "Open in Canvas" কার্ড।
  final String? canvasId;
  final String? canvasTitle;
  final String? canvasPath;
  final int? canvasVersion;

  /// chart_generate টুল সফল হলে — চ্যাটে ChartResultCard।
  final String? chartPath;
  final String? chartType;
  final String? chartTitle;
  final String? chartDataJson;

  ChatMessageView copyWith({
    String? content,
    bool? isStreaming,
    Usage? usage,
    String? error,
    String? generatedFilePath,
    String? imagePath,
    String? imagePrompt,
    String? imageBackend,
    String? researchOutput,
    String? canvasId,
    String? canvasTitle,
    String? canvasPath,
    int? canvasVersion,
    String? chartPath,
    String? chartType,
    String? chartTitle,
    String? chartDataJson,
  }) {
    return ChatMessageView(
      id: id,
      role: role,
      content: content ?? this.content,
      isStreaming: isStreaming ?? this.isStreaming,
      usage: usage ?? this.usage,
      error: error ?? this.error,
      generatedFilePath: generatedFilePath ?? this.generatedFilePath,
      imagePath: imagePath ?? this.imagePath,
      imagePrompt: imagePrompt ?? this.imagePrompt,
      imageBackend: imageBackend ?? this.imageBackend,
      researchOutput: researchOutput ?? this.researchOutput,
      canvasId: canvasId ?? this.canvasId,
      canvasTitle: canvasTitle ?? this.canvasTitle,
      canvasPath: canvasPath ?? this.canvasPath,
      canvasVersion: canvasVersion ?? this.canvasVersion,
      chartPath: chartPath ?? this.chartPath,
      chartType: chartType ?? this.chartType,
      chartTitle: chartTitle ?? this.chartTitle,
      chartDataJson: chartDataJson ?? this.chartDataJson,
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
    this.pendingAttachments = const [],
  });

  final int? chatId;
  final List<ChatMessageView> messages;
  final List<ActivityItem> activity;
  final bool busy;
  final ModelRef? modelRef;
  final AutonomyMode autonomy;

  /// অনুমোদনের অপেক্ষায় থাকা অনুরোধ → Bottom Sheet দেখায়।
  final ApprovalRequest? pendingApproval;

  /// Upgrade 2: পরের মেসেজের সাথে যাওয়া অ্যাটাচমেন্ট (ছবি/PDF)।
  final List<PendingAttachment> pendingAttachments;

  ChatState copyWith({
    int? chatId,
    List<ChatMessageView>? messages,
    List<ActivityItem>? activity,
    bool? busy,
    ModelRef? modelRef,
    AutonomyMode? autonomy,
    ApprovalRequest? pendingApproval,
    List<PendingAttachment>? pendingAttachments,
    bool clearApproval = false,
    bool clearAttachments = false,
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
      pendingAttachments: clearAttachments
          ? const []
          : (pendingAttachments ?? this.pendingAttachments),
    );
  }
}

/// Upgrade 2: ইনপুট বারের উপরে চিপ হিসেবে দেখানো অ্যাটাচমেন্ট।
class PendingAttachment {
  const PendingAttachment({
    required this.name,
    required this.kind, // 'image' | 'pdf' | 'text'
    this.path,
    this.base64,
    this.mimeType,
    this.extractedText,
  });

  final String name;
  final String kind;
  final String? path;
  final String? base64; // image
  final String? mimeType; // image
  final String? extractedText; // pdf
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
    setAutonomy(next);
  }

  /// সরাসরি নির্দিষ্ট autonomy মোড নির্বাচন (মডেল/মোড পিল থেকে)।
  void setAutonomy(AutonomyMode mode) {
    state = AsyncData(_current().copyWith(autonomy: mode));
  }

  /// ড্রয়ার/টপ বারের + বোতাম: নতুন ফাঁকা চ্যাট।
  void startNewChat() {
    state = const AsyncData(ChatState());
  }

  /// Permission sheet-এর উত্তর।
  void respondApproval(bool approved) {
    _approvalCompleter?.complete(approved);
    state = AsyncData(_current().copyWith(clearApproval: true));
  }

  Future<void> send(String text) async {
    final s = _current();
    if (s.busy || (text.trim().isEmpty && s.pendingAttachments.isEmpty)) return;
    final db = ref.read(appDatabaseProvider);

    // Upgrade 5: `/command arguments` হলে Claude-স্টাইল command/skill-এর
    // বডি $ARGUMENTS বদলে প্রম্পট হিসেবে চলে যায়।
    final slash = text.trim().startsWith('/')
        ? await SkillLoader().resolveSlashCommand(text)
        : null;
    if (slash != null && slash.trim().isNotEmpty) text = slash;

    final chatId = s.chatId ?? await db.createChat(title: _titleFrom(text));
    final attachments = s.pendingAttachments;
    state = AsyncData(s.copyWith(
      chatId: chatId,
      busy: true,
      messages: [
        ...s.messages,
        ChatMessageView(
            role: 'user',
            content: text.isEmpty && attachments.isNotEmpty
                ? "[attachments: ${attachments.map((a) => a.name).join(', ')}]"
                : text),
        const ChatMessageView(role: 'assistant', content: '', isStreaming: true),
      ],
      activity: [],
      clearAttachments: true,
    ));
    _cancel = CancelSignal();

    // PDF → pdfbox দিয়ে পেজ-বাই-পেজ টেক্সট (নেটিভ ব্রিজ)।
    final pdfParts = <String>[];
    for (final a in attachments) {
      if (a.kind == 'pdf' && a.path != null) {
        final pdfText = await _extractPdfText(a.path!, a.name);
        pdfParts.add('Attached PDF `${a.name}`:\n$pdfText');
      }
    }

    final effectiveText = [
      if (text.trim().isNotEmpty) text.trim(),
      ...pdfParts,
      if (text.trim().isEmpty && pdfParts.isEmpty && attachments.isNotEmpty)
        "[attachments: ${attachments.map((a) => a.name).join(', ')}]",
    ].join('\n\n');

    await db.addMessage(
        chatId: chatId,
        role: 'user',
        content: effectiveText.isEmpty
            ? '(empty message)'
            : effectiveText);

    try {
      final candidates = await _clientCandidates(s.modelRef);
      final userMessage = effectiveText.isEmpty && attachments.isEmpty
          ? ''
          : (effectiveText.isEmpty
              ? "[attachments: ${attachments.map((a) => a.name).join(', ')}]"
              : effectiveText);
      final images = [
        for (final a in attachments)
          if (a.kind == 'image' && a.base64 != null)
            LlmImage(base64: a.base64!, mimeType: a.mimeType ?? 'image/jpeg'),
      ];
      if (candidates.isEmpty) {
        _finish('No provider configured yet. Add one from Settings → AI providers.');
        return;
      }

      final registry = _buildRegistry();
      final memory = MemoryManager(ref.read(appDatabaseProvider));
      final skills = SkillLoader();
      final prompt = assemblePrompt(
        now: DateTime.now(),
        deviceContext: 'Seek Hunter v0.1 on Android (M-build)',
        soulPrompt: await _soulPrompt(),
        tools: registry.specs(),
        memoryNotes: await memory.retrieve(userMessage),
        matchedSkills: await skills.matchToTask(userMessage),
      );

      var history = [
        for (final m in s.messages)
          LlmMessage(role: m.role, content: m.content),
      ];

      String? lastError;
      Usage? usage;
      var buffer = StringBuffer();

      // M3: fallback তালিকা — 429/5xx/নেটওয়ার্ক এররে পরের প্রোভাইডারে
      // exponential backoff (1s, 2s, 4s…) দিয়ে সরে যাওয়া।
      for (var attempt = 0; attempt < candidates.length; attempt++) {
        final (client, attemptModel) = candidates[attempt];
        history = await _maybeSummarize(history, client);
        final loop = AgentLoop(
          client: client,
          registry: registry,
          gate: PermissionGate(),
          requestApproval: _requestApproval,
          autonomyMode: _current().autonomy,
          trustedScriptPrefixes: await skills.trustedScriptPrefixes(),
        );

        buffer = StringBuffer();
        usage = null;
        String? error;
        await for (final ev in loop.run(
          systemPrompt: prompt.systemMessage,
          history: history,
          userMessage: userMessage,
          options: LlmOptions(cancelToken: _cancel),
          images: images,
        )) {
          switch (ev) {
            case AgentTextDelta():
              buffer.write(ev.delta);
              _updateAssistant(buffer.toString(), isStreaming: true);
            case AgentThinkingDelta():
              break; // thinking আলাদা ব্লকে দেখানো হবে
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
              // file_generate সফল হলে শেষ মেসেজে "File Ready" কার্ড যোগ।
              if (ev.call.name == 'file_generate' && !ev.isError) {
                final match =
                    RegExp(r'FILE GENERATED: (.+?) \(').firstMatch(ev.output);
                if (match != null) {
                  _attachGeneratedFile(match.group(1)!);
                }
              }
              // image_generate সফল হলে ইনলাইন প্রিভিউ কার্ড।
              if (ev.call.name == 'image_generate' && !ev.isError) {
                final m = RegExp(r'IMAGE SAVED: (.+?) \((\d+) bytes\) \| backend: (\w+)')
                    .firstMatch(ev.output);
                if (m != null) {
                  _attachImage(m.group(1)!, m.group(3)!,
                      (ev.call.arguments['prompt'] ?? '').toString());
                }
              }
              // deep_research-এর লাইভ ৪-ধাপ প্রগ্রেস কার্ড।
              if (ev.call.name == 'deep_research') {
                _attachResearchProgress(ev.output);
              }
              // chart_generate সফল হলে ইনলাইন ChartResultCard।
              if (ev.call.name == 'chart_generate' && !ev.isError) {
                final m = RegExp(
                        r'CHART SAVED: (.+?) \((\d+) bytes\) \| type: (\S+) \| title: (.+) \| engine:')
                    .firstMatch(ev.output);
                if (m != null) {
                  _attachChart(m.group(1)!, m.group(3)!, m.group(4)!,
                      jsonEncode(ev.call.arguments));
                }
              }
              // canvas সফল হলে "Open in Canvas" কার্ড।
              if (ev.call.name == 'canvas' && !ev.isError) {
                final m = RegExp(r'CANVAS ARTIFACT: (\S+) v(\d+) (\S+) \| title: (.+)')
                    .firstMatch(ev.output);
                if (m != null) {
                  _attachCanvas(m.group(1)!, m.group(4)!, m.group(3)!,
                      int.tryParse(m.group(2)!) ?? 1);
                }
              }
            case AgentUsage():
              usage = ev.usage;
              await _logUsage(chatId, attemptModel, ev.usage);
            case AgentFinished():
              if (ev.error != null) error = ev.error;
          }
        }

        if (error == null) {
          lastError = null;
          break;
        }
        lastError = error;
        if (buffer.isNotEmpty) break; // আংশিক উত্তর এসেছে — রিট্রাই নয়
        if (attempt == candidates.length - 1 || !isRetryableError(error)) break;
        await Future<void>.delayed(Duration(seconds: 1 << attempt));
      }

      if (lastError != null && buffer.isEmpty) {
        _finish(await _friendly(lastError), usage: usage);
        return;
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
      _finish(await _friendly(e.toString()));
    }
  }

  /// M10: Advanced settings-এ সম্পাদনাযোগ্য SOUL প্রম্পট।
  Future<String> _soulPrompt() async {
    final saved =
        await ref.read(appDatabaseProvider).getSetting(AppConstants.settingSoulPrompt);
    return (saved == null || saved.trim().isEmpty) ? defaultSoulPrompt : saved;
  }

  /// M10: কাঁচা এররকে সহজ bn/en বার্তায় রূপান্তর।
  Future<String> _friendly(String raw) async {
    final lang = await ref
            .read(appDatabaseProvider)
            .getSetting(AppConstants.settingLanguage) ??
        'system';
    final effective = (lang == 'system' && Platform.localeName.startsWith('bn'))
        ? 'bn'
        : (lang == 'system' ? 'en' : lang);
    return '⚠️ ${friendlyErrorMessage(raw, language: effective)}';
  }

  /// নির্বাচিত মডেল আগে, তারপর বাকি কনফিগ করা প্রোভাইডাররা — fallback ক্রম।
  Future<List<(LlmClient, ModelRef)>> _clientCandidates(ModelRef? model) async {
    final repo = ref.read(providerRepositoryProvider);
    final providers = await repo.listProviders();
    final defaultModel = await ref.read(appDatabaseProvider).getSetting('default_model');
    final fallbackModel = (defaultModel == null || defaultModel.isEmpty)
        ? 'default'
        : defaultModel;
    final out = <(LlmClient, ModelRef)>[];

    // Upgrade 4: লোড করা অন-ডিভাইস .gguf মডেল — স্পষ্টভাবে নির্বাচিত
    // ক্লাউড মডেল না থাকলে সবার আগে, থাকলে শেষ fallback হিসেবে যোগ হয়।
    final onDevicePath = await ref
        .read(appDatabaseProvider)
        .getSetting(AppConstants.settingOnDeviceModel);
    final hasOnDevice = onDevicePath != null &&
        onDevicePath.isNotEmpty &&
        File(onDevicePath).existsSync();

    Future<void> add(int providerId, String modelId) async {
      final p = await repo.loadProvider(providerId);
      if (p == null) return;
      out.add((
        ProviderRepository.clientFor(
          apiFormat: p.apiFormat,
          baseUrl: p.row.baseUrl,
          apiKey: p.apiKey,
          modelId: modelId,
        ),
        ModelRef(providerId: providerId, modelId: modelId),
      ));
    }

    if (hasOnDevice && model == null) {
      out.insert(
        0,
        (
          OnDeviceLlmClient(onDeviceEngine),
          ModelRef(providerId: 0, modelId: onDevicePath.split('/').last),
        ),
      );
    }
    if (model != null) await add(model.providerId, model.modelId);
    for (final row in providers) {
      if (model != null && row.id == model.providerId) continue;
      await add(row.id, fallbackModel);
    }
    if (hasOnDevice && model != null) {
      out.add((
        OnDeviceLlmClient(onDeviceEngine),
        ModelRef(providerId: 0, modelId: onDevicePath.split('/').last),
      ));
    }
    return out;
  }

  static const _summaryThresholdChars = 24000;

  /// M3: কনটেক্সট উইন্ডোর কাছাকাছি গেলে পুরনো অর্ধেক সারসংক্ষেপ করে ছোট করা।
  Future<List<LlmMessage>> _maybeSummarize(
      List<LlmMessage> history, LlmClient client) async {
    final totalChars = history.fold<int>(0, (n, m) => n + m.content.length);
    if (totalChars < _summaryThresholdChars || history.length < 4) {
      return history;
    }
    final cut = history.length ~/ 2;
    final transcript =
        history.sublist(0, cut).map((m) => '${m.role}: ${m.content}').join('\n');
    try {
      final sb = StringBuffer();
      await for (final ev in client.streamChat(
        messages: [
          const LlmMessage(
              role: 'system',
              content: 'Summarise the conversation so far in under 300 words, '
                  'keeping facts, decisions and open tasks.'),
          LlmMessage(role: 'user', content: transcript),
        ],
        options: const LlmOptions(maxTokens: 512),
      )) {
        if (ev is TextDelta) sb.write(ev.delta);
        if (ev is ErrorEvent) return history;
      }
      final summary = sb.toString().trim();
      if (summary.isEmpty) return history;
      return [
        LlmMessage(
            role: 'system',
            content: 'Earlier conversation summary: $summary'),
        ...history.sublist(cut),
      ];
    } catch (_) {
      return history;
    }
  }

  static final RegExp _retryable =
      RegExp(r'40[24]|429|5\d\d|timeout|timed out|connection|socket|'
          r'unavailable|overloaded|rate limit|quota|deprecated|terms',
          caseSensitive: false);

  static bool isRetryableError(String error) => _retryable.hasMatch(error);

  /// M3: শেষ উত্তর বাদ দিয়ে শেষ user মেসেজ আবার পাঠানো।
  Future<void> regenerate() async {
    final s = _current();
    if (s.busy || s.messages.isEmpty) return;
    String? lastUser;
    for (final m in s.messages.reversed) {
      if (m.role == 'user') {
        lastUser = m.content;
        break;
      }
      if (m.role != 'assistant') break;
    }
    if (lastUser == null) return;

    final db = ref.read(appDatabaseProvider);
    final chatId = s.chatId;
    if (chatId != null) {
      final rows = await (db.select(db.messages)
            ..where((m) => m.chatId.equals(chatId))
            ..orderBy([(m) => OrderingTerm.desc(m.createdAt)]))
          .get();
      for (final r in rows) {
        if (r.role == 'user') {
          await (db.delete(db.messages)..where((x) => x.id.equals(r.id))).go();
          break;
        }
        if (r.role == 'assistant') {
          await (db.delete(db.messages)..where((x) => x.id.equals(r.id))).go();
        }
      }
    }

    final kept = <ChatMessageView>[];
    var dropping = true;
    for (final m in s.messages.reversed) {
      if (dropping && (m.role == 'assistant' || m.role == 'user')) continue;
      dropping = false;
      kept.insert(0, m);
    }
    state = AsyncData(s.copyWith(messages: kept));
    await send(lastUser);
  }

  /// M3: attachment — টেক্সট-জাত ফাইল প্রম্পটে সরাসরি যুক্ত হয়;
  /// ছবি/PDF-এর ভেতরের কনটেন্ট এই বিল্ড পড়তে পারে না — সেটা সৎভাবে জানানো হয়।
  /// Upgrade 2: attachment নিয়ে pending চিপে রাখা — পরের মেসেজের সাথে যাবে।
  /// ছবি → vision মডেলে base64 হয়ে যায়; PDF → pdfbox দিয়ে পেজ-বাই-পেজ টেক্সট।
  Future<void> sendAttachment(PlatformFile file) async {
    final name = file.name;
    final ext = name.split('.').last.toLowerCase();
    final path = file.path;

    if (['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'].contains(ext) &&
        path != null) {
      final bytes = await File(path).readAsBytes();
      final mime = switch (ext) {
        'png' => 'image/png',
        'gif' => 'image/gif',
        'webp' => 'image/webp',
        'bmp' => 'image/bmp',
        _ => 'image/jpeg',
      };
      final modelId = _current().modelRef?.modelId ?? '';
      if (!modelSupportsVision(modelId)) {
        _attachmentWarning = 'ছবি যুক্ত হয়েছে, কিন্তু চালু মডেল ($modelId) '
            'হয়তো ছবি বোঝে না — vision-capable মডেল বেছে নিন।';
      }
      state = AsyncData(_current().copyWith(
        pendingAttachments: [
          ..._current().pendingAttachments,
          PendingAttachment(
            name: name,
            kind: 'image',
            path: path,
            base64: base64Encode(bytes),
            mimeType: mime,
          ),
        ],
      ));
      return;
    }

    if (ext == 'pdf' && path != null) {
      state = AsyncData(_current().copyWith(
        pendingAttachments: [
          ..._current().pendingAttachments,
          PendingAttachment(name: name, kind: 'pdf', path: path),
        ],
      ));
      return;
    }

    // UX upgrade: .docx — zip থেকে word/document.xml খুলে টেক্সট বের করা।
    if (ext == 'docx' && path != null) {
      final text = _extractDocxText(path);
      final content = text == null
          ? '[Attachment: $name — could not read docx]'
          : 'Attached Word document `$name`:\n$text';
      await send(content);
      return;
    }

    const textExts = {
      'txt', 'md', 'dart', 'py', 'js', 'ts', 'json', 'yaml', 'yml',
      'html', 'css', 'csv', 'log', 'kt', 'java', 'sh', 'toml', 'xml',
    };
    String content;
    try {
      if (textExts.contains(ext) && path != null) {
        final body = await File(path).readAsString();
        content = 'Attached file `$name`:\n```\n$body\n```';
      } else {
        content = '[Attachment: $name — unsupported type; this build parses '
            'images (vision models), PDFs and text files.]';
      }
    } catch (e) {
      content = '[Attachment: $name — could not read file: $e]';
    }
    await send(content);
  }

  /// UI পড়ে সতর্কবার্তা দেখায় (ছবি অ্যাটাচ করা হলে vision-হীন মডেলে)।
  String? get attachmentWarning => _attachmentWarning;
  String? _attachmentWarning;

  /// .docx → word/document.xml থেকে প্লেইন টেক্সট (archive প্যাকেজ, pure Dart)।
  static String? _extractDocxText(String path) {
    try {
      final input = File(path).readAsBytesSync();
      final archive = ZipDecoder().decodeBytes(input);
      final docXml = archive.findFile('word/document.xml');
      if (docXml == null) return null;
      var xml = utf8.decode(docXml.content as List<int>);
      // প্যারাগ্রাফ সীমানায় নিউলাইন, বাকি ট্যাগ মুছে ফেলা।
      xml = xml.replaceAll('</w:p>', '\n');
      xml = xml.replaceAll(RegExp(r'<[^>]+>'), '');
      xml = xml
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll('&apos;', "'");
      final text = xml.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
      return text.isEmpty ? null : text;
    } catch (_) {
      return null;
    }
  }

  void clearAttachments() {
    state = AsyncData(_current().copyWith(clearAttachments: true));
  }

  /// PDF টেক্সট নেয়া — Android-এ pdfbox নেটিভ ব্রিজ; না চললে সৎ এরর।
  Future<String> _extractPdfText(String path, String name) async {
    final bridge = NativeBridge();
    try {
      final out = await bridge.extractPdfText(path) ?? '';
      if (out.startsWith('ERROR:')) return '[PDF $name: $out]';
      return out;
    } catch (e) {
      return '[PDF $name: could not extract text — $e]';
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
      ..register(MemoryReadTool(MemoryManager(ref.read(appDatabaseProvider))))
      ..register(MemoryWriteTool(MemoryManager(ref.read(appDatabaseProvider))))
      ..register(SkillLoadTool(SkillLoader()))
      ..register(ScheduleTaskTool(Scheduler(ref.read(appDatabaseProvider))));
    registerFileTools(registry);
    registry.register(FileGenerateTool());
    registerPhoneTools(registry);
    registry.register(ImageGenerateTool(
      geminiKeyProvider: () => _keyForHost('generativelanguage.googleapis.com'),
      openaiKeyProvider: () => _keyForHost('api.openai.com'),
      freeFallbackEnabled: () =>
          ref.read(settingsControllerProvider).valueOrNull?.imageFreeFallback ?? true,
    ));
    registry.register(DeepResearchTool(
      llm: _researchLlm,
    ));
    registry.register(CanvasTool());
    registry.register(YoutubeTool(llm: _researchLlm));
    registry.register(ChartTool());
    registry.register(BrowserOpenTool());
    registry.register(BrowserOpenTool(inspectOnly: true));
    registry.register(BrowserActTool());
    return registry;
  }

  /// একটা host-এর সাথে ম্যাচ করা প্রথম প্রোভাইডারের API key।
  Future<String?> _keyForHost(String host) async {
    try {
      final repo = ref.read(providerRepositoryProvider);
      final rows = await repo.listProviders();
      for (final row in rows) {
        if (!row.baseUrl.toLowerCase().contains(host)) continue;
        final withKey = await repo.loadProvider(row.id);
        if (withKey?.apiKey.isNotEmpty == true) return withKey!.apiKey;
      }
    } catch (_) {}
    return null;
  }

  /// deep_research-এর ভেতরের LLM কল (decomposition + synthesis)।
  Future<String> _researchLlm(String prompt) async {
    final candidates = await _clientCandidates(null);
    if (candidates.isEmpty) {
      throw Exception('No active model configured for research synthesis');
    }
    final client = candidates.first.$1;
    final buffer = StringBuffer();
    await for (final ev in client.streamChat(
      messages: [LlmMessage(role: 'user', content: prompt)],
      options: const LlmOptions(maxTokens: 2048),
    )) {
      if (ev is TextDelta) buffer.write(ev.delta);
      if (ev is ErrorEvent) throw Exception(ev.message);
    }
    return buffer.toString();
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

  /// file_generate-এর ফলাফলে শেষ assistant মেসেজে ফাইল পাথ জুড়ে দেয়।
  void _attachGeneratedFile(String path) {
    _mutateMessages((msgs) {
      if (msgs.isEmpty || msgs.last.role != 'assistant') return msgs;
      final copy = List<ChatMessageView>.from(msgs);
      copy[copy.length - 1] =
          copy.last.copyWith(generatedFilePath: path);
      return copy;
    });
  }

  /// image_generate সফল হলে শেষ assistant মেসেজে ছবির কার্ড জুড়ে দেয়।
  void _attachImage(String path, String backend, String prompt) {
    _mutateMessages((msgs) {
      if (msgs.isEmpty || msgs.last.role != 'assistant') return msgs;
      final copy = List<ChatMessageView>.from(msgs);
      copy[copy.length - 1] = copy.last.copyWith(
        imagePath: path,
        imageBackend: backend,
        imagePrompt: prompt,
      );
      return copy;
    });
  }

  /// deep_research-এর স্টেজ লাইনগুলো শেষ assistant মেসেজে জুড়ে দেয়।
  void _attachResearchProgress(String output) {
    _mutateMessages((msgs) {
      if (msgs.isEmpty || msgs.last.role != 'assistant') return msgs;
      final copy = List<ChatMessageView>.from(msgs);
      copy[copy.length - 1] =
          copy.last.copyWith(researchOutput: output);
      return copy;
    });
  }

  /// canvas টুলের আর্টিফ্যাক্ট শেষ assistant মেসেজে জুড়ে দেয়।
  void _attachCanvas(String id, String title, String path, int version) {
    _mutateMessages((msgs) {
      if (msgs.isEmpty || msgs.last.role != 'assistant') return msgs;
      final copy = List<ChatMessageView>.from(msgs);
      copy[copy.length - 1] = copy.last.copyWith(
        canvasId: id,
        canvasTitle: title,
        canvasPath: path,
        canvasVersion: version,
      );
      return copy;
    });
  }

  /// chart_generate সফল হলে শেষ assistant মেসেজে চার্ট কার্ড জুড়ে দেয়।
  void _attachChart(
      String path, String type, String title, String dataJson) {
    _mutateMessages((msgs) {
      if (msgs.isEmpty || msgs.last.role != 'assistant') return msgs;
      final copy = List<ChatMessageView>.from(msgs);
      copy[copy.length - 1] = copy.last.copyWith(
        chartPath: path,
        chartType: type,
        chartTitle: title,
        chartDataJson: dataJson,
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
