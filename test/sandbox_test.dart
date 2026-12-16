import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/domain/sandbox/linux_sandbox.dart';

Future<void> _extractAll(
  LinuxSandbox sandbox,
  String tarPath,
  String dest,
) async {
  await sandbox.extractTarGz(tarPath, dest, (_, __, ___) {});
}

void main() {
  test('buildProotArgs mounts project at /workspace and runs command', () {
    final args = buildProotArgs(
      rootfsPath: '/data/sandbox/rootfs',
      bindHostDir: '/data/projects/demo',
      guestWorkingDir: '/workspace',
      shellCommand: 'python3 main.py',
    );
    expect(args, [
      '-r', '/data/sandbox/rootfs',
      '-0',
      '-w', '/workspace',
      '-b', '/data/projects/demo:/workspace',
      '-b', '/dev',
      '-b', '/proc',
      '-b', '/sys',
      '/bin/sh', '-c', 'python3 main.py',
    ]);
  });

  test('buildProotArgs supports extra binds', () {
    final args = buildProotArgs(
      rootfsPath: '/r',
      bindHostDir: '/host',
      guestWorkingDir: '/workspace',
      shellCommand: 'ls',
      extraBinds: [['/host/tmp', '/tmp']],
    );
    expect(args.contains('-b'), isTrue);
    expect(args.contains('/host/tmp:/tmp'), isTrue);
  });

  test('extractTarGz creates real symlinks (busybox/sh layout) + empty files',
      () async {
    final sandbox = LinuxSandbox();
    final tmp = await Directory.systemTemp.createTemp('seek_sandbox');
    try {
      // ছোট একটা alpine-স্টাইল rootfs tar বানাই: dir + busybox + sh symlink
      // + খালি ফাইল।
      final archive = Archive();
      final binDir = ArchiveFile('bin/', 0, Uint8List(0))
        ..isFile = false;
      final etcDir = ArchiveFile('etc/', 0, Uint8List(0))..isFile = false;
      final busybox = ArchiveFile(
          'bin/busybox', 7, Uint8List.fromList('ELF....'.codeUnits));
      final sh = ArchiveFile('bin/sh', 0, Uint8List(0))
        ..isFile = false
        ..isSymbolicLink = true
        ..nameOfLinkedFile = 'busybox';
      final empty = ArchiveFile('etc/empty.conf', 0, Uint8List(0));
      archive.addFile(binDir);
      archive.addFile(etcDir);
      archive.addFile(busybox);
      archive.addFile(sh);
      archive.addFile(empty);
      final tarBytes = TarEncoder().encode(archive);
      final gz = GZipEncoder().encode(tarBytes)!;
      final tarPath = '${tmp.path}/rootfs.tar.gz';
      File(tarPath).writeAsBytesSync(gz);

      final dest = '${tmp.path}/rootfs';
      await _extractAll(sandbox, tarPath, dest);

      final shLink = Link('$dest/bin/sh');
      expect(shLink.existsSync(), isTrue,
          reason: '/bin/sh must be a real symlink, not an empty file');
      final target = shLink.targetSync();
      expect(target, 'busybox');
      expect(File('$dest/bin/sh').existsSync(), isTrue,
          reason: 'symlink resolves to busybox content');
      expect(File('$dest/bin/busybox').lengthSync(), greaterThan(0));
      expect(File('$dest/etc/empty.conf').existsSync(), isTrue);
      expect(verifyRootfs(dest), isTrue);
    } finally {
      tmp.deleteSync(recursive: true);
    }
  });

  test('writeDnsConfig writes both nameservers', () async {
    final tmp = await Directory.systemTemp.createTemp('seek_dns');
    try {
      writeDnsConfig(tmp.path);
      final content = File('${tmp.path}/etc/resolv.conf').readAsStringSync();
      expect(content, contains('nameserver 8.8.8.8'));
      expect(content, contains('nameserver 1.1.1.1'));
    } finally {
      tmp.deleteSync(recursive: true);
    }
  });

  test('verifyRootfs rejects empty/broken busybox', () async {
    final tmp = await Directory.systemTemp.createTemp('seek_verify');
    try {
      Directory('${tmp.path}/bin').createSync(recursive: true);
      File('${tmp.path}/bin/busybox').writeAsStringSync('');
      File('${tmp.path}/bin/sh').writeAsStringSync('x');
      expect(verifyRootfs(tmp.path), isFalse);
      File('${tmp.path}/bin/busybox').writeAsStringSync('ELF');
      expect(verifyRootfs(tmp.path), isTrue);
    } finally {
      tmp.deleteSync(recursive: true);
    }
  });
}
