import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/logger.dart';
import '../../widgets/seek_hunter_logo.dart';

/// অ্যাপ লক স্ক্রিন: ফিঙ্গারপ্রিন্ট / ডিভাইস পিন দিয়ে আনলক।
/// এখানে কোনো গোপন তথ্য দেখানো হয় না।
final appUnlockedProvider = StateProvider<bool>((ref) => false);

class AppLockScreen extends ConsumerStatefulWidget {
  const AppLockScreen({super.key});

  @override
  ConsumerState<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends ConsumerState<AppLockScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _unlock() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = LocalAuthentication();
      final ok = await auth.authenticate(
        localizedReason:
            AppLocalizations.of(context)!.lockSubtitle,
      );
      if (ok) {
        ref.read(appUnlockedProvider.notifier).state = true;
      } else {
        setState(() => _error = AppLocalizations.of(context)!.unlockFailed);
      }
    } catch (e) {
      AppLog.e('app-lock', e);
      if (mounted) {
        setState(() => _error = AppLocalizations.of(context)!.unlockFailed);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SeekHunterLogo(size: 64),
              const SizedBox(height: 24),
              Text(
                l.lockTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                l.lockSubtitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondaryDark,
                    ),
              ),
              const SizedBox(height: 32),
              if (_error != null) ...[
                Text(_error!,
                    style: const TextStyle(color: AppColors.danger)),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                onPressed: _busy ? null : _unlock,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.fingerprint),
                label: Text(l.lockUnlock),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
