import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/domain/sandbox/linux_sandbox.dart';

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
}
