import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../data/secure/secure_storage.dart';
import '../providers/providers_screen.dart';
import '../../widgets/seek_hunter_logo.dart';

/// সেটিংস: মূল অপশন এক স্ক্রিনে, বিরলগুলো "Advanced"-এ (কোলাপ্সড)।
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const routeName = '/settings';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final settings = ref.watch(settingsControllerProvider).value;
    final notifier = ref.read(settingsControllerProvider.notifier);
    final secure = ref.watch(secureStoreProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l.settingsTitle)),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(24),
            child: SeekHunterLogo(size: 40),
          ),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(l.settingsLanguage),
            subtitle: Text(_languageLabel(l, settings?.language ?? 'system')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _pickLanguage(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.dark_mode_outlined),
            title: Text(l.settingsTheme),
            subtitle: Text(_themeLabel(l, settings?.theme ?? 'dark')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _pickTheme(context, ref),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.fingerprint),
            title: Text(l.settingsAppLock),
            value: settings?.appLock ?? false,
            onChanged: (v) => notifier.setAppLock(v),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: Text(l.settingsProviders),
            subtitle: const Text('Add Gemini, Mistral, DeepSeek, Groq, custom…'),
            onTap: () =>
                Navigator.pushNamed(context, ProvidersScreen.routeName),
          ),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: Text(l.settingsData),
            subtitle: Text(l.comingSoon(10)),
            onTap: () {},
          ),
          const Divider(),
          Theme(
            data: Theme.of(context)
                .copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              leading: const Icon(Icons.tune),
              title: Text(l.settingsAdvanced),
              children: [
                ListTile(
                  title: Text(l.navLibrary),
                  subtitle: Text(l.comingSoon(6)),
                  onTap: () {},
                ),
                ListTile(
                  title: Text('SOUL / system prompt'),
                  subtitle: Text(l.comingSoon(4)),
                  onTap: () {},
                ),
                ListTile(
                  // গোপন তথ্য নিশ্চিত করার সহজ টেস্ট: কোনো কী সেভ আছে কি না।
                  title: Text('Secure storage test'),
                  subtitle: const Text(
                      'Writes a temp secret, checks it, then deletes it'),
                  onTap: () => _testSecureStorage(context, secure),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _testSecureStorage(
      BuildContext context, SecureStore secure) async {
    final l = AppLocalizations.of(context)!;
    const testKey = 'self_test';
    const testValue = 'ok-123';
    try {
      await secure.writeSecret(testKey, testValue);
      final read = await secure.readSecret(testKey);
      await secure.deleteSecret(testKey);
      final gone = !(await secure.hasSecret(testKey));
      final ok = read == testValue && gone;
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'Secure storage: OK' : l.errorGeneric),
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.errorGeneric)));
    }
  }

  String _languageLabel(AppLocalizations l, String v) {
    switch (v) {
      case 'bn':
        return 'বাংলা';
      case 'en':
        return 'English';
      default:
        return l.settingsLanguageAuto;
    }
  }

  String _themeLabel(AppLocalizations l, String v) {
    switch (v) {
      case 'light':
        return l.themeLight;
      case 'system':
        return l.themeSystem;
      default:
        return l.themeDark;
    }
  }

  Future<void> _pickLanguage(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final current =
        ref.read(settingsControllerProvider).value?.language ?? 'system';
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l.settingsLanguage),
        children: [
          _dialogOption(context, 'system', l.settingsLanguageAuto, current),
          _dialogOption(context, 'bn', 'বাংলা', current),
          _dialogOption(context, 'en', 'English', current),
        ],
      ),
    );
    if (choice != null) {
      ref.read(settingsControllerProvider.notifier).setLanguage(choice);
    }
  }

  Future<void> _pickTheme(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final current =
        ref.read(settingsControllerProvider).value?.theme ?? 'dark';
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l.settingsTheme),
        children: [
          _dialogOption(context, 'dark', l.themeDark, current),
          _dialogOption(context, 'light', l.themeLight, current),
          _dialogOption(context, 'system', l.themeSystem, current),
        ],
      ),
    );
    if (choice != null) {
      ref.read(settingsControllerProvider.notifier).setTheme(choice);
    }
  }

  Widget _dialogOption(
      BuildContext context, String value, String label, String current) {
    return SimpleDialogOption(
      onPressed: () => Navigator.pop(context, value),
      child: Row(
        children: [
          Radio<String>(
            value: value,
            groupValue: current,
            onChanged: (_) => Navigator.pop(context, value),
          ),
          Text(label),
        ],
      ),
    );
  }
}
