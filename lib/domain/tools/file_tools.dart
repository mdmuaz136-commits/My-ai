import 'dart:io';

import 'tool.dart';

/// ফাইল পাথ নিরাপদে রিসলভ: সবসময় projectRoot-এর ভেতরে (path traversal আটকায়)।
String resolveInside(String projectRoot, String relative) {
  final root = Directory(projectRoot).absolute.path;
  final p = File(_join(root, relative)).absolute.path;
  if (!p.startsWith(root)) {
    throw ArgumentError('Path escapes the project folder: $relative');
  }
  return p;
}

String _join(String a, String b) {
  if (b.startsWith('/') || b.startsWith('\\')) b = b.substring(1);
  return '$a${Platform.pathSeparator}$b';
}

/// file_read — প্রজেক্টের ফাইল পড়া (safe)।
class FileReadTool extends AgentTool {
  @override
  String get name => 'file_read';
  @override
  String get description =>
      'Read a text file inside the active project folder.';
  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'path': {'type': 'string', 'description': 'Relative path'},
          'offset': {'type': 'integer', 'description': 'Start line (0-based)'},
          'limit': {'type': 'integer', 'description': 'Max lines'},
        },
        'required': ['path'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final path = resolveInside(context.projectRoot, args['path'] as String);
    final lines = File(path).readAsLinesSync();
    final offset = (args['offset'] as int?) ?? 0;
    final limit = (args['limit'] as int?) ?? 400;
    if (offset >= lines.length) return '(empty range)';
    final slice = lines.skip(offset).take(limit);
    return [
      for (var i = 0; i < slice.length; i++)
        '${offset + i + 1}: ${slice.elementAt(i)}',
    ].join('\n');
  }
}

/// file_write — নতুন/বিদ্যমান ফাইল লেখা (ask)।
class FileWriteTool extends AgentTool {
  @override
  String get name => 'file_write';
  @override
  String get description => 'Create or overwrite a file in the project.';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'path': {'type': 'string'},
          'content': {'type': 'string'},
        },
        'required': ['path', 'content'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final path = resolveInside(context.projectRoot, args['path'] as String);
    final file = File(path);
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }
    file.writeAsStringSync(args['content']?.toString() ?? '');
    return 'Wrote ${file.lengthSync()} bytes to ${args['path']}';
  }
}

/// file_edit — নির্দিষ্ট অংশ বদল (exact replace) (ask)।
class FileEditTool extends AgentTool {
  @override
  String get name => 'file_edit';
  @override
  String get description =>
      'Replace an exact substring in a project file (must match exactly).';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'path': {'type': 'string'},
          'old_string': {'type': 'string'},
          'new_string': {'type': 'string'},
        },
        'required': ['path', 'old_string', 'new_string'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final path = resolveInside(context.projectRoot, args['path'] as String);
    final file = File(path);
    if (!file.existsSync()) return 'ERROR: file not found';
    final content = file.readAsStringSync();
    final oldStr = args['old_string'] as String;
    if (!content.contains(oldStr)) {
      return 'ERROR: old_string not found in file (must match exactly).';
    }
    file.writeAsStringSync(
        content.replaceFirst(oldStr, args['new_string'] as String));
    return 'Edited ${args['path']}';
  }
}

/// file_list — ফোল্ডারের তালিকা (safe)।
class FileListTool extends AgentTool {
  @override
  String get name => 'file_list';
  @override
  String get description =>
      'List files and folders in the project (recursive, shallow detail).';
  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'path': {'type': 'string', 'description': 'Relative folder, "." = root'},
        },
        'required': ['path'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final dir = Directory(
        resolveInside(context.projectRoot, args['path']?.toString() ?? '.'));
    if (!dir.existsSync()) return 'ERROR: folder not found';
    final out = <String>[];
    for (final e in dir.listSync(recursive: true)) {
      if (e is Directory) {
        out.add('${_rel(e.path, dir)}/');
      } else if (e is File) {
        out.add('${_rel(e.path, dir)} (${e.lengthSync()} B)');
      }
    }
    return out.isEmpty ? '(empty)' : out.take(300).join('\n');
  }

  static String _rel(String path, Directory base) =>
      path.substring(base.path.length + 1).replaceAll('\\', '/');
}

/// file_delete (ask)।
class FileDeleteTool extends AgentTool {
  @override
  String get name => 'file_delete';
  @override
  String get description => 'Delete a file inside the project folder.';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'path': {'type': 'string'},
        },
        'required': ['path'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final path = resolveInside(context.projectRoot, args['path'] as String);
    final entity = FileSystemEntity.typeSync(path) == FileSystemEntityType.directory
        ? Directory(path)
        : File(path);
    entity.deleteSync(recursive: true);
    return 'Deleted ${args['path']}';
  }
}

/// সব ফাইল টুল একবারে রেজিস্টার করার সুবিধা।
void registerFileTools(ToolRegistry registry) {
  registry
    ..register(FileReadTool())
    ..register(FileWriteTool())
    ..register(FileEditTool())
    ..register(FileListTool())
    ..register(FileDeleteTool());
}
