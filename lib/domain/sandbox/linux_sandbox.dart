import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Upgrade 1: অ্যাপের ভেতরেই সম্পূর্ণ লিনাক্স স্যান্ডবক্স — আলাদা Termux অ্যাপ
/// লাগে না। এক-ট্যাপ সেটআপে ARM64 Alpine rootfs + স্ট্যাটিক proot বাইনারি
/// নামিয়ে অ্যাপের নিজের ডিরেক্টরিতে বসায়, তারপর সব শেল কমান্ড proot-এর
/// ভেতরে চলে (প্রজেক্ট ফোল্ডার /workspace-এ bind-mount হয়)।
///
/// সৎ নোট: exec-from-app-data চালাতে Android-এ targetSdk 28 দরকার —
/// android/app/build.gradle.kts-এ সেট করা আছে, README-তে কারণ লেখা আছে।

const String kProotUrl =
    'https://github.com/proot-me/proot/releases/download/v5.3.0/'
    'proot-v5.3.0-aarch64-static';
const String kAlpineRootfsUrl =
    'https://dl-cdn.alpinelinux.org/alpine/v3.21/releases/aarch64/'
    'alpine-minirootfs-3.21.0-aarch64.tar.gz';
const String kSandboxPackages = 'bash python3 nodejs npm git';

typedef SandboxProgress = void Function(String stage, double? ratio, String line);

/// proot আর্গুমেন্ট বিল্ডার — pure ফাংশন, ইউনিট-টেস্টযোগ্য।
List<String> buildProotArgs({
  required String rootfsPath,
  required String bindHostDir,
  required String guestWorkingDir,
  required String shellCommand,
  List<List<String>> extraBinds = const [],
}) {
  final bindArgs = <String>[];
  for (final b in extraBinds) {
    bindArgs
      ..add('-b')
      ..add('${b[0]}:${b[1]}');
  }
  return [
    '-r', rootfsPath,
    '-0', // root হিসেবে দেখাও (যাতে apk/git রাজি হয়)
    '-w', guestWorkingDir,
    '-b', '$bindHostDir:$guestWorkingDir',
    '-b', '/dev',
    '-b', '/proc',
    '-b', '/sys',
    ...bindArgs,
    '/bin/sh',
    '-c',
    shellCommand,
  ];
}

