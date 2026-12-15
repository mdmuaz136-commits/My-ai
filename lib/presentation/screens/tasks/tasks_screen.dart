import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';

/// টাস্ক স্ক্রিনের M1 কাঠামো (শিডিউল রানার আসবে M8-এ)।
class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  static const routeName = '/tasks';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l.navTasks)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.schedule_outlined,
                size: 48, color: AppColors.textSecondaryDark),
            const SizedBox(height: 12),
            Text(
              l.tasksEmpty,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppColors.textSecondaryDark,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
