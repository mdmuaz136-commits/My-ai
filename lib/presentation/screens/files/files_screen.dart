import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';

/// Files ট্যাবের M1 কাঠামো।
/// পূর্ণ ফাইল ব্রাউজার/এডিটর আসবে M5-এ (Projects & sandbox)।
class FilesScreen extends StatelessWidget {
  const FilesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.folder_open_outlined,
              size: 48, color: AppColors.textSecondaryDark),
          const SizedBox(height: 12),
          Text(
            l.comingSoon(5),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: AppColors.textSecondaryDark,
                ),
          ),
        ],
      ),
    );
  }
}
