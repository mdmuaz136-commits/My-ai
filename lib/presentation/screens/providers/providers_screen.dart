import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/db/database.dart';
import '../../../data/providers/provider_repository.dart';

/// প্রোভাইডার ম্যানেজমেন্ট স্ক্রিন: যত খুশি প্রোভাইডার যোগ (কোনো সীমা নেই)।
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
    final name = TextEditingController();
    final baseUrl = TextEditingController(text: 'https://api.mistral.ai');
    final apiKey = TextEditingController();
    final modelId = TextEditingController();
    String format = 'openai';

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Add provider'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(
                      labelText: 'Display name (e.g. My Mistral)'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: format,
                  decoration: const InputDecoration(labelText: 'API format'),
                  items: const [
                    DropdownMenuItem(
                        value: 'openai', child: Text('OpenAI-compatible')),
                    DropdownMenuItem(value: 'gemini', child: Text('Gemini')),
                  ],
                  onChanged: (v) => setState(() => format = v ?? 'openai'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: baseUrl,
                  decoration: const InputDecoration(
                      labelText: 'Base URL', hintText: 'https://…'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: apiKey,
                  obscureText: true,
                  decoration:
                      const InputDecoration(labelText: 'API key (stored encrypted)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: modelId,
                  decoration: const InputDecoration(
                      labelText: 'Default model id (e.g. mistral-small-latest)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final repo = ref.read(providerRepositoryProvider);
                final id = await repo.addProvider(
                  name: name.text.trim(),
                  baseUrl: baseUrl.text.trim(),
                  apiKey: apiKey.text.trim(),
                  apiFormat: format,
                );
                if (!context.mounted) return;
                Navigator.pop(context);
                final msg = await repo.testConnection(
                  ProviderConfig(
                    id: id,
                    name: name.text.trim(),
                    baseUrl: baseUrl.text.trim(),
                    apiFormat: format,
                    apiKeyRef: null,
                    enabled: true,
                    createdAt: DateTime.now(),
                  ),
                  apiKey.text.trim(),
                  modelId.text.trim(),
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(
                      msg == null ? '✅ Connection OK' : '❌ Connection failed: $msg'),
                ));
              },
              child: const Text('Save & test'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
    if (saved != null) ref.invalidate(providerListProvider);
    ref.invalidate(providerListProvider);
  }
}
