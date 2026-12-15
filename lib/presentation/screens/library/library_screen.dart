import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/db/database.dart';
import '../../../domain/mcp/mcp_client.dart';
import '../../../domain/memory/memory_manager.dart';
import '../../../domain/skills/skill_loader.dart';
import '../ondevice/ondevice_screen.dart';

/// লাইব্রেরি: Skills / Memory / MCP / On-device (§8–9, §6.3, §12)।
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  static const routeName = '/library';

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.navLibrary),
          bottom: const TabBar(
            labelColor: AppColors.accentBlue,
            indicatorColor: AppColors.accentBlue,
            dividerColor: Colors.transparent,
            tabs: [
              Tab(text: 'Skills'),
              Tab(text: 'Memory'),
              Tab(text: 'MCP'),
              Tab(text: 'On-device'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [_SkillsTab(), _MemoryTab(), _McpTab(), OnDeviceScreen()],
        ),
      ),
    );
  }
}

class _SkillsTab extends StatefulWidget {
  const _SkillsTab();

  @override
  State<_SkillsTab> createState() => _SkillsTabState();
}

class _SkillsTabState extends State<_SkillsTab> {
  late Future<List<SkillInfo>> _future;

  @override
  void initState() {
    super.initState();
    _future = SkillLoader().list();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<SkillInfo>>(
      future: _future,
      builder: (context, snap) {
        final skills = snap.data ?? [];
        return ListView(
          children: [
            for (final s in skills)
              ListTile(
                leading: const Icon(Icons.auto_awesome_outlined,
                    color: AppColors.accentPurple),
                title: Text(s.title),
                subtitle: Text(s.description),
                trailing: Switch(
                  value: s.enabled,
                  onChanged: (_) {},
                ),
                onTap: () => _showSkill(context, s),
              ),
          ],
        );
      },
    );
  }

  void _showSkill(BuildContext context, SkillInfo s) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.title),
        content: SingleChildScrollView(
          child: Text(s.instructions,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    );
  }
}

class _MemoryTab extends StatefulWidget {
  const _MemoryTab();

  @override
  State<_MemoryTab> createState() => _MemoryTabState();
}

class _MemoryTabState extends State<_MemoryTab> {
  late Future<List<dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = MemoryManager().files();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: _future,
      builder: (context, snap) {
        final files = snap.data ?? [];
        return ListView(
          children: [
            if (files.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                    'No memories yet. As you use Seek Hunter, preferences and '
                    'facts will be saved here (never secrets).'),
              ),
            for (final f in files)
              ListTile(
                leading: const Icon(Icons.psychology_outlined),
                title: Text((f.path as String).split('/').last),
                onTap: () => _viewFile(f.path as String),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await MemoryManager().delete((f.path as String).split('/').last);
                    _reload();
                  },
                ),
              ),
            ListTile(
              leading: const Icon(Icons.delete_sweep_outlined,
                  color: AppColors.danger),
              title: const Text('Clear all memory'),
              onTap: () async {
                await MemoryManager().clearAll();
                _reload();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _viewFile(String path) async {
    final content = await MemoryManager().read(path.split('/').last);
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(path.split('/').last),
        content: SingleChildScrollView(child: Text(content)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    );
  }
}

class _McpTab extends ConsumerStatefulWidget {
  const _McpTab();

  @override
  ConsumerState<_McpTab> createState() => _McpTabState();
}

class _McpTabState extends ConsumerState<_McpTab> {
  @override
  Widget build(BuildContext context) {
    final db = ref.watch(appDatabaseProvider);
    return ListView(
      children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
              'Connect remote MCP servers (Streamable HTTP). '
              'Their tools become available to the agent.'),
        ),
        ListTile(
          leading: const Icon(Icons.add_link),
          title: const Text('Add MCP server'),
          onTap: () => _addServer(context, db),
        ),
        FutureBuilder<List<McpServerConfig>>(
          future: McpRegistry(
            () => db.getSetting('mcp_servers'),
            (v) => db.setSetting('mcp_servers', v),
          ).list(),
          builder: (context, snap) {
            final servers = snap.data ?? [];
            return Column(
              children: [
                for (final s in servers)
                  ListTile(
                    leading: const Icon(Icons.hub_outlined),
                    title: Text(s.name),
                    subtitle: Text(s.url),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await McpRegistry(
                          () => db.getSetting('mcp_servers'),
                          (v) => db.setSetting('mcp_servers', v),
                        ).remove(s.name);
                        setState(() {});
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _addServer(BuildContext context, AppDatabase db) async {
    final name = TextEditingController();
    final url = TextEditingController();
    final auth = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add MCP server'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Name')),
            TextField(
                controller: url,
                decoration:
                    const InputDecoration(labelText: 'Endpoint URL (POST)')),
            TextField(
                controller: auth,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Auth header (optional)')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              await McpRegistry(
                () => db.getSetting('mcp_servers'),
                (v) => db.setSetting('mcp_servers', v),
              ).add(McpServerConfig(
                name: name.text.trim(),
                url: url.text.trim(),
                authHeader: auth.text.trim().isEmpty ? null : auth.text.trim(),
              ));
              if (!context.mounted) return;
              Navigator.pop(context);
              setState(() {});
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