class LinuxSandbox {
  LinuxSandbox({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;
  Process? _current;

  Future<Directory> sandboxDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/sandbox');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<String> rootfsPath() async =>
      '${(await sandboxDir()).path}/rootfs';

  Future<String> prootPath() async =>
      '${(await sandboxDir()).path}/proot';

  Future<bool> isInstalled() async {
    final proot = File(await prootPath());
    final rootfs = Directory(await rootfsPath());
    return proot.existsSync() &&
        rootfs.existsSync() &&
        Directory('${rootfs.path}/bin').existsSync();
  }

  /// স্যান্ডবক্স ইনস্টল থাকলে প্যাকেজগুলোও ইনস্টল হয়েছে কি না (মার্কার ফাইল)।
  Future<bool> packagesInstalled() async {
    final marker = File(
        '${(await sandboxDir()).path}/.packages_done');
    return marker.existsSync();
  }

  /// চলমান কমান্ড বন্ধ (Stop/Kill)।
  void kill() {
    _current?.kill(ProcessSignal.sigkill);
  }

  /// এক-ট্যাপ সেটআপ: proot + Alpine rootfs নামিয়ে প্রস্তুত করে, তারপর
  /// bash/python3/nodejs/npm/git ইনস্টল করে। প্রতিটি ধাপ [onProgress]-এ জানায়।
  Future<void> setup({
    required SandboxProgress onProgress,
    bool installPackages = true,
  }) async {
    final dir = await sandboxDir();
    final prootFile = File(await prootPath());

    // ---- 1) proot স্ট্যাটিক বাইনারি ----
    if (!prootFile.existsSync()) {
      await _download(kProotUrl, prootFile.path, 'proot', onProgress);
      await _chmod(prootFile.path, '755');
    }
    onProgress('proot', 1.0, 'proot ready (${prootFile.lengthSync()} bytes)');

    // ---- 2) Alpine minirootfs ----
    final rootfs = await rootfsPath();
    if (!Directory('$rootfs/bin').existsSync()) {
      final tarPath = '${dir.path}/rootfs.tar.gz';
      await _download(kAlpineRootfsUrl, tarPath, 'rootfs', onProgress);
      onProgress('extract', null, 'Extracting rootfs…');
      await _extractTarGz(tarPath, rootfs, onProgress);
      File(tarPath).deleteSync();
      await _chmod(rootfs, '755');
      // DNS — ভেতরের apk/wget যেন নেটওয়ার্ক পায়।
      File('$rootfs/etc/resolv.conf')
        ..createSync(recursive: true)
        ..writeAsStringSync('nameserver 8.8.8.8\nnameserver 1.1.1.1\n');
    }
    onProgress('rootfs', 1.0, 'Alpine rootfs ready');

    // ---- 3) প্যাকেজ ইনস্টল (নেটওয়ার্ক লাগে) ----
    if (installPackages && !await packagesInstalled()) {
      final code = await run(
        'apk update && apk add --no-cache $kSandboxPackages',
        bindHostDir: rootfs,
        guestWorkingDir: '/root',
        onLine: (line) => onProgress('packages', null, line),
        onProcess: (p) => _current = p,
      );
      if (code != 0) {
        throw Exception(
            'Package install failed (exit $code) — check internet and retry.');
      }
      File('${dir.path}/.packages_done').writeAsStringSync(
          DateTime.now().toIso8601String());
      onProgress('packages', 1.0, 'Installed: $kSandboxPackages');
    }
  }

  /// স্যান্ডবক্সের ভেতরে কমান্ড চালায়; লাইভ আউটপুট [onLine]-এ স্ট্রিম হয়,
  /// শেষে exit code দেয়। [bindHostDir] গেস্টের [guestWorkingDir]-এ bind হয়।
  Future<int> run(
    String command, {
    required String bindHostDir,
    required String guestWorkingDir,
    Duration timeout = const Duration(minutes: 10),
    void Function(String line)? onLine,
    void Function(Process)? onProcess,
    Map<String, String>? extraBinds,
  }) async {
    final args = buildProotArgs(
      rootfsPath: await rootfsPath(),
      bindHostDir: bindHostDir,
      guestWorkingDir: guestWorkingDir,
      shellCommand: command,
    );
    final process = await Process.start(
      await prootPath(),
      args,
      environment: {
        'PATH': '/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin',
        'HOME': '/root',
        'PROOT_TMP_DIR': '${(await sandboxDir()).path}/tmp',
        'TMPDIR': '/tmp',
      },
    );
    _current = process;
    onProcess?.call(process);

    final outDone = process.stdout
        .transform(const _LooseDecoder())
        .transform(const LineSplitter())
        .listen(onLine ?? (_) {});
    final errDone = process.stderr
        .transform(const _LooseDecoder())
        .transform(const LineSplitter())
        .listen((l) => onLine?.call('[stderr] $l'));

    int code;
    try {
      code = await process.exitCode.timeout(timeout, onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        onLine?.call('[timed out after ${timeout.inMinutes} min]');
        return -1;
      });
    } finally {
      _current = null;
      await outDone.cancel();
      await errDone.cancel();
    }
    return code;
  }

  Future<void> _download(
    String url,
    String savePath,
    String stage,
    SandboxProgress onProgress,
  ) async {
    onProgress(stage, 0.0, 'Downloading $stage…');
    var last = 0.0;
    await _dio.download(
      url,
      savePath,
      options: Options(responseType: ResponseType.bytes),
      onReceiveProgress: (received, total) {
        if (total > 0) {
          final r = received / total;
          if (r - last >= 0.02 || r >= 1.0) {
            last = r;
            onProgress(stage, r, '$stage ${(r * 100).toStringAsFixed(0)}%');
          }
        }
      },
    );
  }

  Future<void> _extractTarGz(
      String tarPath, String dest, SandboxProgress onProgress) async {
    final dir = Directory(dest);
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final gzBytes = await File(tarPath).readAsBytes();
    final tarBytes = GZipDecoder().decodeBytes(gzBytes);
    final archive = TarDecoder().decodeBytes(tarBytes);
    var count = 0;
    for (final entry in archive) {
      final name = entry.name;
      // নিরাপত্তা: path traversal ব্লক।
      if (name.contains('..')) continue;
      final outPath = '$dest/$name';
      if (entry.isFile) {
        final f = File(outPath);
        f.createSync(recursive: true);
        await f.writeAsBytes(entry.content as List<int>);
        count++;
        if (count % 500 == 0) {
          onProgress('extract', null, 'Extracted $count files…');
        }
      } else {
        Directory(outPath).createSync(recursive: true);
      }
    }
    onProgress('extract', 1.0, 'Extracted $count files');
  }

  Future<void> _chmod(String path, String mode) async {
    if (!Platform.isAndroid && !Platform.isLinux && !Platform.isMacOS) return;
    try {
      await Process.run('chmod', ['-R', mode, path]);
    } catch (_) {
      // chmod না চললেও মূল ফাইলগুলো এগিয়ে থাকে; পরের ধাপে স্পষ্ট এরর আসবে।
    }
  }
}

/// utf8 না হলে latin1-সদৃশ fallback — ক্র্যাশ না করে দেখানোর জন্য।
class _LooseDecoder extends StreamTransformerBase<List<int>, String> {
  const _LooseDecoder();

  @override
  Stream<String> bind(Stream<List<int>> stream) =>
      stream.map((bytes) => String.fromCharCodes(bytes));
}

final linuxSandboxProvider = Provider<LinuxSandbox>((ref) => LinuxSandbox());
