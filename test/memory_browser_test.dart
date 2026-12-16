import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/data/db/database.dart';
import 'package:seek_hunter/domain/memory/memory_manager.dart';
import 'package:seek_hunter/domain/tools/browser_tools.dart';
import 'package:drift/native.dart';

void main() {
  group('BrowserPage.parse (DOM element extraction)', () {
    test('parses clean JSON payload', () {
      const payload = '{"title":"Example","url":"https://example.com",'
          '"text":"Hello world body","elements":['
          '{"i":1,"tag":"button","label":"Sign in","x":100,"y":200,'
          '"href":null,"clickable":true,"editable":false},'
          '{"i":2,"tag":"input","label":"Search...","x":300,"y":250,'
          '"href":null,"clickable":false,"editable":true}]}';
      final page = BrowserPage.parse(payload);
      expect(page.title, 'Example');
      expect(page.url, 'https://example.com');
      expect(page.text, contains('Hello world'));
      expect(page.elements.length, 2);
      expect(page.elements[0].tag, 'button');
      expect(page.elements[0].label, 'Sign in');
      expect(page.elements[0].x, 100);
      expect(page.elements[0].y, 200);
    });

    test('parses Android WebView quoted-JSON envelope', () {
      const inner =
          '{"title":"T","url":"https://x.test","text":"body","elements":[]}';
      final page = BrowserPage.parse(jsonEncode(inner));
      expect(page.title, 'T');
      expect(page.elements, isEmpty);
    });

    test('renderedElements formats numbered lines with coordinates', () {
      const payload = '{"title":"T","url":"u","text":"b","elements":['
          '{"i":1,"tag":"a","label":"Next page","x":40,"y":80,'
          '"href":"https://x.test/next","clickable":true,"editable":false},'
          '{"i":2,"tag":"input","label":"Email","x":10,"y":90,'
          '"href":null,"clickable":false,"editable":true}]}';
      final page = BrowserPage.parse(payload);
      final lines = page.renderedElements();
      expect(lines, contains('[0] <a href> Next page'));
      expect(lines, contains('(40,80)'));
      expect(lines, contains('https://x.test/next'));
      expect(lines, contains('[1] <input> Email'));
      expect(lines, contains('(10,90)'));
    });

    test('tolerates malformed JSON', () {
      final page = BrowserPage.parse('not json at all {');
      expect(page.elements, isEmpty);
    });
  });

  group('Memory scoring', () {
    final now = DateTime(2026, 12, 16);
    final tokens = memoryQueryTokens('User prefers dark theme in Flutter');

    test('query token extraction keeps English and Bengali words', () {
      final t = memoryQueryTokens('আমি চাই dark theme, খুব important!');
      expect(t, contains('dark'));
      expect(t, contains('theme'));
      expect(t, contains('আমি'));
      expect(t.contains('চাই'), isTrue);
    });

    test('relevance is 1.0 when all tokens hit', () {
      final s = relevanceScore(tokens, 'dark theme preference',
          'user prefers dark theme in flutter apps');
      expect(s, 1.0);
    });

    test('relevance is 0.0 when nothing matches', () {
      final s = relevanceScore(tokens, 'cooking recipes', 'pasta pizza');
      expect(s, 0.0);
    });

    test('recent + important memory outranks old + weak one', () {
      final recent = scoreMemory(
        queryTokens: tokens,
        title: 'dark theme',
        haystack: 'user prefers dark theme',
        importance: 5,
        accessCount: 10,
        updatedAt: now.subtract(const Duration(hours: 2)),
        now: now,
      );
      final old = scoreMemory(
        queryTokens: tokens,
        title: 'dark theme',
        haystack: 'user prefers dark theme',
        importance: 1,
        accessCount: 0,
        updatedAt: now.subtract(const Duration(days: 120)),
        now: now,
      );
      expect(recent, greaterThan(old));
    });

    test('recency decay: same memory, older timestamp scores lower', () {
      final fresh = scoreMemory(
        queryTokens: tokens,
        title: 't',
        haystack: 'dark theme',
        importance: 3,
        accessCount: 0,
        updatedAt: now,
        now: now,
      );
      final stale = scoreMemory(
        queryTokens: tokens,
        title: 't',
        haystack: 'dark theme',
        importance: 3,
        accessCount: 0,
        updatedAt: now.subtract(const Duration(days: 90)),
        now: now,
      );
      expect(fresh, greaterThan(stale));
    });

    test('similarity detects duplicate memories', () {
      expect(
        similarity('User prefers dark theme', 'user prefers dark theme!'),
        greaterThanOrEqualTo(0.6),
      );
      expect(
        similarity('User prefers dark theme', 'office meeting notes'),
        lessThan(0.3),
      );
    });
  });

  group('Tiered memory formatting', () {
    test('empty list yields empty string', () {
      expect(formatTieredMemories(const []), '');
    });

    test('index lists all entries, overviews limited, mentions memory_read',
        () {
      MemoryEntry entry(int id, String l0, String l1) => MemoryEntry(
            id: id,
            title: 't$id',
            category: 'preference',
            l0: l0,
            l1: l1,
            l2: 'full content $id',
            importance: 4,
            accessCount: 2,
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 12, 1),
          );
      final entries = List.generate(7, (i) => entry(i + 1, 'fact $i', 'gist $i'));
      final out = formatTieredMemories(entries);
      expect(out, contains('[MEMORY INDEX (L0)]'));
      for (var i = 1; i <= 7; i++) {
        expect(out, contains('id=$i'));
      }
      expect(out, contains('[TOP MEMORY OVERVIEWS (L1)]'));
      expect(out, contains('gist 1'));
      expect(out, isNot(contains('gist 6')));
      expect(out, contains('memory_read'));
    });
  });

  group('MemoryManager (in-memory DB)', () {
    late AppDatabase db;
    late MemoryManager memory;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      memory = MemoryManager(db, dirOverride: Directory.systemTemp);
    });

    tearDown(() async => db.close());

    test('save + retrieve returns tiered context for matching query', () async {
      await memory.save(
        title: 'Dark theme preference',
        l0: 'User prefers dark theme',
        l1: 'User always wants dark theme UI in apps.',
        l2Content: 'User prefers dark theme in Flutter apps, never light mode.',
        category: 'preference',
        importance: 5,
      );
      final out = await memory.retrieve('what theme does the user prefer?');
      expect(out, contains('Dark theme preference'));
      expect(out, contains('memory_read'));
    });

    test('retrieve returns empty for unrelated query', () async {
      await memory.save(
          title: 'Coffee', l0: 'likes coffee', l2Content: 'likes coffee');
      final out = await memory.retrieve('quantum physics equations');
      expect(out, '');
    });

    test('duplicate save merges instead of creating a new row', () async {
      await memory.save(
          title: 'User prefers Bengali replies', l2Content: 'Bengali replies');
      await memory.save(
          title: 'user prefers bengali replies', l2Content: 'always Bengali');
      final list = await memory.list();
      expect(list.length, 1);
      expect(list.single.l2, contains('always Bengali'));
    });

    test('readFull returns L2 and bumps accessCount', () async {
      final id = await memory.save(
          title: 'API notes', l2Content: 'project uses REST', importance: 4);
      await memory.readFull(id);
      final entry = (await memory.list()).single;
      expect(entry.l2, 'project uses REST');
      expect(entry.accessCount, 1);
    });

    test('delete removes the entry', () async {
      final id =
          await memory.save(title: 'temp note', l2Content: 'to be removed');
      await memory.delete(id);
      expect(await memory.list(), isEmpty);
    });
  });
}
