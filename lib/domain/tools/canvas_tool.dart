import 'dart:convert';
import 'dart:io';

import 'tool.dart';

/// একটা Canvas আর্টিফ্যাক্টের ভার্সন এন্ট্রি।
class CanvasVersion {
  const CanvasVersion({
    required this.id,
    required this.version,
    required this.title,
    required this.filePath,
    required this.createdAtIso,
  });

  final String id;
  final int version;
  final String title;
  final String filePath;
  final String createdAtIso;

  Map<String, dynamic> toJson() => {
        'id': id,
        'version': version,
        'title': title,
        'filePath': filePath,
        'createdAtIso': createdAtIso,
      };

  static CanvasVersion fromJson(Map<String, dynamic> j) => CanvasVersion(
        id: j['id'] as String,
        version: j['version'] as int,
        title: j['title'] as String? ?? 'Untitled',
        filePath: j['filePath'] as String,
        createdAtIso: j['createdAtIso'] as String? ?? '',
      );
}

/// Canvas স্টোর — আর্টিফ্যাক্ট ভার্সন তৈরি/পড়া/তালিকা (টেস্টযোগ্য pure Dart)।
class CanvasStore {
  CanvasStore({required this.baseDir});

  /// সব আর্টিফ্যাক্ট এখানে থাকে: <baseDir>/.seekhunter/canvas/<id>/v<N>.html
  final String baseDir;

  String get _root => '$baseDir/.seekhunter/canvas';

  String _manifestPath(String id) => '$_root/$id/manifest.json';

  /// নতুন ভার্সন সেভ করে; আগের ভার্সন থাকলে vN+1 বানায়।
  CanvasVersion saveVersion({
    required String id,
    required String title,
    required String html,
    DateTime? clock,
  }) {
    final manifest = List<CanvasVersion>.of(_readManifest(id));
    final nextVersion =
        manifest.isEmpty ? 1 : manifest.map((v) => v.version).reduce(max) + 1;
    final dir = Directory('$_root/$id')
      ..createSync(recursive: true);
    final file = File('${dir.path}/v$nextVersion.html')
      ..writeAsStringSync(html);
    final entry = CanvasVersion(
      id: id,
      version: nextVersion,
      title: title,
      filePath: file.path,
      createdAtIso: (clock ?? DateTime.now()).toIso8601String(),
    );
    manifest.add(entry);
    File(_manifestPath(id)).writeAsStringSync(
      jsonEncode(manifest.map((v) => v.toJson()).toList()),
    );
    return entry;
  }

  List<CanvasVersion> versions(String id) => _readManifest(id);

  CanvasVersion? latestVersion(String id) {
    final all = versions(id);
    return all.isEmpty ? null : all.last;
  }

  String? readHtml(CanvasVersion v) {
    final f = File(v.filePath);
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  /// শর্ট-আইডি তৈরি — টাইটেল+সময় থেকে স্টেবল, রিডেবল আইডি।
  static String newId(String title) {
    final h = '$title-${DateTime.now().microsecondsSinceEpoch}'.hashCode
        .toUnsigned(40)
        .toRadixString(36);
    return 'canvas_$h';
  }

  List<CanvasVersion> _readManifest(String id) {
    final f = File(_manifestPath(id));
    if (!f.existsSync()) return const [];
    try {
      final list = jsonDecode(f.readAsStringSync()) as List;
      return list
          .map((e) => CanvasVersion.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static int max(int a, int b) => a > b ? a : b;
}

/// canvas — এজেন্টের জন্য লাইভ আর্টিফ্যাক্ট টুল।
/// এক কলে নতুন আর্টিফ্যাক্ট তৈরি বা আগেরটার নতুন ভার্সন সেভ হয়;
/// চ্যাট UI `CANVAS ARTIFACT:` marker পেলে "Open Canvas" কার্ড দেখায়।
class CanvasTool extends AgentTool {
  CanvasTool({CanvasStore? store, DateTime Function()? clock})
      : _store = store ?? CanvasStore(baseDir: '.'),
        _clock = clock;

  final CanvasStore _store;
  final DateTime Function()? _clock;

  @override
  String get name => 'canvas';

  @override
  String get description =>
      'Create or update a live interactive artifact (HTML/CSS/JS — calculators, '
      'charts, games, SVGs, mini web apps) that the user can preview inside the '
      'app. Pass artifact_id of an existing artifact to save a new version; '
      'omit it to create a new one. Always send COMPLETE, self-contained HTML '
      '(inline CSS/JS, CDN scripts allowed).';

  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'title': {
            'type': 'string',
            'description': 'Short human title, e.g. "Compound Interest Calculator".',
          },
          'html': {
            'type': 'string',
            'description': 'The complete self-contained HTML document.',
          },
          'artifact_id': {
            'type': 'string',
            'description':
                'Existing artifact id to update (creates version vN+1). Omit to create new.',
          },
        },
        'required': ['title', 'html'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final title = (args['title'] ?? '').toString().trim();
    var html = (args['html'] ?? '').toString();
    if (title.isEmpty) return 'Error: title is required.';
    if (html.trim().isEmpty) return 'Error: html is required.';

    final store = args.containsKey('artifact_id') && args['artifact_id'] != null
        ? CanvasStore(baseDir: context.projectRoot)
        : _storeFor(context);

    var id = (args['artifact_id'] ?? '').toString().trim();
    if (id.isEmpty) id = CanvasStore.newId(title);

    final entry = store.saveVersion(
      id: id,
      title: title,
      html: html,
      clock: _clock?.call(),
    );
    return 'CANVAS ARTIFACT: $id v${entry.version} ${entry.filePath} | title: $title';
  }

  CanvasStore _storeFor(ToolContext context) =>
      context.projectRoot.isEmpty ? _store : CanvasStore(baseDir: context.projectRoot);
}
