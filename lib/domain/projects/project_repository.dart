import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/db/database.dart';
import '../../core/logger.dart';

/// প্রজেক্ট ম্যানেজার (§7): প্রতিটি প্রজেক্টের নিজস্ব ফোল্ডার।
/// সব প্রজেক্ট থাকে <app documents>/projects/ ফোল্ডারে।
class ProjectRepository {
  ProjectRepository(this._db);

  final AppDatabase _db;
  Directory? _baseDir;

  Future<Directory> baseDir() async {
    final existing = _baseDir;
    if (existing != null) return existing;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'projects'));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    _baseDir = dir;
    return dir;
  }

  /// নতুন প্রজেক্ট: DB রেকর্ড + খালি ফোল্ডার।
  Future<Project> create(String name) async {
    final base = await baseDir();
    final slug = _slugify(name);
    final folder = Directory(p.join(base.path, slug));
    if (!folder.existsSync()) folder.createSync(recursive: true);
    final id = await _db.into(_db.projects).insert(
          ProjectsCompanion.insert(
            name: name,
            folderPath: Value(folder.path),
          ),
        );
    return Project(
      id: id,
      name: name,
      folderPath: folder.path,
      instructions: null,
      defaultModelRef: null,
      createdAt: DateTime.now(),
    );
  }

  Future<List<Project>> list() =>
      (_db.select(_db.projects)..orderBy([(pr) => OrderingTerm.desc(pr.createdAt)]))
          .get();

  Future<Project?> active() async {
    final all = await list();
    return all.isEmpty ? null : all.first;
  }

  static String _slugify(String name) {
    final s = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\u0980-\u09FF]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return s.isEmpty ? 'project' : s;
  }
}

final projectRepositoryProvider = Provider<ProjectRepository>((ref) {
  return ProjectRepository(ref.watch(appDatabaseProvider));
});

/// ফাইল অপারেশন — Files ট্যাব ও file tools দুজনেই ব্যবহার করে।
class FileService {
  FileService(this._projects);

  final ProjectRepository _projects;

  Future<Directory> root() async {
    final project = await _projects.active();
    if (project == null) {
      final base = await _projects.baseDir();
      return base;
    }
    return Directory(project.folderPath!);
  }

  Future<List<FileSystemEntity>> list(String relative) async {
    final dir = Directory(p.join((await root()).path, relative));
    if (!dir.existsSync()) return [];
    return dir.listSync()
      ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
  }

  Future<String> read(String relative) async {
    final file = File(p.join((await root()).path, relative));
    return file.readAsString();
  }

  Future<void> write(String relative, String content) async {
    final file = File(p.join((await root()).path, relative));
    if (!file.parent.existsSync()) file.parent.createSync(recursive: true);
    await file.writeAsString(content);
  }

  Future<void> delete(String relative) async {
    final path = p.join((await root()).path, relative);
    final e = FileSystemEntity.typeSync(path);
    if (e == FileSystemEntityType.directory) {
      Directory(path).deleteSync(recursive: true);
    } else if (e == FileSystemEntityType.file) {
      File(path).deleteSync();
    }
  }

  Future<void> rename(String relative, String newName) async {
    final path = p.join((await root()).path, relative);
    final newPath = p.join(p.dirname(path), newName);
    (FileSystemEntity.typeSync(path) == FileSystemEntityType.directory
        ? Directory(path)
        : File(path)).renameSync(newPath);
  }

  /// নিরাপত্তা: পাথ প্রজেক্ট রুটের ভেতরে আছে কি না।
  Future<bool> isInsideProject(String relative) async {
    try {
      final rootPath = (await root()).absolute.path;
      final target = p.normalize(p.join(rootPath, relative));
      return p.isWithin(rootPath, target) || target == rootPath;
    } catch (e) {
      AppLog.e('file-service', e);
      return false;
    }
  }
}

final fileServiceProvider = Provider<FileService>((ref) {
  return FileService(ref.watch(projectRepositoryProvider));
});
