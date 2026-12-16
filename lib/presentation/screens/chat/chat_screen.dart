import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../domain/audio/tts_service.dart';
import '../../../domain/tools/chart_tool.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/native/native_bridge.dart';
import '../../../data/db/database.dart';
import '../../../data/providers/provider_repository.dart';
import '../../widgets/provider_models_sheet.dart';
import '../../../data/voice/groq_whisper.dart';
import '../../../domain/agent/agent_loop.dart' show ApprovalRequest;
import '../../../domain/agent/permission_gate.dart' show AutonomyMode;
import '../../../core/settings/settings_controller.dart';
import '../../../domain/chat/chat_controller.dart';
import '../../widgets/image_result_card.dart';
import '../../widgets/research_progress_card.dart';
import '../../widgets/tts_player_bar.dart';
import '../../widgets/chart_result_card.dart';
import '../../widgets/browser_sheet.dart';
import '../canvas/canvas_screen.dart';
import '../../../domain/skills/skill_loader.dart';

/// আসল চ্যাট স্ক্রিন: বাবল-ছাড়া স্ট্রিমিং, প্ল্যান কার্ড, টুল চিপ,
/// পারমিশন বটম শিট, স্টপ বাটন, মডেল পিকার।
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _speech = SpeechToText();
  bool _speechReady = false;
  bool _listening = false;

  // Groq Whisper (প্রাইমারি) রেকর্ডিং স্টেট; ব্যর্থ হলে নীরবে লোকাল STT।
  final _recorder = AudioRecorder();
  bool _recording = false;
  bool _whisperMode = false;
  bool _transcribing = false;
  String? _recordingPath;

  final _controller = TextEditingController();
  final _scroll = ScrollController();

  List<SkillInfo> _slashCommands = const [];
  bool _showSlash = false;

  // Read-Aloud: ভাসমান প্লেয়ার সহ TTS সার্ভিস।
  final TtsService _tts = TtsService();

  void _listenTo(String content) {
    showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TtsPlayerBar(
        service: _tts,
        onDismiss: () => Navigator.of(context).pop(),
      ),
    );
    _tts.speakMarkdown(content);
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => _updateSlash(_controller.text));
    SkillLoader().slashCommands().then((cmds) {
      if (mounted) setState(() => _slashCommands = cmds);
    });
  }

  /// Upgrade 5: `/` দিয়ে শুরু হলে command/skill autocomplete।
  void _updateSlash(String text) {
    final active = text.startsWith('/') && !text.contains('\n');
    if (active != _showSlash) setState(() => _showSlash = active);
  }

  void _applySlash(SkillInfo s) {
    _controller.text = '/${s.slug} ';
    _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length));
    setState(() => _showSlash = false);
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final chat = ref.watch(chatControllerProvider).value ?? const ChatState();

    // পারমিশন বটম শিট (§5.4)।
    ref.listen(chatControllerProvider, (prev, next) {
      final approval = next.value?.pendingApproval;
      if (approval != null && prev?.value?.pendingApproval == null) {
        _showPermissionSheet(context, approval);
      }
    });

    return Column(
      children: [
        Expanded(
          child: (chat.messages.isEmpty && chat.activity.isEmpty)
              ? _buildEmpty(context, l)
              : _buildChatList(context, chat),
        ),
        _buildInputBar(context, l, chat),
      ],
    );
  }

  void _showPermissionSheet(BuildContext context, ApprovalRequest request) {
    showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.gpp_maybe_outlined,
                        color: AppColors.accentPurple),
                    const SizedBox(width: 8),
                    Text('Permission needed',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 12),
                Text('Tool: ${request.toolName}'),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    request.arguments.entries
                        .map((e) => '${e.key}: ${e.value}')
                        .join('\n'),
                    style: const TextStyle(
                        fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                const SizedBox(height: 8),
                Text(request.reason,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 16),
                if (request.toolName == 'browser_act') ...[
                  OutlinedButton.icon(
                    icon: const Icon(Icons.open_in_browser, size: 18),
                    label: const Text('View / Take Over browser'),
                    onPressed: () {
                      BrowserSheet.show(sheetContext);
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          ref
                              .read(chatControllerProvider.notifier)
                              .respondApproval(false);
                          Navigator.pop(sheetContext);
                        },
                        child: const Text('Deny'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          ref
                              .read(chatControllerProvider.notifier)
                              .respondApproval(true);
                          Navigator.pop(sheetContext);
                        },
                        child: const Text('Allow once'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmpty(BuildContext context, AppLocalizations l) {
    final chat = ref.watch(chatControllerProvider).value ?? const ChatState();
    final cs = Theme.of(context).colorScheme;
    final autonomyLabel = switch (chat.autonomy) {
      AutonomyMode.askEverything => l.autonomyAskEverything,
      AutonomyMode.smart => l.autonomySmart,
      AutonomyMode.fullAuto => l.autonomyFullAuto,
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.claudeTerracotta, AppColors.claudeIndigo],
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(Icons.travel_explore, size: 32, color: Colors.white),
            ),
            const SizedBox(height: 20),
            Text(
              l.chatGreeting,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w500,
                    fontFamily: 'serif',
                    height: 1.3,
                  ),
            ),
            const SizedBox(height: 16),
            // একটাই পিল: সক্রিয় মডেল + মোড (কোনো জটিল প্রম্পট বোতাম নেই)।
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.bolt, size: 14, color: cs.primary),
                  const SizedBox(width: 6),
                  Text(
                    '${chat.modelRef?.modelId ?? 'model'} • $autonomyLabel',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatList(BuildContext context, ChatState chat) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
    final widgets = <Widget>[
      for (final a in chat.activity) _ActivityBlock(item: a),
      for (final m in chat.messages)
        _MessageBlock(
          message: m,
          onRegenerate: m.role == 'assistant' && !chat.busy
              ? () => ref.read(chatControllerProvider.notifier).regenerate()
              : null,
          onSendPrompt: chat.busy
              ? null
              : (p) => ref.read(chatControllerProvider.notifier).send(p),
          onListen:
              m.role == 'assistant' && m.content.isNotEmpty && !m.isStreaming
                  ? _listenTo
                  : null,
          onSwitchModel: m.role == 'assistant' && !chat.busy
              ? _switchModel
              : null,
        ),
    ];
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      children: widgets,
    );
  }

  Widget _buildInputBar(BuildContext context, AppLocalizations l, ChatState chat) {
    final busy = chat.busy;
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (chat.pendingAttachments.isNotEmpty)
              _AttachmentChips(chat: chat),
            if (_recording || _listening || _transcribing)
              Padding(
                padding: const EdgeInsets.only(bottom: 4, right: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _VoiceLanguageChip(
                      isBn: _voiceLang() == 'bn',
                      onToggle: _transcribing
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              final next =
                                  _voiceLang() == 'bn' ? 'en' : 'bn';
                              ref
                                  .read(settingsControllerProvider.notifier)
                                  .setVoiceLanguage(next);
                              setState(() {});
                            },
                    ),
                    const SizedBox(width: 6),
                    _VoiceBadge(
                      label: _transcribing
                          ? l.voiceTranscribing
                          : (_whisperMode ? 'Whisper' : 'Local'),
                      active: _recording || _listening,
                    ),
                  ],
                ),
              ),
            if (_showSlash) _SlashSuggestions(
              commands: _slashCommands,
              query: _controller.text,
              onSelect: _applySlash,
            ),
            // Claude-স্টাইল চওড়া ফ্লোটিং পিল — মডেল চিপ টপ বারে উঠে গেছে,
            // তাই টেক্সট ফিল্ড সবসময় পুরো প্রস্থ পায় (3 লাইনে চাপা পড়ে না)।
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: cs.outlineVariant),
                boxShadow: [
                  BoxShadow(
                    color: cs.shadow.withValues(alpha: 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: l.attachTooltip,
                    onPressed: busy ? null : _pickAttachment,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      enabled: !busy,
                      minLines: 1,
                      maxLines: 5,
                      onSubmitted: busy ? null : _send,
                      decoration: InputDecoration(
                        hintText: l.inputHint,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l.voiceTooltip,
                    onPressed: (busy || _transcribing) ? null : _toggleVoice,
                    icon: _recording
                        ? const _PulsingMic()
                        : (_listening
                            ? const Icon(Icons.mic, color: AppColors.danger)
                            : const Icon(Icons.mic_none_outlined)),
                  ),
                  _recording
                      ? IconButton.filled(
                          tooltip: 'Cancel recording',
                          onPressed: _cancelRecording,
                          icon: const Icon(Icons.close, color: AppColors.danger),
                        )
                      : busy
                          ? IconButton.filled(
                              tooltip: 'Stop',
                              onPressed: () => ref
                                  .read(chatControllerProvider.notifier)
                                  .stop(),
                              icon: const Icon(Icons.stop,
                                  color: AppColors.danger),
                            )
                          : IconButton.filled(
                              tooltip: l.sendTooltip,
                              onPressed: () => _send(_controller.text),
                              icon: const Icon(Icons.arrow_upward, size: 20),
                            ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// ভয়েস টাইপিং ভাষা — settings-এ সেভ থাকে ('bn' | 'en')।
  String _voiceLang() =>
      ref.read(settingsControllerProvider).value?.voiceLanguage ?? 'bn';

  /// দুই-স্তরের ভয়েস ইনপুট:
  /// ১) প্রাইমারি — Groq Whisper (whisper-large-v3-turbo), .m4a রেকর্ড করে
  ///    ট্রান্সক্রাইব (বাংলা+ইংরেজি মিক্সে সবচেয়ে ভালো)।
  /// ২) ব্যাকআপ — Groq key নেই/অফলাইন/ব্যর্থ হলে নীরবে ডিভাইসের
  ///    লোকাল speech_to_text (bn-BD/en-US), কোনো ব্লকিং এরর ছাড়া।
  Future<void> _toggleVoice() async {
    if (_recording) {
      await _stopWhisperAndTranscribe();
      return;
    }
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    if (_transcribing) return;

    String? groqKey;
    try {
      groqKey = await ref.read(providerRepositoryProvider).groqVoiceKey();
    } catch (_) {
      groqKey = null;
    }
    if (groqKey != null && groqKey.isNotEmpty) {
      final started = await _startWhisperRecording();
      if (started) return;
    }
    await _startLocal();
  }

  Future<bool> _startWhisperRecording() async {
    try {
      if (!await _recorder.hasPermission()) return false;
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: path,
      );
      setState(() {
        _recording = true;
        _whisperMode = true;
        _recordingPath = path;
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _stopWhisperAndTranscribe() async {
    final path = await _recorder.stop();
    setState(() {
      _recording = false;
      _transcribing = true;
    });
    try {
      String? text;
      String? groqKey;
      try {
        groqKey = await ref.read(providerRepositoryProvider).groqVoiceKey();
      } catch (_) {
        groqKey = null;
      }
      if (path != null && path.isNotEmpty && groqKey != null) {
        final lang = _voiceLang();
        text = await GroqWhisperClient().transcribe(
          audioPath: path,
          apiKey: groqKey,
          language: lang,
          prompt: lang == 'bn'
              ? 'বাংলায় পরিষ্কারভাবে লিখুন। ইংরেজি টেকনিক্যাল শব্দ যেমন API, '
                  'GitHub, APK, Flutter ইংরেজিতেই রাখুন।'
              : null,
        );
      }
      if (text == null || text.trim().isEmpty) {
        if (path != null && path.isNotEmpty) {
          GroqWhisperClient.deleteRecording(path);
        }
        setState(() {
          _transcribing = false;
          _recordingPath = null;
        });
        await _startLocal();
        return;
      }
      _insertText(text.trim());
    } finally {
      final leftover = _recordingPath;
      if (leftover != null) GroqWhisperClient.deleteRecording(leftover);
      if (mounted) {
        setState(() {
          _transcribing = false;
          _recordingPath = null;
        });
      }
    }
  }

  Future<void> _cancelRecording() async {
    try {
      final path = await _recorder.stop();
      if (path != null && path.isNotEmpty) {
        GroqWhisperClient.deleteRecording(path);
      }
    } catch (_) {}
    setState(() {
      _recording = false;
      _whisperMode = false;
      _transcribing = false;
      _recordingPath = null;
    });
  }

  /// মডেল-এরর হলে বর্তমান প্রোভাইডারের লাইভ মডেল শীট খোলা — এক ট্যাপে
  /// অন্য মডেল বেছে নেওয়া যায়।
  Future<void> _switchModel() async {
    try {
      final list =
          await ref.read(providerListProvider.future).timeout(const Duration(seconds: 5));
      if (list.isEmpty || !mounted) return;
      final chat = ref.read(chatControllerProvider).valueOrNull;
      final currentProviderId = chat?.modelRef?.providerId;
      ProviderConfig target = list.first;
      for (final p in list) {
        if (p.id == currentProviderId) {
          target = p;
          break;
        }
      }
      await showProviderModelsSheet(context, ref, target);
    } catch (_) {}
  }

  void _insertText(String text) {
    final current = _controller.text;
    final merged = current.isEmpty ? text : '$current $text';
    _controller.text = merged;
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: merged.length),
    );
  }

  /// লোকাল অফলাইন ব্যাকআপ: অ্যাপের ভাষা বাংলা হলে bn-BD, নাহলে en-US।
  /// লাইভ partial টেক্সট ইনপুট বক্সে স্ট্রিম হয়।
  Future<void> _startLocal() async {
    if (!_speechReady) {
      try {
        _speechReady = await _speech.initialize(
          onError: (_) => setState(() => _listening = false),
        );
      } catch (_) {
        _speechReady = false;
      }
    }
    if (!mounted) return;
    if (!_speechReady) {
      _snack(AppLocalizations.of(context)!.voiceNotAvailable);
      return;
    }
    final isBn = _voiceLang() == 'bn';
    final localeId = isBn ? 'bn_BD' : 'en_US';
    final availableLocales = await _speech.locales();
    if (!mounted) return;
    final hasLocale =
        availableLocales.any((x) => x.localeId.startsWith(isBn ? 'bn' : 'en'));
    setState(() {
      _listening = true;
      _whisperMode = false;
    });
    await _speech.listen(
      localeId: hasLocale ? localeId : 'en-US',
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
      ),
      onResult: (result) {
        setState(() {
          _controller.text = result.recognizedWords;
          _controller.selection = TextSelection.fromPosition(
            TextPosition(offset: _controller.text.length),
          );
        });
        if (result.finalResult && !_speech.isListening) {
          setState(() => _listening = false);
        }
      },
    );
  }

  Future<void> _pickAttachment() async {
    final l = AppLocalizations.of(context)!;
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.any);
      final file = res?.files.single;
      if (file == null) return;
      await ref.read(chatControllerProvider.notifier).sendAttachment(file);
      final warn =
          ref.read(chatControllerProvider.notifier).attachmentWarning;
      if (warn != null) _snack(warn);
    } catch (e) {
      _snack('${l.errorGeneric} ($e)');
    }
  }

  void _send(String text) {
    final hasAttachments = ref
        .read(chatControllerProvider)
        .value
        ?.pendingAttachments
        .isNotEmpty ??
        false;
    if (text.trim().isEmpty && !hasAttachments) return;
    if (_showSlash) setState(() => _showSlash = false);
    _controller.clear();
    ref.read(chatControllerProvider.notifier).send(text);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// প্ল্যান কার্ড বা টুল চিপ।
class _ActivityBlock extends StatelessWidget {
  const _ActivityBlock({required this.item});

  final ActivityItem item;

  @override
  Widget build(BuildContext context) {
    if (item is PlanActivity) {
      final plan = item as PlanActivity;
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.darkSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.accentPurple.withAlpha(80)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.checklist, size: 16, color: AppColors.accentPurple),
                const SizedBox(width: 6),
                Text('Plan',
                    style: Theme.of(context)
                        .textTheme
                        .labelMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 6),
            for (final p in plan.items)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    p.done ? Icons.check_box : Icons.check_box_outline_blank,
                    size: 15,
                    color: p.done ? AppColors.success : AppColors.textSecondaryDark,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      p.text,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
          ],
        ),
      );
    }

    final tool = item as ToolActivity;
    final (icon, color) = switch (tool.status) {
      ToolChipStatus.running => (Icons.sync, AppColors.accentBlue),
      ToolChipStatus.done => (Icons.check_circle, AppColors.success),
      ToolChipStatus.denied => (Icons.block, AppColors.textSecondaryDark),
      ToolChipStatus.error => (Icons.error_outline, AppColors.danger),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.darkSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 8),
            Text(
              tool.name,
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tool.output ?? tool.argsPreview,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: AppColors.textSecondaryDark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// এক মেসেজ-ব্লক: বাবল নেই, পুরো প্রস্থে।
class _MessageBlock extends StatelessWidget {
  const _MessageBlock(
      {required this.message,
      this.onRegenerate,
      this.onSendPrompt,
      this.onListen,
      this.onSwitchModel});

  final ChatMessageView message;
  final VoidCallback? onRegenerate;

  /// 🔊 Listen — AI উত্তর পড়ে শোনানো (Read-Aloud)।
  final void Function(String content)? onListen;

  /// ImageResultCard-এর "Regenerate" — একই প্রম্পট নতুন মেসেজ হিসেবে পাঠায়।
  final void Function(String prompt)? onSendPrompt;

  /// "Switch Model" — মডেল 404/400/429 দিলে অন্য মডেলে এক ট্যাপে যাওয়া।
  final VoidCallback? onSwitchModel;

  /// এই মেসেজটি কি মডেল-সংক্রান্ত error (404/400/429)? তাহলে Switch Model
  /// বাটন দেখানো হবে।
  static final RegExp _modelError = RegExp(
      r'404|400|429|model not found|rate limit|quota|insufficient|'
      r'terms|deprecated|not found for api version',
      caseSensitive: false);

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isUser ? 'You' : 'Seek Hunter',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color:
                        isUser ? AppColors.textSecondaryDark : AppColors.accentBlue,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (!message.isStreaming && message.content.isNotEmpty)
                _MessageActions(
                  content: message.content,
                  onRegenerate: isUser ? null : onRegenerate,
                  onListen: isUser ? null : onListen,
                ),
            ],
          ),
          const SizedBox(height: 4),
          SelectableText(
            message.content + (message.isStreaming ? ' ▌' : ''),
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
          ),
          if (message.generatedFilePath != null) ...[
            const SizedBox(height: 10),
            _FileReadyCard(path: message.generatedFilePath!),
          ],
          if (message.researchOutput != null) ...[
            const SizedBox(height: 8),
            ResearchProgressCard.fromOutput(message.researchOutput!)
                .copyWithReport(message.content),
          ],
          if (message.canvasPath != null) ...[
            const SizedBox(height: 8),
            _CanvasCard(
              artifactId: message.canvasId!,
              title: message.canvasTitle ?? 'Artifact',
              path: message.canvasPath!,
              version: message.canvasVersion ?? 1,
              onEditRequest: onSendPrompt == null
                  ? (msg) {}
                  : (msg) => onSendPrompt!(msg),
            ),
          ],
          if (message.imagePath != null) ...[
            const SizedBox(height: 8),
            ImageResultCard(
              imagePath: message.imagePath!,
              prompt: message.imagePrompt,
              backend: message.imageBackend,
              onRegenerate: onSendPrompt == null
                  ? null
                  : (prompt) => onSendPrompt!(prompt),
            ),
          ],
          if (message.chartPath != null) ...[
            const SizedBox(height: 8),
            ChartResultCard(
              imagePath: message.chartPath!,
              type: message.chartType ?? 'bar',
              title: message.chartTitle ?? 'Chart',
              dataTable: _parseChartTable(message.chartDataJson),
            ),
          ],
          if (!isUser &&
              !message.isStreaming &&
              onSwitchModel != null &&
              _modelError.hasMatch(message.content))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.swap_horiz, size: 16),
                  label: const Text('Switch Model'),
                  onPressed: onSwitchModel,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// canvas আর্টিফ্যাক্টের "Open in Canvas" কার্ড — CanvasScreen খোলে।
