import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_controller.dart';
import '../../../domain/chat/chat_controller.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/db/database.dart';
import '../../../domain/projects/project_repository.dart';
import '../library/library_screen.dart';
import '../settings/settings_screen.dart';
import '../tasks/tasks_screen.dart';
import '../terminal/terminal_screen.dart';

/// বাম স্লাইড ড্রয়ার: নতুন চ্যাট, হিস্টোরি, টাস্ক, লাইব্রেরি,
/// Light/Dark থিম টগল, Terminal (advanced) ও সেটিংস।
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final db = ref.watch(appDatabaseProvider);
    final cs = Theme.of(context).colorScheme;
    final settings = ref.watch(settingsControllerProvider).value;
    final isDark = (settings?.theme ?? 'dark') != 'light';

    return Drawer(
      backgroundColor: cs.surface,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                'Seek Hunter',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.primary,
                    ),
              ),
            ),
            Divider(color: cs.outlineVariant),
            ListTile(
              leading: Icon(Icons.add, color: cs.primary),
              title: Text(l.navNewChat),
              onTap: () {
                ref.read(chatControllerProvider.notifier).startNewChat();
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.schedule_outlined),
              title: Text(l.navTasks),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, TasksScreen.routeName);
              },
            ),
            ListTile(
              leading: const Icon(Icons.auto_awesome_outlined),
              title: Text(l.navLibrary),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, LibraryScreen.routeName);
              },
            ),
            // Light/Dark — এক ট্যাপে উল্টে যায়।
            ListTile(
              leading: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
              title: Text(isDark ? l.themeLight : l.themeDark),
              subtitle: Text(isDark ? l.themeDark : l.themeLight),
              trailing: Switch(
                value: isDark,
                onChanged: (_) => ref
                    .read(settingsControllerProvider.notifier)
                    .setTheme(isDark ? 'light' : 'dark'),
              ),
              onTap: () => ref
                  .read(settingsControllerProvider.notifier)
                  .setTheme(isDark ? 'light' : 'dark'),
            ),
            ListTile(
              leading: const Icon(Icons.terminal_outlined),
              title: const Text('Terminal'),
              subtitle: const Text('Advanced — built-in proot sandbox'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => const TerminalScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: Text(l.navSettings),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, SettingsScreen.routeName);
              },
            ),
            Divider(color: cs.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                l.navHistory,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
              ),
            ),
            StreamBuilder<List<Chat>>(
              stream: db.watchRecentChats(),
              builder: (context, snapshot) {
                final chats = snapshot.data ?? const <Chat>[];
                if (chats.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      l.historyEmpty,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                    ),
                  );
                }
                return FutureBuilder<List<Project>>(
                  future: ProjectRepository(db).list(),
                  builder: (context, projSnap) {
                    final projects = projSnap.data ?? const <Project>[];
                    return _groupedHistory(
                      context,
                      ref,
                      chats: chats.take(30).toList(),
                      projects: projects,
                      cs: cs,
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// হিস্টরি প্রজেক্ট-ভিত্তিক গ্রুপ করে — pure ফাংশন, ইউনিট-টেস্টযোগ্য।
List<(String, List<Chat>)> groupChatsByProject(
  List<Project> projects,
  List<Chat> chats,
) {
  final out = <(String, List<Chat>)>[];
  final remaining = List<Chat>.from(chats);
  for (final proj in projects) {
    final inProject =
        remaining.where((c) => c.projectId == proj.id).toList();
    if (inProject.isNotEmpty) {
      out.add((proj.name, inProject));
      for (final c in inProject) {
        remaining.remove(c);
      }
    }
  }
  if (remaining.isNotEmpty) out.add(('Recent', remaining));
  return out;
}

Widget _groupedHistory(
  BuildContext context,
  WidgetRef ref, {
  required List<Chat> chats,
  required List<Project> projects,
  required ColorScheme cs,
}) {
  final groups = groupChatsByProject(projects, chats);
  return Column(
    children: [
      for (final (name, groupChats) in groups) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
          child: Row(
            children: [
              Icon(
                name == 'Recent'
                    ? Icons.history
                    : Icons.folder_outlined,
                size: 14,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
        ),
        for (final chat in groupChats.take(10))
          ListTile(
            dense: true,
            leading: const Icon(Icons.chat_bubble_outline, size: 18),
            title: Text(
              chat.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () {
              ref.read(chatControllerProvider.notifier).openChat(chat.id);
              Navigator.pop(context);
            },
          ),
      ],
    ],
  );
}
