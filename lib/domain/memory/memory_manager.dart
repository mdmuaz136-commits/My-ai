import 'dart:io';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/db/database.dart';

/// একটি সেভ করা মেমরি এন্ট্রির স্ন্যাপশট (UI ও টুল দুজনেই ব্যবহার করে)।
class MemoryEntry {
  const MemoryEntry({
    required this.id,
    required this.title,
    required this.category,
    required this.l0,
    required this.l1,
    required this.l2,
    required this.importance,
    required this.accessCount,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String title;
  final String category;
  final String l0;
  final String l1;
  final String l2;
  final int importance;
  final int accessCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  double get scorePinned => importance.clamp(1, 5) / 5.0;
}

/// কোয়েরি টোকেন বের করা — ইংরেজি ও বাংলা (Unicode 0980–09FF) দুটোই।
Set<String> memoryQueryTokens(String query) {
  return query
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9\u0980-\u09FF]+'))
      .where((w) => w.length > 2)
      .toSet();
}

/// হাইব্রিড র‍্যাঙ্কিং স্কোর (0..1):
/// relevance 50% + importance 20% + recency decay 20% + access frequency 10%।
double scoreMemory({
  required Set<String> queryTokens,
  required String title,
  required String haystack,
  required int importance,
  required int accessCount,
  required DateTime updatedAt,
  DateTime? now,
}) {
  final ref = now ?? DateTime.now();
  final relevance = relevanceScore(queryTokens, title, haystack);
  final imp = importance.clamp(1, 5) / 5.0;
  final ageDays = ref.difference(updatedAt).inMilliseconds / 86400000.0;
  final recency = math.exp(-ageDays / 30.0);
  final frequency =
      (math.log(1 + accessCount.clamp(0, 1000)) / math.log(2)) / 8.0;
  final score = 0.5 * relevance + 0.2 * imp + 0.2 * recency + 0.1 * frequency.clamp(0.0, 1.0);
  return score.clamp(0.0, 1.0);
}

/// টোকেন-ওভারল্যাপ রিলেভেন্স (0..1): কোয়েরির কত শতাংশ টোকেন title+body-তে আছে।
double relevanceScore(Set<String> queryTokens, String title, String haystack) {
  if (queryTokens.isEmpty) return 0.0;
  final lowerTitle = title.toLowerCase();
  final lowerBody = haystack.toLowerCase();
  var hits = 0;
  for (final t in queryTokens) {
    if (lowerTitle.contains(t) || lowerBody.contains(t)) hits++;
  }
  return (hits / queryTokens.length).clamp(0.0, 1.0);
}

/// দুটি টেক্সটের Jaccard টোকেন-সদৃশতা — ডুপ্লিকেট মেমরি শনাক্তে ব্যবহৃত।
double similarity(String a, String b) {
  final ta = memoryQueryTokens(a);
  final tb = memoryQueryTokens(b);
  if (ta.isEmpty || tb.isEmpty) return 0.0;
  final inter = ta.intersection(tb).length;
  final union = ta.union(tb).length;
  return inter / union;
}

/// টায়ার্ড কনটেক্সট ফরম্যাটার — সব মেমরির L0 index + টপ এন্ট্রির L1 overview।
/// Pure ফাংশন — ইউনিট টেস্টযোগ্য।
String formatTieredMemories(
  List<MemoryEntry> entries, {
  int overviewCount = 5,
}) {
  if (entries.isEmpty) return '';
  final buf = StringBuffer()
    ..writeln('[MEMORY INDEX (L0)]');
  for (final e in entries) {
    buf.writeln('- (id=${e.id}, ${e.category}, importance ${e.importance}/5) '
        '${e.l0.isEmpty ? e.title : e.l0}');
  }
  final tops = entries.take(overviewCount).toList();
  if (tops.isNotEmpty) {
    buf
      ..writeln()
      ..writeln('[TOP MEMORY OVERVIEWS (L1)]');
    for (final e in tops) {
      buf.writeln('#${e.id} ${e.title}');
      if (e.l1.isNotEmpty) buf.writeln(e.l1);
    }
  }
  buf
    ..writeln()
    ..writeln('(Full details of any memory: call memory_read with its id or query.)');
  return buf.toString().trim();
}

/// স্মার্ট মেমরি ম্যানেজার: Drift DB-তে tiered (L0/L1/L2) মেমরি রাখে,
/// প্রতিটি সেভের markdown কপিও ডিস্কে sync করে। নিয়ম: এখানে কখনো
/// গোপন তথ্য (API key) রাখা হয় না।
class MemoryManager {
  MemoryManager(this._db, {Directory? dirOverride}) : _dirOverride = dirOverride;

