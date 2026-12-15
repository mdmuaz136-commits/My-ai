import 'dart:async';
import 'dart:convert' show LineSplitter;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../domain/projects/project_repository.dart';

/// টার্মিনাল ব্যাকএন্ড: Android-এর সিস্টেম শেল (sh) চালায়।
/// সীমাবদ্ধতা (সৎভাবে): এটা proot/টার্মাক্স-স্টাইল ফুল লিনাক্স নয় —
/// Android-এর অল্প কিছু বাইনারি (ls, cat, sh ইত্যাদি) চলে, PATH সীমিত।
/// M5+ এ proot বুটস্ট্র্যাপ যোগ হলে এই ইন্টারফেসেই বসবে।
abstract class TerminalBackend {
  Stream<String> run(String command, {required String workingDir});
}

class SystemShellBackend implements TerminalBackend {
  @override
  Stream<String> run(String command, {required String workingDir}) async* {
    final process = await Process.start(
      '/system/bin/sh',
      ['-c', command],
      workingDirectory: workingDir,
      environment: {'PATH': '/system/bin:/system/xbin', 'HOME': workingDir},
    );
    await for (final line in process.stdout
        .transform(const SystemDecoder())
        .transform(const LineSplitter())) {
      yield line;
    }
    await for (final line in process.stderr
        .transform(const SystemDecoder())
        .transform(const LineSplitter())) {
      yield '[stderr] $line';
    }
    final code = await process.exitCode;
    yield '(exit $code)';
  }
}

/// টেস্টযোগ্য ডিকোডার (latin1 fallback সহ)।
class SystemDecoder extends StreamTransformerBase<List<int>, String> {
  const SystemDecoder();

  @override
  Stream<String> bind(Stream<List<int>> stream) =>
      stream.map((bytes) => String.fromCharCodes(bytes));
}

/// Terminal ট্যাব: লাইভ আউটপুট স্ট্রিমিং + কীবোর্ড-ফ্রেন্ডলি ইনপুট।
class TerminalScreen extends ConsumerStatefulWidget {
  const TerminalScreen({super.key});

  @override
  ConsumerState<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends ConsumerState<TerminalScreen> {
  final _lines = <String>['Seek Hunter terminal (Android system shell).'];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  StreamSubscription<String>? _sub;
  bool _running = false;

  @override
  void dispose() {
    _sub?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _execute(String command) async {
    if (_running || command.trim().isEmpty) return;
    setState(() {
      _running = true;
      _lines.add('\$ $command');
    });
    final backend = SystemShellBackend();
    final root = await ref.read(fileServiceProvider).root();
    _sub = backend.run(command, workingDir: root.path).listen(
      (line) {
        setState(() => _lines.add(line));
        _jumpBottom();
      },
      onDone: () => setState(() => _running = false),
      onError: (e) {
        setState(() {
          _lines
            ..add('error: $e')
            ..add('(exit 1)');
          _running = false;
        });
        _jumpBottom();
      },
    );
  }

  void _jumpBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
      children: [
        Expanded(
          child: Container(
            width: double.infinity,
            color: const Color(0xFF05070D),
            padding: const EdgeInsets.all(12),
            child: ListView(
              controller: _scroll,
              children: [
                for (final line in _lines)
                  Text(
                    line,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: Color(0xFFB7F5C4),
                      height: 1.4,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_running)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                const Spacer(),
                TextButton.icon(
                  onPressed: () {
                    _sub?.cancel();
                    setState(() => _running = false);
                  },
                  icon: const Icon(Icons.stop, color: AppColors.danger),
                  label: const Text('Kill'),
                ),
              ],
            ),
          ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    enabled: !_running,
                    onSubmitted: _execute,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                    decoration: InputDecoration(hintText: 'ls -la'),
                  ),
                ),
                IconButton(
                  tooltip: l.sendTooltip,
                  onPressed: () {
                    final c = _input.text;
                    _input.clear();
                    _execute(c);
                  },
                  icon: const Icon(Icons.play_arrow_outlined),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
