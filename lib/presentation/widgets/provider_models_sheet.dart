import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../data/db/database.dart';
import '../../data/providers/provider_repository.dart';

/// কোনো প্রোভাইডারের লাইভ ফেচ করা চ্যাট-মডেলের তালিকা দেখানোর bottom sheet।
/// যেকোনো মডেলে ট্যাপ করলে সেটি ডিফল্ট হিসেবে সেট হয়ে যায়।
Future<void> showProviderModelsSheet(
  BuildContext context,
  WidgetRef ref,
  ProviderConfig provider,
) async {
  final repo = ref.read(providerRepositoryProvider);
  final repo0 = ref.read(providerRepositoryProvider);
  final currentDefault =
      await repo0.db.getSetting(AppConstants.settingDefaultModel);
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => _ProviderModelsSheet(
      provider: provider,
      repo: repo,
      currentDefault: currentDefault,
    ),
  );
}

class _ProviderModelsSheet extends StatefulWidget {
  const _ProviderModelsSheet({
    required this.provider,
    required this.repo,
    required this.currentDefault,
  });

  final ProviderConfig provider;
  final ProviderRepository repo;
  final String? currentDefault;

  @override
  State<_ProviderModelsSheet> createState() => _ProviderModelsSheetState();
}

class _ProviderModelsSheetState extends State<_ProviderModelsSheet> {
  List<String> _models = const [];
  String? _error;
  bool _loading = true;
  String? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.currentDefault;
    _load();
  }

  Future<void> _load() async {
    try {
      // প্রথমে সর্বশেষ সেভ করা তালিকা দেখাই, তারপর লাইভ রিফ্রেশ করি।
      final cached = await widget.repo.loadProviderModels(widget.provider.id);
      if (mounted && cached.isNotEmpty) {
        setState(() => _models = [
              for (final m in cached)
                if (ProviderRepository.pickBestChatModel([m]) != null) m.modelId,
            ]);
      }
      final loaded = await widget.repo.loadProvider(widget.provider.id);
      if (loaded == null) throw Exception('API key missing for this provider');
      final live =
          await widget.repo.fetchModels(widget.provider, loaded.apiKey);
      final chat = [
        for (final m in live)
          if (ProviderRepository.pickBestChatModel([m],
                  providerHint:
                      '${widget.provider.name} ${widget.provider.baseUrl}') !=
              null)
            m.modelId,
      ];
      if (!mounted) return;
      setState(() {
        _models = chat.isNotEmpty ? chat : [for (final m in live) m.modelId];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (context, scrollController) => Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.provider.name,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    '${_models.length} models',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (_loading)
              const Expanded(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && _models.isEmpty)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      '❌ $_error',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: _models.length,
                  itemBuilder: (context, i) {
                    final id = _models[i];
                    final active = id == _selected;
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        active
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        size: 20,
                        color: active
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outline,
                      ),
                      title: Text(id, style: theme.textTheme.bodyMedium),
                      trailing: active
                          ? Text('default',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.primary,
                              ))
                          : null,
                      onTap: () async {
                        await widget.repo.db
                            .setSetting(AppConstants.settingDefaultModel, id);
                        if (!context.mounted) return;
                        setState(() => _selected = id);
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content:
                              Text('✅ Default model: $id'),
                        ));
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
