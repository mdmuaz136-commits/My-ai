import 'package:flutter/material.dart';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../domain/projects/project_repository.dart';

/// Files ট্যাব: প্রজেক্ট ফোল্ডারের ফাইল ব্রাউজ + সিনট্যাক্স-সাধারণ এডিটর।
class FilesScreen extends ConsumerStatefulWidget {
  const FilesScreen({super.key});

  @override
  ConsumerState<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends ConsumerState<FilesScreen> {
  String _relative = '.';
  List<FileSystemEntity> _entries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final service = ref.read(fileServiceProvider);
    try {
      final entries = await service.list(_relative);
      setState(() {
        _entries = entries;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  void _open(FileSystemEntity entity) {
    if (entity is Directory) {
      setState(() => _relative = entity.path.split('/').last);
      _refresh();
    } else if (entity is File) {
      _openEditor(entity);
    }
  }

  Future<void> _openEditor(File file) async {
    final name = file.path.split('/').last;
    final content = await file.readAsString();
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _FileEditorPage(
          title: name,
          initial: content,
          onSave: (text) async {
            await file.writeAsString(text);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.folder_open),
                  title: Text(_relative),
                ),
                if (_relative != '.')
                  ListTile(
                    leading: const Icon(Icons.arrow_upward),
                    title: const Text('..'),
                    onTap: () {
                      setState(() => _relative = '.');
                      _refresh();
                    },
                  ),
                for (final e in _entries)
                  ListTile(
                    leading: Icon(
                      e is Directory
                          ? Icons.folder
                          : Icons.insert_drive_file_outlined,
                      color: e is Directory
                          ? AppColors.accentBlue
                          : AppColors.textSecondaryDark,
                    ),
                    title: Text(e.path.split('/').last),
                    onTap: () => _open(e),
                    onLongPress: () => _showActions(e, l),
                  ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'new-file',
        onPressed: _createFile,
        child: const Icon(Icons.note_add),
      ),
    );
  }

  Future<void> _createFile() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New file'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'notes.md'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Create')),
        ],
      ),
    );
    if (ok == true && controller.text.trim().isNotEmpty) {
      await ref.read(fileServiceProvider).write(controller.text.trim(), '');
      _refresh();
    }
  }

  void _showActions(FileSystemEntity e, AppLocalizations l) {
    final name = e.path.split('/').last;
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('Rename'),
              onTap: () async {
                Navigator.pop(context);
                final ctrl = TextEditingController(text: name);
                final newName = await showDialog<String>(
                  context: this.context,
                  builder: (context) => AlertDialog(
                    title: const Text('Rename'),
                    content: TextField(controller: ctrl, autofocus: true),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: () =>
                              Navigator.pop(context, ctrl.text.trim()),
                          child: const Text('Rename')),
                    ],
                  ),
                );
                if (newName != null && newName.isNotEmpty) {
                  final relative =
                      _relative == '.' ? name : '$_relative/$name';
                  await ref.read(fileServiceProvider).rename(relative, newName);
                  _refresh();
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: AppColors.danger),
              title: const Text('Delete'),
              onTap: () async {
                Navigator.pop(context);
                final relative = _relative == '.' ? name : '$_relative/$name';
                await ref.read(fileServiceProvider).delete(relative);
                _refresh();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// সহজ টেক্সট এডিটর (monospace)।
class _FileEditorPage extends StatefulWidget {
  const _FileEditorPage({
    required this.title,
    required this.initial,
    required this.onSave,
  });

  final String title;
  final String initial;
  final Future<void> Function(String) onSave;

  @override
  State<_FileEditorPage> createState() => _FileEditorPageState();
}

class _FileEditorPageState extends State<_FileEditorPage> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.save_outlined),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final nav = Navigator.of(context);
              await widget.onSave(_ctrl.text);
              if (!mounted) return;
              messenger.showSnackBar(
                  const SnackBar(content: Text('Saved ✓')));
              nav.pop();
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          controller: _ctrl,
          maxLines: null,
          expands: true,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
          decoration: const InputDecoration(
            border: InputBorder.none,
            fillColor: Colors.transparent,
          ),
        ),
      ),
    );
  }
}