  final AppDatabase _db;
  final Directory? _dirOverride;
  Directory? _dir;

  Future<Directory> dir() async {
    final existing = _dir;
    if (existing != null) return existing;
    if (_dirOverride != null) {
      if (!_dirOverride.existsSync()) _dirOverride.createSync(recursive: true);
      _dir = _dirOverride;
      return _dir!;
    }
    final docs = await getApplicationDocumentsDirectory();
    final d = Directory(p.join(docs.path, 'memory'));
    if (!d.existsSync()) d.createSync(recursive: true);
    _dir = d;
    return d;
  }

  MemoryEntry _toEntry(Memory row) => MemoryEntry(
        id: row.id,
        title: row.title,
        category: row.category,
        l0: row.l0Index,
        l1: row.l1Overview,
        l2: row.l2Content,
        importance: row.importance,
        accessCount: row.accessCount,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );

  Future<List<MemoryEntry>> list() async {
    final rows = await (_db.select(_db.memories)
          ..orderBy([(m) => OrderingTerm.desc(m.updatedAt)]))
        .get();
    return [for (final r in rows) _toEntry(r)];
  }

  /// মেমরি সেভ + ডুপ্লিকেট merge: title বা L0 আগের এন্ট্রির সাথে খুব মিললে
  /// নতুন রো না বানিয়ে পুরোনোটা আপডেট হয় (কনটেন্ট জোড়া/বদল, বেশি importance থাকে)।
  Future<int> save({
    required String title,
    required String l2Content,
    String? l0,
    String? l1,
    String category = 'topic',
    int importance = 3,
  }) async {
    final now = DateTime.now();
    final existing = await list();
    MemoryEntry? match;
    for (final e in existing) {
      final dup = similarity(title, e.title) >= 0.6 ||
          (l0 != null && l0.isNotEmpty && similarity(l0, e.l0) >= 0.75);
      if (dup) {
        match = e;
        break;
      }
    }

    int id;
    if (match != null) {
      final existingEntry = match;
      final mergedL2 = similarity(l2Content, match.l2) >= 0.8
          ? l2Content
          : '${match.l2.trim()}\n\n- ${l2Content.trim()}'.trim();
      await (_db.update(_db.memories)
            ..where((m) => m.id.equals(existingEntry.id)))
          .write(MemoriesCompanion(
        category: Value(category),
        l0Index: Value(l0 ?? existingEntry.l0),
        l1Overview: Value(l1 ?? existingEntry.l1),
        l2Content: Value(mergedL2),
        importance: Value(math.max(importance, existingEntry.importance)),
        updatedAt: Value(now),
      ));
      id = existingEntry.id;
    } else {
      id = await _db.into(_db.memories).insert(MemoriesCompanion.insert(
            title: title,
            l0Index: l0 ?? title,
            l1Overview: Value(l1 ?? ''),
            l2Content: l2Content,
            category: Value(category),
            importance: Value(importance.clamp(1, 5)),
            updatedAt: Value(now),
          ));
    }
    await _syncMarkdown(id);
    return id;
  }

