import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/settings/settings_controller.dart';
import '../l10n/app_localizations.dart';
import 'theme/app_theme.dart';
import '../presentation/screens/gate/gate_screen.dart';
import '../presentation/screens/library/library_screen.dart';
import '../presentation/screens/providers/providers_screen.dart';
import '../presentation/screens/settings/settings_screen.dart';
import '../presentation/screens/tasks/tasks_screen.dart';

/// অ্যাপের মূল widget: থিম, ভাষা ও রাউটিং এখান থেকে নিয়ন্ত্রিত হয়।
/// রাউটিং ইচ্ছাকৃতভাবে সহজ রাখা হয়েছে: গেট স্ক্রিন ঠিক করে কী দেখাবে
/// (লক / অনবোর্ডিং / হোম), বাকি স্ক্রিনগুলো নাম ধরে push হয়।
class SeekHunterApp extends ConsumerWidget {
  const SeekHunterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider).value ??
        AppSettings();

    return MaterialApp(
      title: 'Seek Hunter',
      debugShowCheckedModeBanner: false,
      themeMode: themeModeFrom(settings.theme),
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      locale: localeFrom(settings.language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const GateScreen(),
      routes: {
        SettingsScreen.routeName: (_) => const SettingsScreen(),
        TasksScreen.routeName: (_) => const TasksScreen(),
        LibraryScreen.routeName: (_) => const LibraryScreen(),
        ProvidersScreen.routeName: (_) => const ProvidersScreen(),
      },
    );
  }
}

/// 'bn' | 'en' | 'system' → Locale (system হলে null, ফোনের ভাষা ফলো করে)।
Locale? localeFrom(String language) {
  switch (language) {
    case 'bn':
      return const Locale('bn');
    case 'en':
      return const Locale('en');
    default:
      return null;
  }
}
