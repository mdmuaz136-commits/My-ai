import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../chat/chat_screen.dart';
import '../drawer/app_drawer.dart';
import '../files/files_screen.dart';
import '../terminal/terminal_screen.dart';

/// মূল হোম: বাম ড্রয়ার + উপরে Chat | Files | Terminal ট্যাব।
/// কোনো বটম নেভিগেশন নেই — পুরো স্ক্রিন কাজের জায়গা।
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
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
            // অটোনমি মোড চিপ — আসল কার্যকরী সুইচ হবে M4-এ (Permission Gate)।
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Chip(
                  avatar: const Icon(
                    Icons.psychology_alt_outlined,
                    size: 16,
                    color: AppColors.accentPurple,
                  ),
                  label: Text(l.autonomySmart),
                  visualDensity: VisualDensity.compact,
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
