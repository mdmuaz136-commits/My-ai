import 'package:flutter/material.dart';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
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

class _SkillsTab extends ConsumerStatefulWidget {
  const _SkillsTab();

  @override
  ConsumerState<_SkillsTab> createState() => _SkillsTabState();
}

class _SkillsTabState extends ConsumerState<_SkillsTab> {
  final SkillLoader _loader = SkillLoader();
  late Future<List<SkillInfo>> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = _loader.list();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<SkillInfo>>(
      future: _future,
      builder: (context, snap) {
        final skills = snap.data ?? [];
        return ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Claude Code / Claude AI compatible skills & plugins',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.download_outlined,
                  color: AppColors.accentBlue),
              title: const Text('Import Claude Skill / Plugin (ZIP or GitHub)'),
              subtitle: const Text(
                  '.zip, .skill, folder or github.com URL — SKILL.md, '
                  '.claude-plugin, commands and .mcp.json are supported'),
              onTap: _busy ? null : _importDialog,
            ),
            const Divider(height: 16),
            for (final s in skills)
              ListTile(
                leading: Icon(
                  s.isCommand
                      ? Icons.terminal_outlined
                      : Icons.auto_awesome_outlined,
                  color: s.isCommand
                      ? AppColors.accentBlue
                      : AppColors.accentPurple,
                ),
                title: Text(s.isCommand ? '/${s.slug}' : s.title),
                subtitle: Text(
                  [
                    if (s.description.isNotEmpty) s.description,
                    if (s.allowedTools.isNotEmpty)
                      'tools: ${s.allowedTools.join(', ')}',
                    if (s.scripts.isNotEmpty)
                      '${s.scripts.length} script(s) — auto-run in sandbox',
                  ].where((e) => e.isNotEmpty).join('\n'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: false,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: s.enabled,
                      onChanged: (v) async {
                        await _loader.setEnabled(s.slug, v);
                        _reload();
                        setState(() {});
                      },
                    ),
                    IconButton(
                      tooltip: 'Export as Claude Skill (.zip)',
                      icon: const Icon(Icons.ios_share_outlined, size: 20),
                      onPressed: () => _exportSkill(s),
                    ),
                  ],
                ),
                onTap: () => _showSkill(context, s),
              ),
          ],
        );
      },
    );
  }

  Future<void> _importDialog() async {
    setState(() => _busy = true);
    try {
      final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Import Claude Skill / Plugin'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.folder_zip_outlined),
                title: const Text('Pick a .zip / .skill file'),
                onTap: () => Navigator.pop(context, 'zip'),
              ),
              ListTile(
                leading: const Icon(Icons.code_outlined),
                title: const Text('From a GitHub URL'),
                subtitle: const Text('github.com/owner/repo'),
                onTap: () => Navigator.pop(context, 'github'),
              ),
            ],
          ),
        ),
      );
      if (choice == null) return;
      PluginImportReport report;
      if (choice == 'zip') {
        final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['zip', 'skill'],
          withData: true,
        );
        final bytes = picked?.files.single.bytes;
        if (bytes == null) return;
        report = await _loader.importFromZipBytes(bytes);
      } else {
        final url = await _githubUrlDialog();
        if (url == null || url.trim().isEmpty) return;
        report = await _loader.importFromGitHub(url.trim());
      }
      await _registerMcp(report);
      _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          'Imported ${report.skillsImported.length} skill(s), '
          '${report.commandsImported.length} command(s), '
          '${report.mcpServers.length} MCP server(s)'
          '${report.warnings.isEmpty ? '' : ' — warnings: ${report.warnings.length}'}',
        ),
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Import failed: $e')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<String?> _githubUrlDialog() async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('GitHub URL'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'https://github.com/owner/repo',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              child: const Text('Import')),
        ],
      ),
    );
  }

  /// Upgrade 5: ইমপোর্ট হওয়া plugin-এর .mcp.json সার্ভারগুলো স্বয়ংক্রিয়ভাবে
  /// Seek Hunter-এর MCP registry-তে নিবন্ধন।
  Future<void> _registerMcp(PluginImportReport report) async {
    if (report.mcpServers.isEmpty) return;
    final db = ref.read(appDatabaseProvider);
    final registry = McpRegistry(
      () => db.getSetting('mcp_servers'),
      (v) => db.setSetting('mcp_servers', v),
    );
    final existing = await registry.list();
    final names = existing.map((e) => e.name).toSet();
    for (final s in report.mcpServers) {
      if (names.contains(s.name)) continue;
      await registry.add(McpServerConfig(name: s.name, url: s.url));
    }
  }

  Future<void> _exportSkill(SkillInfo s) async {
    try {
      final bytes = await _loader.exportSkillZipBytes(s.slug);
      final saved = await FilePicker.platform.saveFile(
        fileName: '${s.slug}.zip',
        bytes: Uint8List.fromList(bytes),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(saved == null
            ? 'Export cancelled'
            : 'Exported to $saved — Claude Code/AI compatible'),
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    }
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

class _MemoryTab extends ConsumerStatefulWidget {
  const _MemoryTab();

  @override
  ConsumerState<_MemoryTab> createState() => _MemoryTabState();
}

class _MemoryTabState extends ConsumerState<_MemoryTab> {
  late Future<List<MemoryEntry>> _future;
  bool _imported = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final memory = MemoryManager(ref.read(appDatabaseProvider));
    _future = () async {
      if (!_imported) {
        await memory.importLegacyMarkdown();
        _imported = true;
      }
      return memory.list();
    }();
  }

  String _categoryLabel(String c) {
    switch (c) {
      case 'profile':
        return 'Profile';
      case 'preference':
        return 'Preference';
      case 'project':
        return 'Project';
      default:
        return 'Topic';
    }
  }

  Color _categoryColor(String c) {
    switch (c) {
      case 'profile':
        return AppColors.claudeTerracotta;
      case 'preference':
        return AppColors.success;
      case 'project':
        return AppColors.accentBlue;
      default:
        return AppColors.accentPurple;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<MemoryEntry>>(
      future: _future,
      builder: (context, snap) {
        final entries = snap.data ?? [];
        final muted = Theme.of(context).colorScheme.onSurfaceVariant;
        return ListView(
          children: [
            if (entries.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                    'No memories yet. As you use Seek Hunter, preferences and '
                    'facts will be saved here (never secrets).'),
              ),
            for (final e in entries)
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: ListTile(
                  leading: const Icon(Icons.psychology_outlined),
                  title: Text(
                    e.l0.isEmpty ? e.title : e.l0,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: _categoryColor(e.category)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _categoryLabel(e.category),
                          style: TextStyle(
                            fontSize: 11,
                            color: _categoryColor(e.category),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 1; i <= 5; i++)
                            Icon(
                              i <= e.importance
                                  ? Icons.star
                                  : Icons.star_border,
                              size: 13,
                              color:
                                  i <= e.importance ? Colors.amber : muted,
                            ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'used ${e.accessCount}x \u00b7 ${_timeAgo(e.updatedAt)}',
                          style: TextStyle(fontSize: 11, color: muted),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  onTap: () => _viewEntry(e),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      await MemoryManager(ref.read(appDatabaseProvider))
                          .delete(e.id);
                      _reload();
                    },
                  ),
                ),
              ),
            ListTile(
              leading: const Icon(
                Icons.delete_sweep_outlined,
                color: AppColors.danger,
              ),
              title: const Text('Clear all memory'),
              onTap: () async {
                await MemoryManager(ref.read(appDatabaseProvider)).clearAll();
                _reload();
              },
            ),
          ],
        );
      },
    );
  }

  String _timeAgo(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }

  Future<void> _viewEntry(MemoryEntry e) async {
    await MemoryManager(ref.read(appDatabaseProvider)).readFull(e.id);
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(e.title),
        content: SingleChildScrollView(child: Text(e.l2)),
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
