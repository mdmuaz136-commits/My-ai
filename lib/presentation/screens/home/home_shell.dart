import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../domain/agent/permission_gate.dart' show AutonomyMode;
import '../../../domain/chat/chat_controller.dart';
import '../../../domain/models/models.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/db/database.dart';
import '../../../data/providers/provider_repository.dart';
import '../chat/chat_screen.dart';
import '../drawer/app_drawer.dart';
import '../files/files_screen.dart';
import '../library/library_screen.dart';

/// Claude Android-স্টাইল মূল শেল: মিনিমাল টপ বার (menu + model/mode pill +
/// new chat), নিচে ৩টি আইকন-অনলি ট্যাব (Chat, Files, Library)।
/// Terminal সরাসরি নেই — proot sandbox নীরবে ব্যবহার হয়; ম্যানুয়াল অ্যাক্সেস
/// Left Drawer / Settings → Advanced-এ।
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      drawer: const AppDrawer(),
      // বাঁ কিনারা থেকে ডানে সোয়াইপ করলেই Drawer খুলবে (Claude-স্টাইল)।
      drawerEnableOpenDragGesture: true,
      drawerEdgeDragWidth: 72,
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () {
              HapticFeedback.lightImpact();
              Scaffold.of(context).openDrawer();
            },
            tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
          ),
        ),
        title: const SizedBox.shrink(),
        actions: [
          const Padding(
            padding: EdgeInsets.only(right: 4),
            child: Center(child: _ModelModePill()),
          ),
          IconButton(
            tooltip: l.navNewChat,
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: () =>
                ref.read(chatControllerProvider.notifier).startNewChat(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: const [
          ChatScreen(),
          FilesScreen(),
          LibraryScreen(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: cs.surface,
            border: Border(
                top: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5))),
          ),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _BottomTab(
                icon: Icons.chat_bubble_outline,
                selected: _tab == 0,
                tooltip: l.tabChat,
                onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _tab = 0);
              },
              ),
              _BottomTab(
                icon: Icons.folder_outlined,
                selected: _tab == 1,
                tooltip: l.tabFiles,
                onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _tab = 1);
              },
              ),
              _BottomTab(
                icon: Icons.auto_awesome_outlined,
                selected: _tab == 2,
                tooltip: l.navLibrary,
                onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _tab = 2);
              },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Claude-স্টাইল নিচের আইকন স্ট্রিপ — নির্বাচিত ট্যাবে নরম পিল ব্যাকগ্রাউন্ড।
class _BottomTab extends StatelessWidget {
  const _BottomTab({
    required this.icon,
    required this.selected,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final bool selected;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? cs.primary.withValues(alpha: 0.12) : null,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Icon(
            icon,
            size: 22,
            color: selected ? cs.primary : cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// টপ বারের "Gemini 2.5 • Smart ▾" পিল — ট্যাপে মডেল ও autonomy বাছাই।
class _ModelModePill extends ConsumerWidget {
  const _ModelModePill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final chat = ref.watch(chatControllerProvider).value ?? const ChatState();
    final autonomyLabel = switch (chat.autonomy) {
      AutonomyMode.askEverything => l.autonomyAskEverything,
      AutonomyMode.smart => l.autonomySmart,
      AutonomyMode.fullAuto => l.autonomyFullAuto,
    };
    final modelLabel = chat.modelRef?.modelId ?? 'model';
    final cs = Theme.of(context).colorScheme;

    return ActionChip(
      visualDensity: VisualDensity.compact,
      avatar: Icon(
        chat.autonomy == AutonomyMode.fullAuto ? Icons.bolt : Icons.psychology_alt_outlined,
        size: 15,
        color: chat.autonomy == AutonomyMode.fullAuto
            ? AppColors.danger
            : cs.primary,
      ),
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 170),
        child: Text(
          '$modelLabel • $autonomyLabel',
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(fontSize: 12, color: cs.onSurface),
        ),
      ),
      onPressed: () => _openPickerSheet(context, ref),
    );
  }

  Future<void> _openPickerSheet(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final chat = ref.read(chatControllerProvider).value ?? const ChatState();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text('Autonomy mode',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            for (final mode in AutonomyMode.values)
              ListTile(
                dense: true,
                leading: Icon(
                  mode == AutonomyMode.fullAuto
                      ? Icons.bolt
                      : mode == AutonomyMode.smart
                          ? Icons.psychology_alt_outlined
                          : Icons.help_outline,
                  size: 20,
                ),
                title: Text(switch (mode) {
                  AutonomyMode.askEverything => l.autonomyAskEverything,
                  AutonomyMode.smart => l.autonomySmart,
                  AutonomyMode.fullAuto => l.autonomyFullAuto,
                }),
                trailing: chat.autonomy == mode
                    ? const Icon(Icons.check, size: 18)
                    : null,
                onTap: () {
                  ref.read(chatControllerProvider.notifier).setAutonomy(mode);
                  Navigator.pop(context);
                },
              ),
            const Divider(),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text('Model',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            FutureBuilder<List<ProviderConfig>>(
              future: ref.read(providerListProvider.future),
              builder: (context, snap) {
                final providers = snap.data ?? const <ProviderConfig>[];
                if (providers.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                        'No providers yet. Add one from Settings → AI providers.'),
                  );
                }
                return Column(
                  children: [
                    for (final p in providers)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.cloud_outlined, size: 20),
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
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
