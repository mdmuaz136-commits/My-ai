import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables.dart';

part 'database.g.dart';

/// Seek Hunter-এর স্থানীয় SQLite ডেটাবেজ (Drift)।
/// এখানে কখনো গোপন তথ্য (API key) সেভ হয় না — সেগুলো secure storage-তে যায়।
@DriftDatabase(tables: [
  Settings,
  Projects,
  Chats,
  Messages,
  ProviderConfigs,
  Tasks,
  UsageLogs,
  Memories,
  Skills,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// টেস্টের জন্য আলাদা executor (যেমন in-memory database) দিয়ে চালানোর সুবিধা।
  AppDatabase.forTesting(super.e);

  // টেবিল বদলালে এই নম্বর বাড়াতে হবে এবং নিচে migration লিখতে হবে।
  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          // M1: schemaVersion 1, এখনো কোনো upgrade পথ লাগেনি।
          // ভবিষ্যতে from == 1 && to >= 2 টাইপ ধাপ এখানে যোগ হবে।
        },
      );

  // ---- Settings (key-value) helpers ----

  Future<String?> getSetting(String key) async {
    final row = await (select(settings)..where((s) => s.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> setSetting(String key, String value) async {
    await into(settings).insertOnConflictUpdate(
      SettingsCompanion.insert(key: key, value: value),
    );
  }

  // ---- Chats & Messages (M1-এ খুব হালকা ব্যবহার; পূর্ণ হবে M2-তে) ----

  Future<int> createChat({String title = 'New chat'}) {
    return into(chats).insert(ChatsCompanion.insert(title: Value(title)));
  }

  Future<void> addMessage({
    required int chatId,
    required String role,
    required String content,
  }) async {
    await into(messages).insert(
      MessagesCompanion.insert(chatId: chatId, role: role, content: content),
    );
    await (update(chats)..where((c) => c.id.equals(chatId)))
        .write(ChatsCompanion(updatedAt: Value(DateTime.now())));
  }

  Stream<List<Chat>> watchRecentChats() {
    return (select(chats)
          ..orderBy([(c) => OrderingTerm.desc(c.updatedAt)])
          ..limit(50))
        .watch();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File(p.join(dir.path, 'seek_hunter.sqlite3'));
    return NativeDatabase.createInBackground(file);
  });
}

/// পুরো অ্যাপে একটাই ডেটাবেজ ইনস্ট্যান্স (Riverpod provider)।
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
