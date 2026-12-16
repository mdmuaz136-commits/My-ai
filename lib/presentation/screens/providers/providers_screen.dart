import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/db/database.dart';
import '../../../data/providers/provider_repository.dart';
import '../../widgets/provider_models_sheet.dart';

/// প্রোভাইডার ম্যানেজমেন্ট স্ক্রিন — একদম সহজ ২-ফিল্ড Add Provider:
/// শুধু Base URL আর API Key; নাম/format/মডেল সব স্বয়ংক্রিয়।
class ProvidersScreen extends ConsumerWidget {
  const ProvidersScreen({super.key});

  static const routeName = '/providers';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providers = ref.watch(providerListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('AI providers')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddDialog(context, ref),
        child: const Icon(Icons.add),
      ),
      body: providers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) => ListView(
          children: [
            for (final p in list)
              ListTile(
                leading: const Icon(Icons.cloud_outlined),
                title: Text(p.name),
                subtitle: Text('${p.apiFormat} · ${p.baseUrl}'),
                onTap: () => showProviderModelsSheet(context, ref, p),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await ref.read(providerRepositoryProvider).deleteProvider(p.id);
                    ref.invalidate(providerListProvider);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddDialog(BuildContext context, WidgetRef ref) async {
    final baseUrl = TextEditingController(text: 'https://api.mistral.ai/v1');
    final apiKey = TextEditingController();
    String? selectedPreset = 'Mistral';

    await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Add provider'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in _presets.entries)
                      ChoiceChip(
                        label: Text(preset.key),
                        selected: selectedPreset == preset.key,
                        onSelected: (_) => setState(() {
                          selectedPreset = preset.key;
                          if (preset.value != null) {
                            baseUrl.text = preset.value!;
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: baseUrl,
                  onChanged: (_) => setState(() => selectedPreset = null),
                  decoration: const InputDecoration(
                    labelText: 'Base URL',
                    hintText: 'https://api.mistral.ai/v1',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: apiKey,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'API key (stored encrypted)',
                  ),
                ),
                const SizedBox(height: 4),
                const _AdvancedFields(),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: () => _saveAndTest(context, ref, setState,
                  baseUrl: baseUrl.text.trim(),
                  apiKey: apiKey.text.trim(),
                  selectedPreset: selectedPreset),
              child: const Text('Save & test'),
            ),
          ],
        ),
      ),
    );
    ref.invalidate(providerListProvider);
  }

  Future<void> _saveAndTest(
    BuildContext context,
    WidgetRef ref,
    StateSetter setState, {
    required String baseUrl,
    required String apiKey,
    String? selectedPreset,
  }) async {
    if (baseUrl.isEmpty || apiKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Base URL ও API key — দুটোই দরকার।')));
      return;
    }
    final advanced = _AdvancedFields.of(context);
    final repo = ref.read(providerRepositoryProvider);

    final apiFormat =
        (advanced?.formatOverride.isNotEmpty ?? false) && advanced!.formatOverride != 'auto'
            ? advanced.formatOverride
            : detectApiFormat(baseUrl);
    final name = (advanced?.nameOverride.text.trim().isNotEmpty ?? false)
        ? advanced!.nameOverride.text.trim()
        : deriveProviderName(baseUrl);

    try {
      final id = await repo.addProvider(
        name: name,
        baseUrl: baseUrl,
        apiKey: apiKey,
        apiFormat: apiFormat,
      );
      final row = ProviderConfig(
        id: id,
        name: name,
        baseUrl: baseUrl,
        apiFormat: apiFormat,
        apiKeyRef: null,
        enabled: true,
        createdAt: DateTime.now(),
      );

      final result = await repo.testConnection(
          row, apiKey, advanced?.modelOverride.text.trim() ?? '');

      // /models 404 (কাস্টম প্রক্সি) হলেও ম্যানুয়াল মডেল দিয়ে সেভ থাকবে —
      // তাই ব্যর্থ হলে প্রোভাইডারটা মুছে ফেলি যাতে ভুল entry না থাকে।
      if (!result.ok) await repo.deleteProvider(id);
      ref.invalidate(providerListProvider);
      if (!context.mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(result.ok
            ? '✅ $name connected'
                ' · ${result.models.length} models'
                '${result.modelId != null ? ' · default: ${result.modelId}' : ''}'
                '${result.notice != null ? '\nℹ️ ${result.notice}' : ''}'
            : '❌ $name — ${result.error ?? 'connection failed'}'),
      ));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('❌ Save failed: $e')));
    }
  }

  static const Map<String, String?> _presets = {
    'Gemini': 'https://generativelanguage.googleapis.com/v1beta',
    'Claude (Anthropic)': 'https://api.anthropic.com/v1',
    'Mistral': 'https://api.mistral.ai/v1',
    'DeepSeek': 'https://api.deepseek.com/v1',
    'OpenRouter': 'https://openrouter.ai/api/v1',
    'Groq': 'https://api.groq.com/openai/v1',
    'Custom': null,
  };
}

/// সংকুচিত Advanced (optional) অংশ — শুরুতে বন্ধ, দরকার হলে খোলা যায়।
class _AdvancedFields extends StatefulWidget {
  const _AdvancedFields();

  static _AdvancedFieldsState? of(BuildContext context) =>
      context.findAncestorStateOfType<_AdvancedFieldsState>();

  @override
  State<_AdvancedFields> createState() => _AdvancedFieldsState();
}

class _AdvancedFieldsState extends State<_AdvancedFields> {
  final nameOverride = TextEditingController();
  final modelOverride = TextEditingController();
  String formatOverride = 'auto';

  @override
  void dispose() {
    nameOverride.dispose();
    modelOverride.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      title: const Text('Advanced (optional)',
          style: TextStyle(fontSize: 14)),
      children: [
        TextField(
          controller: nameOverride,
          decoration: const InputDecoration(
              labelText: 'Display name (auto from URL if empty)'),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: formatOverride,
          decoration:
              const InputDecoration(labelText: 'API format (auto detected)'),
          items: const [
            DropdownMenuItem(value: 'auto', child: Text('Auto (from URL)')),
            DropdownMenuItem(value: 'openai', child: Text('OpenAI-compatible')),
            DropdownMenuItem(value: 'gemini', child: Text('Gemini')),
            DropdownMenuItem(value: 'anthropic', child: Text('Anthropic')),
          ],
          onChanged: (v) => setState(() => formatOverride = v ?? 'auto'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: modelOverride,
          decoration: const InputDecoration(
              labelText:
                  'Manual model ID (auto from /models if empty)'),
        ),
      ],
    );
  }
}