List<ChartSeries>? _parseChartTable(String? json) {
  if (json == null || json.isEmpty) return null;
  try {
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    return [
      for (final s in (decoded['series'] as List? ?? const []))
        ChartSeries.fromJson((s as Map).cast<String, dynamic>()),
    ];
  } catch (_) {
    return null;
  }
}

class _CanvasCard extends StatelessWidget {
  const _CanvasCard({
    required this.artifactId,
    required this.title,
    required this.path,
    required this.version,
    required this.onEditRequest,
  });

  final String artifactId;
  final String title;
  final String path;
  final int version;
  final void Function(String message) onEditRequest;

  /// <base>/.seekhunter/canvas/<id>/vN.html → <base>
  String get _baseDir {
    final marker = '/.seekhunter/canvas/';
    final i = path.indexOf(marker);
    return i == -1 ? Directory(path).parent.parent.path : path.substring(0, i);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          const Icon(Icons.web_asset, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall),
                Text('Live artifact • v$version',
                    style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: () {
              final file = File(path);
              final html =
                  file.existsSync() ? file.readAsStringSync() : '';
              CanvasScreen.open(
                context,
                artifactId: artifactId,
                title: title,
                html: html,
                baseDir: _baseDir,
                onEditRequest: onEditRequest,
              );
            },
            child: const Text('Open'),
          ),
        ],
      ),
    );
  }
}

