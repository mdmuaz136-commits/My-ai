import 'package:flutter/material.dart';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/constants.dart';
import '../../../data/db/database.dart';
import '../../../domain/ondevice/engine.dart';
import '../../../domain/ondevice/model_downloader.dart';
import '../../../l10n/app_localizations.dart';

/// M9 (§12): অন-ডিভাইস মডেল ম্যানেজার — GGUF ডাউনলোড (pause/resume/delete),
/// স্টোরেজ হিসাব, সৎ ইঞ্জিন-স্ট্যাটাস।
class OnDeviceScreen extends ConsumerStatefulWidget {
  const OnDeviceScreen({super.key});

  @override
  ConsumerState<OnDeviceScreen> createState() => _OnDeviceScreenState();
}

class _OnDeviceScreenState extends ConsumerState<OnDeviceScreen> {
  final _urlCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  ModelDownloadState _state = const ModelDownloadState();
  List<FileSystemEntity> _files = const [];
  int _usedBytes = 0;
  bool _busy = false;
  String? _activeModel;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final dl = ref.read(modelDownloaderProvider);
    final files = await dl.listDownloaded();
    final used = await dl.usedBytes();
    final active = onDeviceEngine.loadedModelPath;
    if (mounted) {
      setState(() {
        _files = files;
        _usedBytes = used;
        _activeModel = active;
      });
    }
  }

  Future<void> _startDownload() async {
    final url = _urlCtrl.text.trim();
    var name = _nameCtrl.text.trim();
    if (url.isEmpty || !url.contains('/')) return;
    if (name.isEmpty) name = url.split('/').last;
    if (!name.endsWith('.gguf')) name = '$name.gguf';

    setState(() {
      _busy = true;
      _state = const ModelDownloadState();
    });
    final dl = ref.read(modelDownloaderProvider);
    await dl.download(
      url: url,
      fileName: name,
      onProgress: (s) => setState(() => _state = s),
    );
    await _refresh();
    if (mounted) setState(() => _busy = false);
  }

  String _fmtBytes(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
    if (b < 1024 * 1024 * 1024) {
      return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    return '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  Future<void> _tryLoad(String path) async {
    final l = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      await onDeviceEngine.load(path);
      await ref
          .read(appDatabaseProvider)
          .setSetting(AppConstants.settingOnDeviceModel, path);
      if (mounted) {
        setState(() => _activeModel = path);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(l.onDeviceLoaded(path.split('/').last)),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _unload() async {
    await onDeviceEngine.unload();
    await ref
        .read(appDatabaseProvider)
        .setSetting(AppConstants.settingOnDeviceModel, '');
    if (mounted) setState(() => _activeModel = null);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l.onDeviceTitle, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(l.onDeviceStorage(_usedBytes),
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.textSecondaryDark)),
          const SizedBox(height: 8),
          Text(
            l.onDeviceEngineNote,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondaryDark,
                ),
          ),
          const SizedBox(height: 16),
          if (_activeModel != null)
            Card(
              color: AppColors.darkSurfaceHigh,
              child: ListTile(
                leading: const Icon(Icons.check_circle,
                    color: AppColors.accentGreen),
                title: Text(l.onDeviceActive),
                subtitle: Text(
                  l.onDeviceLoaded(_activeModel!.split('/').last),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: _unload,
                  child: Text(l.onDeviceUnload),
                ),
              ),
            ),
          TextField(
            controller: _urlCtrl,
            decoration: InputDecoration(
              labelText: l.onDeviceUrlField,
              hintText: 'https://huggingface.co/…/model-Q4_K_M.gguf',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nameCtrl,
            decoration: InputDecoration(labelText: l.onDeviceNameField),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : _startDownload,
                  icon: const Icon(Icons.download_outlined),
                  label: Text(_busy ? '…' : l.onDeviceDownload),
                ),
              ),
              if (_busy) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: l.onDevicePause,
                  onPressed: () => ref.read(modelDownloaderProvider).pause(),
                  icon: const Icon(Icons.pause_circle_outline),
                ),
              ],
            ],
          ),
          if (_state.total != null || _state.received > 0) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: _state.progress,
              color: AppColors.accentBlue,
              backgroundColor: AppColors.darkSurfaceHigh,
            ),
            const SizedBox(height: 4),
            Text(
              _state.error != null
                  ? l.onDeviceError(_state.error!)
                  : _state.paused
                      ? l.onDevicePaused
                      : _state.done
                          ? l.onDeviceDone
                          : '${_fmtBytes(_state.received)}'
                              '${_state.total == null ? '' : ' / ${_fmtBytes(_state.total!)}'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const Divider(height: 32),
          if (_files.isEmpty)
            Text(l.onDeviceNone,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondaryDark,
                    ))
          else
            for (final f in _files)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.memory_outlined,
                    color: AppColors.accentPurple),
                title: Text(f.path.split('/').last,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: FutureBuilder<int>(
                  future: File(f.path).length(),
                  builder: (_, snap) => Text(_fmtBytes(snap.data ?? 0)),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: l.onDeviceTryLoad,
                      icon: const Icon(Icons.play_circle_outline),
                      onPressed:
                          _busy ? null : () => _tryLoad(f.path),
                    ),
                    IconButton(
                      tooltip: l.onDeviceDelete,
                      icon: const Icon(Icons.delete_outline,
                          color: AppColors.danger),
                      onPressed: () async {
                        await ref
                            .read(modelDownloaderProvider)
                            .delete(f.path);
                        await _refresh();
                      },
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }
}
