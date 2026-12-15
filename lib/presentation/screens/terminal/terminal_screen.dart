import 'dart:async';
import 'dart:convert' show LineSplitter;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../domain/projects/project_repository.dart';
import '../../../domain/sandbox/linux_sandbox.dart';
import '../../../l10n/app_localizations.dart';

/// টার্মিনাল ব্যাকএন্ড। Built-in Linux sandbox (proot + Alpine) ইনস্টল থাকলে
/// সেখানে চলে; না থাকলে সীমিত Android সিস্টেম শেল।
abstract class TerminalBackend {
  Stream<String> run(String command, {required String workingDir});
  void kill();
  void setBindDir(String dir) {}
}

class SystemShellBackend implements TerminalBackend {
  Process? _process;

  @override
  void setBindDir(String dir) {}

  @override
  Stream<String> run(String command, {required String workingDir}) async* {
    final process = await Process.start(
      '/system/bin/sh',
      ['-c', command],
      workingDirectory: workingDir,
      environment: {'PATH': '/system/bin:/system/xbin', 'HOME': workingDir},
    );
    _process = process;
    yield* process.stdout
        .transform(const SystemDecoder())
        .transform(const LineSplitter());
    yield* process.stderr
        .transform(const SystemDecoder())
        .transform(const LineSplitter())
        .map((line) => '[stderr] $line');
    final code = await process.exitCode;
    _process = null;
    yield '(exit $code) [limited system shell — set up the sandbox below]';
  }

  @override
  void kill() => _process?.kill(ProcessSignal.sigkill);
}

class ProotBackend implements TerminalBackend {
  ProotBackend(this._sandbox);

  final LinuxSandbox _sandbox;
  String? _bindDir;

  @override
  void setBindDir(String dir) => _bindDir = dir;

  @override
  Stream<String> run(String command, {required String workingDir}) async* {
    final controller = StreamController<String>();
    final done = Completer<void>();
    _sandbox
        .run(
      command,
      bindHostDir: _bindDir ?? workingDir,
      guestWorkingDir: '/workspace',
      onLine: controller.add,
      timeout: const Duration(minutes: 30),
    )
        .then((code) {
      if (!controller.isClosed) controller.add('(exit $code)');
      done.complete();
    }).catchError((Object e) {
      if (!controller.isClosed) controller.add('error: $e');
      done.complete();
    });
    yield* controller.stream;
    await done.future;
    await controller.close();
  }

  @override
  void kill() => _sandbox.kill();
}

/// টেস্টযোগ্য ডিকোডার (latin1 fallback সহ)।
class SystemDecoder extends StreamTransformerBase<List<int>, String> {
  const SystemDecoder();

  @override
  Stream<String> bind(Stream<List<int>> stream) =>
      stream.map((bytes) => String.fromCharCodes(bytes));
}

/// Terminal ট্যাব: লাইভ স্ট্রিমিং, extra-key bar (Ctrl/Tab/|//~/↑/↓),
/// কমান্ড হিস্ট্রি, কাজ করা Stop/Kill, আর এক-ট্যাপ Linux sandbox সেটআপ।
class TerminalScreen extends ConsumerStatefulWidget {
  const TerminalScreen({super.key});

