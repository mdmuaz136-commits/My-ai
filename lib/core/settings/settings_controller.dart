import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../data/db/database.dart';

/// অ্যাপ-জুড়ে সেটিংস (ভাষা, থিম, অনবোর্ডিং, অ্যাপ লক)।
/// Drift-এর settings টেবিলে থাকে, চালু হলে ডিস্ক থেকে পড়ে নেয়।
class AppSettings {
  AppSettings({
    this.language = 'system',
    this.theme = 'dark',
    this.onboarded = false,
    this.appLock = false,
  });

  final String language; // 'bn' | 'en' | 'system'
  final String theme; // 'dark' | 'light' | 'system'
  final bool onboarded;
  final bool appLock;

  AppSettings copyWith({
    String? language,
    String? theme,
    bool? onboarded,
    bool? appLock,
  }) {
    return AppSettings(
      language: language ?? this.language,
      theme: theme ?? this.theme,
      onboarded: onboarded ?? this.onboarded,
      appLock: appLock ?? this.appLock,
    );
  }
}

class SettingsController extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    final db = ref.watch(appDatabaseProvider);
    final lang = await db.getSetting(AppConstants.settingLanguage);
    final theme = await db.getSetting(AppConstants.settingTheme);
    final onboarded = await db.getSetting(AppConstants.settingOnboarded);
    final lock = await db.getSetting(AppConstants.settingAppLock);

    return AppSettings(
      language: lang ?? 'system',
      theme: theme ?? 'dark',
      onboarded: onboarded == 'true',
      appLock: lock == 'true',
    );
  }

  Future<void> setLanguage(String value) => _save(AppConstants.settingLanguage,
      value, (s) => s.copyWith(language: value));

  Future<void> setTheme(String value) =>
      _save(AppConstants.settingTheme, value, (s) => s.copyWith(theme: value));

  Future<void> setOnboarded() => _save(
      AppConstants.settingOnboarded, 'true', (s) => s.copyWith(onboarded: true));

  Future<void> setAppLock(bool enabled) => _save(AppConstants.settingAppLock,
      enabled ? 'true' : 'false', (s) => s.copyWith(appLock: enabled));

  Future<void> _save(
    String key,
    String value,
    AppSettings Function(AppSettings) update,
  ) async {
    final db = ref.read(appDatabaseProvider);
    await db.setSetting(key, value);
    final current = state.value;
    if (current != null) {
      state = AsyncData(update(current));
    }
  }
}

final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, AppSettings>(
        SettingsController.new);

/// থিম সেটিং-কে Flutter-এর ThemeMode-এ রূপ দেয়।
ThemeMode themeModeFrom(String theme) {
  switch (theme) {
    case 'light':
      return ThemeMode.light;
    case 'system':
      return ThemeMode.system;
    default:
      return ThemeMode.dark;
  }
}