/// file_generate সফল হলে চ্যাটে "File Ready" কার্ড — Open ও Share/Save বাটন।
class _FileReadyCard extends StatelessWidget {
  const _FileReadyCard({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final name = path.split('/').last;
    final ext = name.contains('.') ? name.split('.').last.toUpperCase() : 'FILE';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(
              ext.length > 4 ? 'FILE' : ext,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: cs.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('File ready ✓',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 2),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Open',
            icon: const Icon(Icons.open_in_new, size: 20),
            onPressed: () async {
              final ok = await NativeBridge().openFile(path);
              if (context.mounted && !ok) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('No app found to open .$ext files')),
                );
              }
            },
          ),
          IconButton(
            tooltip: 'Share / Save to Downloads',
            icon: const Icon(Icons.share_outlined, size: 20),
            onPressed: () async {
              try {
                await Share.shareXFiles([XFile(path)], text: name);
              } catch (_) {}
            },
          ),
        ],
      ),
    );
  }
}

/// মডেল পিকার চিপ।
/// M3: মেসেজ অ্যাকশন — কপি, আর assistant উত্তরে regenerate।
class _MessageActions extends StatelessWidget {
  const _MessageActions({required this.content, this.onRegenerate, this.onListen});

  final String content;
  final VoidCallback? onRegenerate;

