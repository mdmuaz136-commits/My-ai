import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../core/constants.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../data/db/database.dart';
import '../../../data/secure/secure_storage.dart';
import '../providers/providers_screen.dart';
import '../terminal/terminal_screen.dart';
import '../../widgets/phone_permissions_panel.dart';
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
          const PhonePermissionsPanel(),
          SwitchListTile(
            secondary: const Icon(Icons.image_outlined),
            title: const Text('Free image fallback (Pollinations)'),
            subtitle: const Text(
                'Generate images without an API key when no paid image backend is available'),
            value: settings?.imageFreeFallback ?? true,
            onChanged: (v) => notifier.setImageFreeFallback(v),
          ),
          const _UsageSection(),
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
                  title: const Text('Terminal'),
                  subtitle: const Text(
                      'Manual access to the built-in proot Linux sandbox'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => const TerminalScreen()),
                  ),
                ),
                ListTile(
                  title: const Text('SOUL / system prompt'),
                  subtitle: Text(l.settingsSoulSub),
                  onTap: () => _editSoulPrompt(context, ref),
                ),
                ListTile(
                  // গোপন তথ্য নিশ্চিত করার সহজ টেস্ট: কোনো কী সেভ আছে কি না।
                  title: const Text('Secure storage test'),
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

  /// M10: Advanced — SOUL প্রম্পট সম্পাদনা (Settings টেবিলে সেভ)।
  Future<void> _editSoulPrompt(BuildContext context, WidgetRef ref) async {
    final db = ref.read(appDatabaseProvider);
    final current =
        await db.getSetting(AppConstants.settingSoulPrompt) ?? '';
    final ctrl = TextEditingController(text: current);
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('SOUL / system prompt'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: ctrl,
            maxLines: 14,
            decoration: InputDecoration(
              hintText: AppLocalizations.of(dCtx)!.settingsSoulHint,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text(AppLocalizations.of(dCtx)!.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(AppLocalizations.of(dCtx)!.commonSave),
          ),
        ],
      ),
    );
    if (ok == true) {
      await db.setSetting(AppConstants.settingSoulPrompt, ctrl.text.trim());
    }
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

/// Token & cost usage — UsageLogs টেবিল থেকে মোট টোকেন, খরচ ও
/// প্রতি-মডেল ভাগ দেখায় (M3: token/cost tracking)।
class _UsageSection extends ConsumerWidget {
  const _UsageSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(appDatabaseProvider);
    return ExpansionTile(
      leading: const Icon(Icons.query_stats_outlined),
      title: const Text('Token & cost usage'),
      subtitle: const Text('Total tokens and estimated cost so far'),
      children: [
        FutureBuilder<List<UsageLog>>(
          future: db.select(db.usageLogs).get(),
          builder: (context, snap) {
            final rows = snap.data ?? const <UsageLog>[];
            if (rows.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Text('No usage recorded yet.'),
              );
            }
            final tokensIn =
                rows.fold<int>(0, (n, r) => n + r.tokensIn);
            final tokensOut =
                rows.fold<int>(0, (n, r) => n + r.tokensOut);
            final cost = rows.fold<double>(0, (n, r) => n + r.costUsd);
            final byModel = <String, int>{};
            for (final r in rows) {
              byModel[r.modelRef] =
                  (byModel[r.modelRef] ?? 0) + r.tokensIn + r.tokensOut;
            }
            final top = byModel.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.swap_vert, size: 18),
                  title: const Text('Tokens in / out'),
                  trailing: Text('$tokensIn / $tokensOut'),
                ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.payments_outlined, size: 18),
                  title: const Text('Estimated cost'),
                  trailing: Text('\$${cost.toStringAsFixed(4)}'),
                ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.chat_outlined, size: 18),
                  title: const Text('Requests'),
                  trailing: Text('${rows.length}'),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text('Top models by tokens',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                for (final e in top.take(5))
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.memory, size: 18),
                    title: Text(e.key,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Text('${e.value} tokens'),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
