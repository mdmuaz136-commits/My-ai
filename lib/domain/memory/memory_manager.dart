import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// মেমরি ম্যানেজার (§8): লোকাল markdown ফাইল।
/// নিয়ম: এখানে কখনো গোপন তথ্য (API key) রাখা হয় না।
class MemoryManager {
  Directory? _dir;

  Future<Directory> dir() async {
    final existing = _dir;
    if (existing != null) return existing;
    final docs = await getApplicationDocumentsDirectory();
    final d = Directory(p.join(docs.path, 'memory'));
    if (!d.existsSync()) d.createSync(recursive: true);
    _dir = d;
    return d;
  }

  Future<List<File>> files() async {
    final d = await dir();
    if (!d.existsSync()) return [];
    return d
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.md'))
        .toList()
      ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
  }

  Future<String> read(String fileName) async {
    final d = await dir();
    final file = File(p.join(d.path, _safeName(fileName)));
    if (!file.existsSync()) return '';
    return file.readAsString();
  }

  Future<void> write(String fileName, String content) async {
    final d = await dir();
    final file = File(p.join(d.path, _safeName(fileName)));
    await file.writeAsString(content);
  }

  Future<void> delete(String fileName) async {
    final d = await dir();
    final file = File(p.join(d.path, _safeName(fileName)));
    if (file.existsSync()) await file.delete();
  }

  Future<void> clearAll() async {
    for (final f in await files()) {
      await f.delete();
    }
  }

  /// সহজ top-K রিট্রিভাল: কীওয়ার্ড স্কোরিং (M9-এ ভেক্টর সার্চ যোগ হতে পারে)।
  Future<String> retrieve(String query, {int topK = 5}) async {
    final keywords = query
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9\u0980-\u09FF]+'))
        .where((w) => w.length > 2)
        .toSet();
    final scored = <(int, String)>[];
    for (final f in await files()) {
      final text = await f.readAsString();
      final lower = text.toLowerCase();
      var score = 0;
      for (final k in keywords) {
        score += lower.split(k).length - 1;
      }
      if (score > 0) scored.add((score, text));
    }
    scored.sort((a, b) => b.$1.compareTo(a.$1));
    return scored.take(topK).map((s) => s.$2).join('\n---\n');
  }

  static String _safeName(String name) {
    final n = p.basename(name);
    return n.endsWith('.md') ? n : '$n.md';
  }
}
