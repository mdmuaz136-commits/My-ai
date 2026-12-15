import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../domain/chat/chat_controller.dart';
import '../../../domain/models/models.dart';
import '../../../data/providers/provider_repository.dart';

/// আসল চ্যাট স্ক্রিন (M2+): বাবল-ছাড়া স্ট্রিমিং টেক্সট, স্টপ বাটন,
/// মডেল পিকার চিপ, খালি অবস্থায় সাজেশন চিপ।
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

    return Column(
      children: [
        Expanded(
          child: chat.messages.isEmpty
              ? _buildEmpty(context, l)
              : _buildMessageList(context, chat),
        ),
        _buildInputBar(context, l, chat),
      ],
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
            const SeekHunterLogoInline(),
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
                  ActionChip(
                    label: Text(s),
                    onPressed: () => _send(s),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageList(BuildContext context, ChatState chat) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      itemCount: chat.messages.length,
      itemBuilder: (context, i) {
        final m = chat.messages[i];
        return _MessageBlock(message: m);
      },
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
              onPressed: () => _snack(l.comingSoon(3)),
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

  void _send(String text) {
    if (text.trim().isEmpty) return;
    _controller.clear();
    ref.read(chatControllerProvider.notifier).send(text);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// এক মেসেজ-ব্লক: বাবল নেই, পুরো প্রস্থে পাতলা লেখা (ChatGPT-স্টাইল)।
class _MessageBlock extends StatelessWidget {
  const _MessageBlock({required this.message});

  final ChatMessageView message;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isUser ? 'You' : 'Seek Hunter',
            style: theme.textTheme.labelSmall?.copyWith(
              color: isUser ? AppColors.textSecondaryDark : AppColors.accentBlue,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          if (message.thinking != null &&
              message.thinking!.isNotEmpty &&
              !isUser)
            const _ThinkingHint(),
          if (message.error != null)
            Text(message.error!, style: const TextStyle(color: AppColors.danger))
          else
            SelectableText(
              message.content +
                  (message.isStreaming ? ' ▌' : ''),
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
            ),
        ],
      ),
    );
  }
}

class _ThinkingHint extends StatelessWidget {
  const _ThinkingHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          const Icon(Icons.psychology_outlined,
              size: 14, color: AppColors.accentPurple),
          const SizedBox(width: 4),
          Text('Thinking…',
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: AppColors.textSecondaryDark)),
        ],
      ),
    );
  }
}

/// মডেল পিকার চিপ: প্রোভাইডার/মডেল বাছাই (mid-chat switch)।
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

/// ছোট লোগো (চ্যাট খালি অবস্থায়)।
class SeekHunterLogoInline extends StatelessWidget {
  const SeekHunterLogoInline({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.accentBlue, AppColors.accentPurple],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Icon(Icons.travel_explore, size: 32),
    );
  }
}
