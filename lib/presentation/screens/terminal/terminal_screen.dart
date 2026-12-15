import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';

/// Terminal ট্যাবের M1 কাঠামো।
/// ইন-ফোন স্যান্ডবক্স (proot) আসবে M5-এ।
class TerminalScreen extends StatelessWidget {
  const TerminalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.terminal_outlined,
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
