import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/settings/settings_controller.dart';
import '../../widgets/phone_permissions_panel.dart';
import '../../widgets/seek_hunter_logo.dart';

/// চার ধাপের অনবোর্ডিং:
/// (১) ভাষা (২) প্রথম প্রোভাইডার (৩) ফোন পারমিশন (৪) অ্যাপ লক + স্যাম্পল প্রম্পট।
/// ধাপ ২ ও ৩ এখন তথ্য-স্ক্রিন — আসল কাজ M2 (প্রোভাইডার) ও M7 (পারমিশন)-এ।
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;
  bool _lockChoice = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final settings = ref.read(settingsControllerProvider.notifier);
    await settings.setAppLock(_lockChoice);
    await settings.setOnboarded();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final isLast = _page == 3;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  _languagePage(l),
                  _infoPage(
                    icon: Icons.cloud_outlined,
                    title: l.onboardingProviderTitle,
                    body: l.onboardingProviderBody,
                  ),
                  _permissionsPage(l),
                  _securityPage(l),
                ],
              ),
            ),
            _buildFooter(context, l, isLast),
          ],
        ),
      ),
    );
  }

  Widget _languagePage(AppLocalizations l) {
    final ref = this.ref;
    final settings = ref.watch(settingsControllerProvider).value;
    final current = settings?.language ?? 'system';

    return _pageScaffold(
      icon: Icons.translate,
      title: l.onboardingLanguageTitle,
      body: l.onboardingLanguageBody,
      child: Column(
        children: [
          _langTile(l, 'system', l.settingsLanguageAuto, current),
          _langTile(l, 'bn', 'বাংলা', current),
          _langTile(l, 'en', 'English', current),
        ],
      ),
    );
  }

  Widget _langTile(
      AppLocalizations l, String value, String label, String current) {
    return RadioListTile<String>(
      value: value,
      groupValue: current,
      title: Text(label),
      onChanged: (v) {
        if (v != null) {
          ref.read(settingsControllerProvider.notifier).setLanguage(v);
        }
      },
    );
  }

  Widget _securityPage(AppLocalizations l) {
    return _pageScaffold(
      icon: Icons.fingerprint,
      title: l.onboardingSecurityTitle,
      body: l.onboardingSecurityBody,
      child: SwitchListTile(
        title: Text(l.settingsAppLock),
        value: _lockChoice,
        onChanged: (v) => setState(() => _lockChoice = v),
      ),
    );
  }

  Widget _infoPage({
    required IconData icon,
    required String title,
    required String body,
  }) {
    return _pageScaffold(icon: icon, title: title, body: body);
  }

  /// ধাপ ৩: আসল ফোন পারমিশন — লাইভ Granted/Not granted ব্যাজ সহ।
  Widget _permissionsPage(AppLocalizations l) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          const SizedBox(height: 8),
          const SeekHunterLogo(size: 48),
          const SizedBox(height: 16),
          const Icon(Icons.lock_outline, size: 36, color: AppColors.accentPurple),
          const SizedBox(height: 12),
          Text(
            l.onboardingPermissionsTitle,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              l.onboardingPermissionsBody,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondaryDark,
                  ),
            ),
          ),
          const SizedBox(height: 8),
          const PhonePermissionsPanel(),
        ],
      ),
    );
  }

  Widget _pageScaffold({
    required IconData icon,
    required String title,
    required String body,
    Widget? child,
  }) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SeekHunterLogo(size: 56),
          const SizedBox(height: 24),
          Icon(icon, size: 40, color: AppColors.accentPurple),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondaryDark,
                ),
          ),
          if (child != null) ...[
            const SizedBox(height: 16),
            child,
          ],
        ],
      ),
    );
  }

  Widget _buildFooter(BuildContext context, AppLocalizations l, bool isLast) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: i == _page ? 20 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == _page
                        ? AppColors.accentBlue
                        : AppColors.textSecondaryDark.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (_page > 0)
                TextButton(
                  onPressed: () {
                    _controller.previousPage(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                    );
                  },
                  child: Text(l.onboardingSkip),
                ),
              const Spacer(),
              FilledButton(
                onPressed: isLast
                    ? _finish
                    : () {
                        _controller.nextPage(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                        );
                      },
                child: Text(isLast ? l.onboardingDone : l.onboardingNext),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