  /// 🔊 Listen — Read-Aloud চালু করে।
  final void Function(String)? onListen;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      iconSize: 16,
      icon: const Icon(Icons.more_horiz, color: AppColors.textSecondaryDark),
      onSelected: (v) {
        if (v == 'copy') {
          Clipboard.setData(ClipboardData(text: content));
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l.msgCopied)),
          );
        } else if (v == 'regen') {
          onRegenerate?.call();
        } else if (v == 'listen') {
          onListen?.call(content);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'copy', child: Text(l.msgCopy)),
        if (onListen != null)
          const PopupMenuItem(value: 'listen', child: Text('🔊 Listen')),
        if (onRegenerate != null)
          PopupMenuItem(value: 'regen', child: Text(l.msgRegenerate)),
      ],
    );
  }
}

/// Upgrade 2: pending attachment চিপ — ছবি হলে থাম্বনেইল, PDF হলে আইকন।
class _AttachmentChips extends ConsumerWidget {
  const _AttachmentChips({required this.chat});

  final ChatState chat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        children: [
          for (final a in chat.pendingAttachments)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Stack(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        if (a.kind == 'image' && a.path != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.file(
                              File(a.path!),
                              width: 40,
                              height: 40,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const SizedBox(
                                width: 40,
                                height: 40,
                                child: Icon(Icons.broken_image_outlined),
                              ),
                            ),
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.picture_as_pdf_outlined,
                                color: AppColors.accentPurple),
                          ),
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 90),
                          child: Text(
                            a.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                  ),
                  Positioned(
                    top: -2,
                    right: -2,
                    child: GestureDetector(
                      onTap: () => ref
                          .read(chatControllerProvider.notifier)
                          .clearAttachments(),
                      child: Container(
                        decoration: const BoxDecoration(
                          color: AppColors.danger,
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(2),
                        child: const Icon(Icons.close,
                            size: 12, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Upgrade 5: `/command` autocomplete — Claude Code স্টাইল commands/*.md
/// ও user-invocable skills-এর তালিকা, টাইপ করা query অনুযায়ী ফিল্টার।
class _SlashSuggestions extends StatelessWidget {
  const _SlashSuggestions({
    required this.commands,
    required this.query,
    required this.onSelect,
  });

  final List<SkillInfo> commands;
  final String query;
  final ValueChanged<SkillInfo> onSelect;

  @override
  Widget build(BuildContext context) {
    final q = query.substring(1).split(' ').first.toLowerCase();
    final matches = [
      for (final c in commands)
        if (q.isEmpty ||
            c.slug.toLowerCase().contains(q) ||
            c.title.toLowerCase().contains(q))
          c,
    ].take(8).toList();
    if (matches.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      constraints: const BoxConstraints(maxHeight: 180),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: matches.length,
        itemBuilder: (context, i) {
          final c = matches[i];
          return ListTile(
            dense: true,
            leading: const Text('/',
                style: TextStyle(
                    color: AppColors.accentPurple,
                    fontWeight: FontWeight.bold)),
            title: Text('/${c.slug}',
                style: const TextStyle(fontFamily: 'monospace')),
            subtitle: Text(
              c.isCommand
                  ? (c.argumentHint == null
                      ? c.description
                      : '${c.argumentHint} — ${c.description}')
                  : c.description,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => onSelect(c),
          );
        },
      ),
    );
  }
}

/// Groq Whisper রেকর্ডিং চলাকালীন মাইক বাটনে হালকা pulse অ্যানিমেশন।
class _PulsingMic extends StatefulWidget {
  const _PulsingMic();

  @override
  State<_PulsingMic> createState() => _PulsingMicState();
}

class _PulsingMicState extends State<_PulsingMic>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween<double>(begin: 0.85, end: 1.1).animate(
        CurvedAnimation(parent: _c, curve: Curves.easeInOut),
      ),
      child: const Icon(Icons.mic, color: AppColors.danger),
    );
  }
}

/// ইনপুট বারের উপরে ছোট ব্যাজ: Whisper / Local / Transcribing…।
class _VoiceBadge extends StatelessWidget {
  const _VoiceBadge({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: active
            ? AppColors.danger.withValues(alpha: 0.12)
            : cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active
              ? AppColors.danger.withValues(alpha: 0.4)
              : cs.outlineVariant,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (active) ...[
            const SizedBox(
              width: 6,
              height: 6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.danger,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: active ? AppColors.danger : cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// ভয়েস ভাষা চিপ: বাংলা ⇄ English — settings-এ persist হয়।
class _VoiceLanguageChip extends StatelessWidget {
  const _VoiceLanguageChip({required this.isBn, required this.onToggle});

  final bool isBn;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onToggle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'বাংলা',
              style: TextStyle(
                fontSize: 11,
                fontWeight: isBn ? FontWeight.w800 : FontWeight.w400,
                color: isBn ? cs.primary : cs.onSurfaceVariant,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Text('/',
                  style: TextStyle(
                      fontSize: 11, color: cs.onSurfaceVariant)),
            ),
            Text(
              'English',
              style: TextStyle(
                fontSize: 11,
                fontWeight: !isBn ? FontWeight.w800 : FontWeight.w400,
                color: !isBn ? cs.primary : cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
