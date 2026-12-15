import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../domain/agent/permission_gate.dart' show AutonomyMode;
import '../../../domain/chat/chat_controller.dart';
import '../../../l10n/app_localizations.dart';
import '../chat/chat_screen.dart';
import '../drawer/app_drawer.dart';
import '../files/files_screen.dart';
import '../terminal/terminal_screen.dart';

/// মূল হোম: বাম ড্রয়ার + উপরে Chat | Files | Terminal ট্যাব।
/// কোনো বটম নেভিগেশন নেই — পুরো স্ক্রিন কাজের জায়গা।
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final autonomy =
        ref.watch(chatControllerProvider).value?.autonomy ?? AutonomyMode.smart;
    final autonomyLabel = switch (autonomy) {
      AutonomyMode.askEverything => l.autonomyAskEverything,
      AutonomyMode.smart => l.autonomySmart,
      AutonomyMode.fullAuto => l.autonomyFullAuto,
    };
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        drawer: const AppDrawer(),
        appBar: AppBar(
          leading: Builder(
            builder: (context) => IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () => Scaffold.of(context).openDrawer(),
              tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
            ),
          ),
          title: const Text('Seek Hunter'),
          actions: [
            // অটোনমি মোড চিপ — ট্যাপে Ask everything → Smart → Full auto।
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: ActionChip(
                  avatar: Icon(
                    autonomy == AutonomyMode.fullAuto
                        ? Icons.bolt
                        : Icons.psychology_alt_outlined,
                    size: 16,
                    color: autonomy == AutonomyMode.fullAuto
                        ? AppColors.danger
                        : AppColors.accentPurple,
                  ),
                  label: Text(autonomyLabel),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => ref
                      .read(chatControllerProvider.notifier)
                      .cycleAutonomy(),
                ),
              ),
            ),
          ],
          bottom: TabBar(
            labelColor: AppColors.accentBlue,
            indicatorColor: AppColors.accentBlue,
            dividerColor: Colors.transparent,
            tabs: [
              Tab(text: l.tabChat),
              Tab(text: l.tabFiles),
              Tab(text: l.tabTerminal),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            ChatScreen(),
            FilesScreen(),
            TerminalScreen(),
          ],
        ),
      ),
    );
  }
}
