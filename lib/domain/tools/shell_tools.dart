import '../../core/redaction.dart';
import '../../core/truncation.dart';
import 'dart:convert';
import 'dart:io';

import '../sandbox/linux_sandbox.dart';
import 'tool.dart';

/// terminal_run — প্রজেক্ট ফোল্ডারে শেল কমান্ড (ask)।
/// Built-in Linux sandbox (proot + Alpine) ইনস্টল থাকলে সেখানে চলে —
/// প্রজেক্ট ফোল্ডার /workspace-এ bind-mount হয়। না থাকলে সীমিত Android
/// সিস্টেম শেলে fallback (আউটপুটে সেটা স্পষ্ট জানানো হয়)।
class TerminalRunTool extends AgentTool {
  TerminalRunTool({this.timeout = const Duration(minutes: 2), LinuxSandbox? sandbox})
      : _sandbox = sandbox ?? LinuxSandbox();

  final LinuxSandbox _sandbox;
  final Duration timeout;

  @override
  String get name => 'terminal_run';
  @override
  String get description =>
      'Run a shell command in the project folder. Uses the built-in Linux '
      'sandbox (proot/Alpine with bash, python3, nodejs, npm, git) when '
      'installed — the project is mounted at /workspace. Falls back to the '
      'limited Android system shell otherwise. Returns stdout/stderr and '
      'exit code.';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'command': {'type': 'string'},
        },
        'required': ['command'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final command = args['command'].toString();
    if (await _sandbox.isInstalled()) {
      return _runInSandbox(command, context);
    }
    return _runSystemShell(command, context);
  }

  Future<String> _runInSandbox(
      String command, ToolContext context) async {
    final out = StringBuffer();
    final code = await _sandbox.run(
      command,
      bindHostDir: context.projectRoot,
      guestWorkingDir: '/workspace',
      timeout: timeout,
      onLine: (line) {
        out.writeln(line);
        if (out.length > 20000) _sandbox.kill();
      },
    );
    var text = smartTruncate(out.toString(), maxChars: 6000);
    text = redactSecrets(text);
    return '$text(exit $code)';
  }

  Future<String> _runSystemShell(
      String command, ToolContext context) async {
    final process = await Process.start(
      _shellPath(),
      ['-c', command],
      workingDirectory: context.projectRoot,
      environment: {'PATH': '/system/bin:/system/xbin:/usr/bin:/bin',
          'HOME': context.projectRoot},
    );

    final out = StringBuffer();
    final subscription = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(out.writeln);
    process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((l) => out.writeln('[stderr] $l'));

    final code = await process.exitCode.timeout(timeout, onTimeout: () {
      process.kill();
      out.writeln('[timed out after ${timeout.inMinutes} min]');
      return -1;
    });
    await subscription.cancel();

    var text = smartTruncate(out.toString(), maxChars: 6000);
    text = redactSecrets(text);
    return '$text(exit $code) [limited system shell — set up the Linux '
        'sandbox in the Terminal tab for bash/python3/nodejs/npm/git]';
  }

  static String _shellPath() {
    if (Platform.isAndroid) return '/system/bin/sh';
    return Platform.isWindows ? 'cmd' : '/bin/sh';
  }
}

/// git — init, clone, status, diff, add, commit, branch, checkout, pull, push, log।
/// push সবসময় ask (permission gate এখানেও ধরবে, তবু টুল লেভেলেও ask)।
class GitTool extends AgentTool {
  GitTool({required this.patProvider});

  /// GitHub PAT — secure storage থেকে আসে; কখনো লগে যায় না।
  final Future<String?> Function() patProvider;

  @override
  String get name => 'git';
  @override
  String get description =>
      'Run a git subcommand in the project folder: init, clone <url>, status, '
      'diff, add <paths>, commit -m <msg>, branch, checkout, pull, push, log.';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'args': {
            'type': 'string',
            'description': 'Everything after "git", e.g. "status" or '
                '"commit -m \\"message\\""',
          },
        },
        'required': ['args'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final gitArgs = args['args'].toString().trim();
    final pat = await patProvider();
    final env = <String, String>{
      'PATH': '/system/bin:/system/xbin:/usr/bin:/bin',
      'HOME': context.projectRoot,
      'GIT_AUTHOR_NAME': 'Seek Hunter',
      'GIT_AUTHOR_EMAIL': 'seekhunter@local',
      'GIT_COMMITTER_NAME': 'Seek Hunter',
      'GIT_COMMITTER_EMAIL': 'seekhunter@local',
      if (pat != null)
        'GIT_ASKPASS': '/bin/echo', // টোকেন URL-এ বসানো হয় clone/push-এ
    };

    var fullArgs = gitArgs;
    // clone/push-এ PAT হেডার বসানো (কিন্তু কখনো আউটপুটে দেখা যাবে না)।
    if (pat != null && (gitArgs.startsWith('clone ') ||
        gitArgs.startsWith('push'))) {
      fullArgs = fullArgs.replaceAllMapped(
          RegExp(r'https://github\.com/'), (m) => 'https://x-access-token:$pat@github.com/');
    }

    final process = await Process.start(
      _gitPath(),
      fullArgs.split(RegExp(r'\s+')),
      workingDirectory: context.projectRoot,
      environment: env,
    );
    final out = StringBuffer();
    process.stdout.transform(utf8.decoder).listen(out.write);
    process.stderr.transform(utf8.decoder).listen(out.write);
    final code = await process.exitCode;

    var text = out.toString();
    // নিরাপত্তা: PAT সহ যেকোনো সিক্রেট আউটপুট থেকে মুছে দেওয়া।
    text = redactSecrets(text, secrets: [if (pat != null) pat]);
    text = smartTruncate(text, maxChars: 6000);
    return '$text(exit $code)';
  }

  static String _gitPath() => Platform.isAndroid ? 'git' : '/usr/bin/git';
}
