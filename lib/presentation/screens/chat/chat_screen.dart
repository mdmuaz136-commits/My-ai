import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../domain/agent/agent_loop.dart' show ApprovalRequest;
import '../../../domain/chat/chat_controller.dart';
import '../../../domain/models/models.dart';
import '../../../data/providers/provider_repository.dart';

/// আসল চ্যাট স্ক্রিন: বাবল-ছাড়া স্ট্রিমিং, প্ল্যান কার্ড, টুল চিপ,
/// পারমিশন বটম শিট, স্টপ বাটন, মডেল পিকার।
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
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
                    color: AppColors.darkSurfaceHigh,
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
    final suggestions = [
      l.suggestion1,
      l.suggestion2,
      l.suggestion3,
      l.suggestion4,
    ];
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
                  colors: [AppColors.accentBlue, AppColors.accentPurple],
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(Icons.travel_explore, size: 32),
            ),
            const SizedBox(height: 16),
            Text(
              l.chatEmptyGreeting,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              l.chatEmptySubtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondaryDark,
                  ),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final s in suggestions)
                  ActionChip(label: Text(s), onPressed: () => _send(s)),
              ],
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
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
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
                decoration: InputDecoration(hintText: l.inputHint),
              ),
            ),
            IconButton(
              tooltip: l.voiceTooltip,
              onPressed: () => _snack(l.comingSoon(3)),
              icon: const Icon(Icons.mic_none_outlined),
            ),
            const _ModelPickerChip(),
            const SizedBox(width: 4),
            busy
                ? IconButton.filled(
                    tooltip: 'Stop',
                    onPressed: () =>
                        ref.read(chatControllerProvider.notifier).stop(),
                    icon: const Icon(Icons.stop, color: AppColors.danger),
                  )
                : IconButton.filled(
                    tooltip: l.sendTooltip,
                    onPressed: () => _send(_controller.text),
                    icon: const Icon(Icons.send_outlined, size: 20),
                  ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAttachment() async {
    final l = AppLocalizations.of(context)!;
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.any);
      final file = res?.files.single;
      if (file == null) return;
      await ref.read(chatControllerProvider.notifier).sendAttachment(file);
    } catch (e) {
      _snack('${l.errorGeneric} ($e)');
    }
  }

  void _send(String text) {
    if (text.trim().isEmpty) return;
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
  const _MessageBlock({required this.message, this.onRegenerate});

  final ChatMessageView message;
  final VoidCallback? onRegenerate;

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
                ),
            ],
          ),
          const SizedBox(height: 4),
          SelectableText(
            message.content + (message.isStreaming ? ' ▌' : ''),
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }
}

/// মডেল পিকার চিপ।
class _ModelPickerChip extends ConsumerStatefulWidget {
  const _ModelPickerChip();

  @override
  ConsumerState<_ModelPickerChip> createState() => _ModelPickerChipState();
}

class _ModelPickerChipState extends ConsumerState<_ModelPickerChip> {
  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatControllerProvider).value ?? const ChatState();
    final label = chat.modelRef?.modelId ?? 'model';
    return ActionChip(
      label: Text(label, overflow: TextOverflow.ellipsis),
      onPressed: _pickModel,
    );
  }

  Future<void> _pickModel() async {
    final providers = await ref.read(providerListProvider.future);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Pick a model',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            if (providers.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                    'No providers yet. Add one from Settings → AI providers.'),
              ),
            for (final p in providers)
              ListTile(
                leading: const Icon(Icons.cloud_outlined),
                title: Text(p.name),
                subtitle: const Text('default model'),
                onTap: () {
                  ref
                      .read(chatControllerProvider.notifier)
                      .setModel(ModelRef(providerId: p.id, modelId: 'default'));
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// M3: মেসেজ অ্যাকশন — কপি, আর assistant উত্তরে regenerate।
class _MessageActions extends StatelessWidget {
  const _MessageActions({required this.content, this.onRegenerate});

  final String content;
  final VoidCallback? onRegenerate;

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
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'copy', child: Text(l.msgCopy)),
        if (onRegenerate != null)
          PopupMenuItem(value: 'regen', child: Text(l.msgRegenerate)),
      ],
    );
  }
}