  @override
  ConsumerState<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends ConsumerState<TerminalScreen> {
  final _lines = <String>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _history = <String>[];
  int _historyIndex = -1;
  StreamSubscription<String>? _sub;
  bool _running = false;
  bool _ctrlArmed = false;
  bool _sandboxReady = false;
  bool _sandboxBusy = false;
  String? _setupStage;
  double? _setupRatio;

  TerminalBackend? _backend;
  late final LinuxSandbox _sandbox;

  @override
  void initState() {
    super.initState();
    _sandbox = ref.read(linuxSandboxProvider);
    _lines.add('Seek Hunter terminal.');
    _initSandbox();
  }

  Future<void> _initSandbox() async {
    final ready = await _sandbox.isInstalled();
    if (!mounted) return;
    setState(() => _sandboxReady = ready);
    if (ready) {
      _lines.add('Linux sandbox active — bash/python3/nodejs/npm/git available.'
          ' Project is mounted at /workspace.');
      final root = await ref.read(fileServiceProvider).root();
      _getBackend().setBindDir(root.path);
      _jumpBottom();
    } else {
      _lines.add(
          'Using the limited Android system shell. Tap "Setup Linux Sandbox" '
          'below for bash/python3/nodejs/npm/git.');
      _jumpBottom();
    }
  }

  TerminalBackend _getBackend() {
    if (_backend == null) {
      _backend = _sandboxReady ? ProotBackend(_sandbox) : SystemShellBackend();
    }
    return _backend!;
  }

  Future<void> _setupSandbox() async {
    if (_sandboxBusy) return;
    setState(() {
      _sandboxBusy = true;
      _setupStage = 'starting';
    });
    try {
      await _sandbox.setup(
        onProgress: (stage, ratio, line) {
          if (!mounted) return;
          setState(() {
            _setupStage = stage;
            _setupRatio = ratio;
            _lines.add(line);
          });
          _jumpBottom();
        },
      );
      if (!mounted) return;
      setState(() {
        _sandboxReady = true;
        _backend = null; // পরের রানে proot backend নেবে
        _setupStage = null;
        _setupRatio = null;
      });
      await _initSandbox();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lines.add('setup failed: $e');
        _setupStage = null;
        _setupRatio = null;
      });
      _jumpBottom();
    } finally {
      if (mounted) setState(() => _sandboxBusy = false);
    }
  }

  Future<void> _execute(String command) async {
    if (_running || command.trim().isEmpty) return;
    setState(() {
      _running = true;
      _history.add(command);
      _historyIndex = _history.length;
      _lines.add('\$ $command');
    });
    final root = await ref.read(fileServiceProvider).root();
    final backend = _getBackend();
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

  void _historyUp() {
    if (_history.isEmpty) return;
    if (_historyIndex > 0) _historyIndex--;
    _input.text = _history[_historyIndex];
    _input.selection = TextSelection.fromPosition(
        TextPosition(offset: _input.text.length));
  }

  void _historyDown() {
    if (_history.isEmpty || _historyIndex >= _history.length) return;
    _historyIndex++;
    _input.text =
        _historyIndex == _history.length ? '' : _history[_historyIndex];
    _input.selection = TextSelection.fromPosition(
        TextPosition(offset: _input.text.length));
  }

  /// Extra-key bar: Ctrl arm হলে পরের টাইপ করা অক্ষর control character হয়ে যায়।
  void _onInputChanged(String text) {
    if (!_ctrlArmed || text.length <= 1) return;
    final prevLen = _ctrlArmedLastLen;
    if (text.length > prevLen) {
      final lastChar = text.substring(text.length - 1).toLowerCase().codeUnitAt(0);
      if (lastChar >= 97 && lastChar <= 122) {
        final ctrl = String.fromCharCode(lastChar - 96);
        _input.value = TextEditingValue(
          text: text.substring(0, text.length - 1) + ctrl,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
      setState(() => _ctrlArmed = false);
    }
    _ctrlArmedLastLen = _input.text.length;
  }

  int _ctrlArmedLastLen = 0;

  void _insertKey(String k) {
    final sel = _input.selection;
    final pos = sel.baseOffset < 0 ? _input.text.length : sel.baseOffset;
    final text = _input.text;
    _input.value = TextEditingValue(
      text: text.substring(0, pos) + k + text.substring(pos),
      selection: TextSelection.collapsed(offset: pos + k.length),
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
  void dispose() {
    _sub?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
      children: [
        if (!_sandboxReady) _buildSetupCard(),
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
                    _getBackend().kill();
                    _sub?.cancel();
                    setState(() {
                      _running = false;
                      _lines.add('^K (killed)');
                    });
                  },
                  icon: const Icon(Icons.stop, color: AppColors.danger),
                  label: const Text('Kill'),
                ),
              ],
            ),
          ),
        _buildExtraKeys(),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    enabled: !_running,
                    onChanged: _onInputChanged,
                    onSubmitted: _execute,
                    style: const TextStyle(
                        fontFamily: 'monospace', fontSize: 13),
                    decoration: InputDecoration(
                      hintText: _sandboxReady ? 'python3 --version' : 'ls -la',
                      prefixIcon: _ctrlArmed
                          ? const Icon(Icons.memory,
                              color: AppColors.accentPurple)
                          : null,
                    ),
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

  Widget _buildSetupCard() {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      color: AppColors.darkSurface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.terminal, color: AppColors.accentBlue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Setup Linux Sandbox',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Downloads ARM64 Alpine Linux + proot (~15 MB), then installs '
              'bash, python3, nodejs, npm and git — all inside Seek Hunter, '
              'no Termux needed. Needs internet.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.textSecondaryDark),
            ),
            const SizedBox(height: 8),
            if (_setupStage != null && _sandboxBusy)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Stage: $_setupStage',
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: _setupRatio,
                      color: AppColors.accentBlue,
                      backgroundColor: AppColors.darkSurfaceHigh,
                    ),
                  ],
                ),
              ),
            FilledButton.icon(
              onPressed: _sandboxBusy ? null : _setupSandbox,
              icon: _sandboxBusy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.download_outlined),
              label: Text(_sandboxBusy ? 'Setting up…' : 'Setup Linux Sandbox'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExtraKeys() {
    Widget key(String label, {VoidCallback? onTap, bool armed = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Material(
          color: armed ? AppColors.accentPurple : AppColors.darkSurfaceHigh,
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(label,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    color: armed ? Colors.white : AppColors.textPrimaryDark,
                  )),
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      color: AppColors.darkSurface,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            key('Ctrl',
                onTap: () => setState(() => _ctrlArmed = !_ctrlArmed),
                armed: _ctrlArmed),
            key('Tab', onTap: () => _insertKey('\t')),
            key('|', onTap: () => _insertKey('|')),
            key('/', onTap: () => _insertKey('/')),
            key('~', onTap: () => _insertKey('~')),
            key('-', onTap: () => _insertKey('-')),
            key('↑', onTap: _historyUp),
            key('↓', onTap: _historyDown),
            key('Paste',
                onTap: () async {
                  final data =
                      await Clipboard.getData(Clipboard.kTextPlain);
                  if (data?.text != null) _insertKey(data!.text!);
                }),
          ],
        ),
      ),
    );
  }
}
