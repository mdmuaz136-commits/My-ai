import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/native/native_bridge.dart';

/// "Phone Assistant Permissions" প্যানেল — Onboarding ও Settings দুই জায়গায়
/// ব্যবহৃত। প্রতিটি পারমিশনের লাইভ Granted / Not granted ব্যাজ + ট্যাপ করলে
/// আসল Android runtime popup; সাথে Notification Listener ও Accessibility
/// Service সেটিংসে যাওয়ার শর্টকাট।
class PhonePermissionsPanel extends ConsumerStatefulWidget {
  const PhonePermissionsPanel({super.key, this.compact = false});

  final bool compact;

  @override
  ConsumerState<PhonePermissionsPanel> createState() =>
      _PhonePermissionsPanelState();
}

class _PhonePermissionsPanelState extends ConsumerState<PhonePermissionsPanel> {
  Map<String, bool> _status = {};
  bool _loading = true;
  bool _requesting = false;

  static const _labels = {
    'CALL_PHONE': ('Calls', 'Make and manage phone calls'),
    'READ_CONTACTS': ('Contacts', 'Look up contact names & numbers'),
    'SEND_SMS': ('Send SMS', 'Send text messages'),
    'READ_SMS': ('Read SMS', 'Read received messages'),
    'READ_CALENDAR': ('Read calendar', 'See your events'),
    'WRITE_CALENDAR': ('Write calendar', 'Create events'),
    'RECORD_AUDIO': ('Microphone', 'Voice input'),
    'POST_NOTIFICATIONS': ('Notifications', 'Show notifications'),
  };

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final bridge = NativeBridge();
    Map<String, bool> status = {};
    try {
      status = await bridge.permissionsStatus();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _status = status;
        _loading = false;
      });
    }
  }

  Future<void> _requestAll() async {
    setState(() => _requesting = true);
    final bridge = NativeBridge();
    try {
      final missing = _status.entries
          .where((e) => !e.value)
          .map((e) => e.key)
          .toList();
      final after = await bridge.requestPermissions(missing);
      if (mounted) setState(() => _status = after);
    } catch (_) {
      await _refresh();
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const title = 'Phone Assistant Permissions';

    return Card(
      margin: EdgeInsets.symmetric(
          horizontal: widget.compact ? 0 : 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.phone_android, size: 18, color: cs.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(title,
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14)),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Refresh',
                  onPressed: _loading ? null : _refresh,
                  icon: const Icon(Icons.refresh, size: 18),
                ),
              ],
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              const SizedBox(height: 4),
              for (final entry in _labels.entries)
                _PermissionTile(
                  label: entry.value.$1,
                  hint: entry.value.$2,
                  granted: _status[entry.key] ?? false,
                  onTap: _requesting
                      ? null
                      : () async {
                          final bridge = NativeBridge();
                          final after =
                              await bridge.requestPermissions([entry.key]);
                          if (mounted) setState(() => _status = after);
                        },
                ),
              const Divider(height: 20),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.accessibility_new_outlined),
                title: const Text('Accessibility Service'),
                subtitle: const Text('Screen read & automation'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  HapticFeedback.lightImpact();
                  try {
                    await NativeBridge().openAccessibilitySettings();
                  } catch (_) {}
                },
              ),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.notifications_active_outlined),
                title: const Text('Notification Listener'),
                subtitle: const Text('Read & reply to notifications'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  HapticFeedback.lightImpact();
                  try {
                    await NativeBridge().openNotificationListenerSettings();
                  } catch (_) {}
                },
              ),
              const SizedBox(height: 4),
              FilledButton.tonal(
                onPressed:
                    _requesting || _status.values.every((g) => g)
                        ? null
                        : _requestAll,
                child: Text(_requesting
                    ? 'Asking…'
                    : 'Grant missing permissions'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.label,
    required this.hint,
    required this.granted,
    required this.onTap,
  });

  final String label;
  final String hint;
  final bool granted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: Icon(
        granted ? Icons.check_circle : Icons.radio_button_unchecked,
        color: granted ? Colors.green : cs.outline,
        size: 20,
      ),
      title: Text(label, style: const TextStyle(fontSize: 13.5)),
      subtitle: Text(hint,
          style: const TextStyle(fontSize: 11.5), maxLines: 1),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: granted
              ? Colors.green.withValues(alpha: 0.12)
              : cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: granted
                  ? Colors.green.withValues(alpha: 0.4)
                  : cs.outlineVariant),
        ),
        child: Text(
          granted ? 'Granted' : 'Not granted',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: granted ? Colors.green : cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
