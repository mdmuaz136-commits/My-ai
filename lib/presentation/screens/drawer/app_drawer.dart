import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/db/database.dart';
import '../library/library_screen.dart';
import '../settings/settings_screen.dart';
import '../tasks/tasks_screen.dart';

/// বাম স্লাইড ড্রয়ার: নতুন চ্যাট, হিস্টোরি, টাস্ক, লাইব্রেরি, সেটিংস।
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final db = ref.watch(appDatabaseProvider);

    return Drawer(
      backgroundColor: AppColors.darkSurface,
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
                      color: AppColors.accentBlue,
                    ),
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.add, color: AppColors.accentBlue),
              title: Text(l.navNewChat),
              onTap: () {
                // M2-তে এখানে নতুন চ্যাট তৈরি হবে (provider সেট হওয়ার পর)।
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
            ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: Text(l.navSettings),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, SettingsScreen.routeName);
              },
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                l.navHistory,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.textSecondaryDark,
                    ),
              ),
            ),
            // চ্যাট হিস্টোরি (M2-তে চ্যাট খোলা কাজ করবে; এখন তালিকা দেখা যায়)।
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
                            color: AppColors.textSecondaryDark,
                          ),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final chat in chats.take(20))
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.chat_bubble_outline,
                            size: 18),
                        title: Text(
                          chat.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () {
                          // M2: এই চ্যাট খুলবে।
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