  /// একটি মেমরির পুরো L2 কনটেন্ট — access_count বাড়ে (last-used ট্র্যাকিং)।
  Future<String> readFull(int id) async {
    final row = await (_db.select(_db.memories)..where((m) => m.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return '';
    await (_db.update(_db.memories)..where((m) => m.id.equals(id))).write(
      MemoriesCompanion(
        accessCount: Value(row.accessCount + 1),
        updatedAt: Value(DateTime.now()),
      ),
    );
    return row.l2Content;
  }

  /// হাইব্রিড র‍্যাঙ্ক করা টায়ার্ড কনটেক্সট — PromptAssembler-এ যায়।
  /// যেগুলো ফেরত যায় তাদের accessCount বাড়ে।
  Future<String> retrieve(String query, {int topK = 8}) async {
    final tokens = memoryQueryTokens(query);
    final now = DateTime.now();
    final scored = <(double, MemoryEntry)>[];
    for (final e in await list()) {
      final hay = '${e.l0} ${e.l1} ${e.l2}';
      final relevance = relevanceScore(tokens, e.title, hay);
      if (relevance <= 0) continue;
      final s = scoreMemory(
        queryTokens: tokens,
        title: e.title,
        haystack: hay,
        importance: e.importance,
        accessCount: e.accessCount,
        updatedAt: e.updatedAt,
        now: now,
      );
      scored.add((s, e));
    }
    scored.sort((a, b) => b.$1.compareTo(a.$1));
    final top = scored.take(topK).map((s) => s.$2).toList();
    for (final e in top) {
      await (_db.update(_db.memories)..where((m) => m.id.equals(e.id))).write(
        MemoriesCompanion(accessCount: Value(e.accessCount + 1)),
      );
    }
    return formatTieredMemories(top);
  }

  /// র‍্যাঙ্কিং ছাড়াই সাজানো এন্ট্রি লিস্ট (টেস্ট/UI-র জন্য)।
  Future<List<(double, MemoryEntry)>> rank(String query, {int topK = 8}) async {
    final tokens = memoryQueryTokens(query);
    final now = DateTime.now();
    final scored = <(double, MemoryEntry)>[];
    for (final e in await list()) {
      scored.add((
        scoreMemory(
          queryTokens: tokens,
          title: e.title,
          haystack: '${e.l0} ${e.l1} ${e.l2}',
          importance: e.importance,
          accessCount: e.accessCount,
          updatedAt: e.updatedAt,
          now: now,
        ),
        e,
      ));
    }
    scored.sort((a, b) => b.$1.compareTo(a.$1));
    return scored.take(topK).toList();
  }

  Future<void> delete(int id) async {
    await (_db.delete(_db.memories)..where((m) => m.id.equals(id))).go();
    final file = File(p.join((await dir()).path, 'memory-$id.md'));
    if (file.existsSync()) await file.delete();
  }

  Future<void> clearAll() async {
    await _db.delete(_db.memories).go();
    final d = await dir();
    if (d.existsSync()) {
      for (final f in d.listSync().whereType<File>()) {
        if (p.basename(f.path).startsWith('memory-')) await f.delete();
      }
    }
  }

  /// DB এন্ট্রির markdown কপি ডিস্কে sync (two-way parity, human-readable)।
  Future<void> _syncMarkdown(int id) async {
    final row = await (_db.select(_db.memories)..where((m) => m.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return;
    final d = await dir();
    final file = File(p.join(d.path, 'memory-$id.md'));
    await file.writeAsString(
      '---\ntitle: ${row.title}\ncategory: ${row.category}\n'
      'importance: ${row.importance}\n---\n\n${row.l2Content}\n',
    );
  }

  /// পুরোনো (v1) markdown ফাইল থেকে আমদানি — একবারই চালানোর মতো।
  Future<void> importLegacyMarkdown() async {
    final d = await dir();
    if (!d.existsSync()) return;
    final titles = await list().then((l) => l.map((e) => e.title.toLowerCase()).toSet());
    for (final f in d.listSync().whereType<File>()) {
      if (!f.path.endsWith('.md')) continue;
      if (p.basename(f.path).startsWith('memory-')) continue;
      final content = await f.readAsString();
      if (content.trim().isEmpty) continue;
      final title = p.basenameWithoutExtension(f.path);
      if (titles.contains(title.toLowerCase())) continue;
      await save(title: title, l2Content: content, category: 'topic');
    }
  }
}
