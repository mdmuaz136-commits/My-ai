import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';

/// চ্যাট স্ক্রিনের M1 কাঠামো: খালি অবস্থায় লোগো + সাজেশন চিপ + ইনপুট বার।
/// স্ট্রিমিং মেসেজ আসবে M2-তে (প্রোভাইডার যোগ হওয়ার পর)।
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final suggestions = [
      l.suggestion1,
      l.suggestion2,
      l.suggestion3,
      l.suggestion4,
    ];

    return Column(
      children: [
        Expanded(
          child: Center(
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
                      for (final s in suggestions.take(4))
                        ActionChip(
                          label: Text(s),
                          onPressed: () {
                            // M2: এই প্রম্পট দিয়ে চ্যাট শুরু হবে।
                            _controller.text = s;
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        _buildInputBar(context, l),
      ],
    );
  }

  Widget _buildInputBar(BuildContext context, AppLocalizations l) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Row(
          children: [
            IconButton(
              tooltip: l.attachTooltip,
              onPressed: () => _showComingSoon(context, 3),
              icon: const Icon(Icons.add_circle_outline),
            ),
            Expanded(
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 5,
                decoration: InputDecoration(hintText: l.inputHint),
              ),
            ),
            IconButton(
              tooltip: l.voiceTooltip,
              onPressed: () => _showComingSoon(context, 3),
              icon: const Icon(Icons.mic_none_outlined),
            ),
            IconButton(
              tooltip: l.modelPickerTooltip,
              onPressed: () => _showComingSoon(context, 2),
              icon: const Icon(Icons.tune),
            ),
            const SizedBox(width: 4),
            // M2 পর্যন্ত পাঠানো বন্ধ — প্রোভাইডার নেই।
            FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.all(14),
                minimumSize: const Size(48, 48),
              ),
              onPressed: null,
              child: const Icon(Icons.send_outlined, size: 20),
            ),
          ],
        ),
      ),
    );
  }

  void _showComingSoon(BuildContext context, int milestone) {
    final l = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l.comingSoon(milestone))),
    );
  }
}
