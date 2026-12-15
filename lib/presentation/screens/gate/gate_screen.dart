import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_controller.dart';
import '../../../app/theme/app_colors.dart';
import '../home/home_shell.dart';
import '../lock/app_lock_screen.dart';
import '../onboarding/onboarding_screen.dart';

/// প্রথম স্ক্রিন: অ্যাপ লক → অনবোর্ডিং → হোম, এই তিন অবস্থার গেট।
/// রাউটারের বদলে এখানেই সিদ্ধান্ত হয়, তাই লজিক এক জায়গায় থাকে।
class GateScreen extends ConsumerWidget {
  const GateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider).value;
    if (settings == null) {
      // সেটিংস লোড হওয়া পর্যন্ত সংক্ষিপ্ত লোডিং।
      return const Scaffold(
        backgroundColor: AppColors.darkBackground,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (settings.appLock && !ref.watch(appUnlockedProvider)) {
      return const AppLockScreen();
    }
    if (!settings.onboarded) return const OnboardingScreen();
    return const HomeShell();
  }
}
