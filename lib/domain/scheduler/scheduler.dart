import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart';
import 'schedule_logic.dart';

/// শিডিউলার: টাস্ক তৈরি, nextRun হিসাব, সময় হলে চালানোর জন্য তালিকা (§11)।
/// ফোনের আসল রান WorkManager/exact alarm দিয়ে হয় (workmanager callback M8)।
class Scheduler {
  Scheduler(this._db);

  final AppDatabase _db;

  Future<int> addTask({
    required String title,
    required String prompt,
    required String kind,
    String? spec,
  }) async {
    final next = nextRun(kind, spec, DateTime.now());
    return _db.into(_db.tasks).insert(TasksCompanion.insert(
          title: title,
          prompt: prompt,
          scheduleKind: kind,
          scheduleSpec: Value(spec),
          nextRunAt: Value(next),
        ));
  }

  Future<List<Task>> dueTasks() async {
    final now = DateTime.now();
    final rows = await (_db.select(_db.tasks)
          ..where((t) => t.enabled.equals(true) & t.nextRunAt.isSmallerOrEqualValue(now)))
        .get();
    return rows;
  }

  /// রান শেষে nextRun বাড়ানো (once হলে disable)।
  Future<void> markRan(Task task) async {
    if (task.scheduleKind == 'once') {
      await (_db.update(_db.tasks)..where((t) => t.id.equals(task.id)))
          .write(TasksCompanion(enabled: const Value(false), nextRunAt: const Value(null)));
      return;
    }
    final next = nextRun(task.scheduleKind, task.scheduleSpec, DateTime.now());
    await (_db.update(_db.tasks)..where((t) => t.id.equals(task.id)))
        .write(TasksCompanion(nextRunAt: Value(next)));
  }

  Future<List<Task>> list() => _db.select(_db.tasks).get();

  /// ফোনের বাইরে (CI/টেস্ট) চালানোর জন্য রান-পেলোড।
  Map<String, dynamic> payloadFor(Task task) => {
        'taskId': task.id,
        'title': task.title,
        'prompt': task.prompt,
        'maxAutonomy': 'smart', // শিডিউল রানে সর্বোচ্চ Smart (§11)
      };

  static Map<String, dynamic> decodePayload(String raw) =>
      jsonDecode(raw) as Map<String, dynamic>;
}

final schedulerProvider = Provider<Scheduler>((ref) {
  return Scheduler(ref.watch(appDatabaseProvider));
});
