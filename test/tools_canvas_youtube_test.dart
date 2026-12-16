import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:seek_hunter/domain/tools/tool.dart';
import 'package:seek_hunter/domain/tools/canvas_tool.dart';
import 'package:seek_hunter/domain/tools/youtube_tool.dart';

void main() {
  group('canvas versioning', () {
    late Directory tmp;
    late CanvasStore store;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('canvas_test');
      store = CanvasStore(baseDir: tmp.path);
    });

    tearDown(() => tmp.deleteSync(recursive: true));

    test('first save creates v1 with a manifest', () {
      final v = store.saveVersion(
        id: 'canvas_a',
        title: 'Calculator',
        html: '<h1>v1</h1>',
      );
      expect(v.version, 1);
      expect(store.readHtml(v), '<h1>v1</h1>');
      expect(File(v.filePath).existsSync(), isTrue);
      expect(v.filePath, contains('/.seekhunter/canvas/canvas_a/v1.html'));
    });

    test('each update bumps the version and keeps history', () {
      store.saveVersion(id: 'canvas_a', title: 'T', html: 'one');
      store.saveVersion(id: 'canvas_a', title: 'T', html: 'two');
      final v3 = store.saveVersion(id: 'canvas_a', title: 'T', html: 'three');
      expect(v3.version, 3);
      final all = store.versions('canvas_a');
      expect(all.length, 3);
      expect(store.readHtml(all[0]), 'one');
      expect(store.readHtml(all[2]), 'three');
      expect(store.latestVersion('canvas_a')!.version, 3);
    });

    test('separate artifacts have independent versions', () {
      store.saveVersion(id: 'a', title: 'A', html: 'x');
      final b = store.saveVersion(id: 'b', title: 'B', html: 'y');
      expect(b.version, 1);
    });

    test('newId produces unique ids', () {
      final a = CanvasStore.newId('demo');
      final b = CanvasStore.newId('demo');
      expect(a, startsWith('canvas_'));
      expect(a, isNot(b));
    });

    test('corrupt manifest degrades to empty, not crash', () {
      Directory('${tmp.path}/.seekhunter/canvas/broken')
          .createSync(recursive: true);
      File('${tmp.path}/.seekhunter/canvas/broken/manifest.json')
          .writeAsStringSync('not json');
      expect(store.versions('broken'), isEmpty);
      final v = store.saveVersion(id: 'broken', title: 'T', html: 'x');
      expect(v.version, 1);
    });
  });

  group('canvas tool run', () {
    test('creates an artifact and emits a parseable marker', () async {
      final tmp = Directory.systemTemp.createTempSync('canvas_tool');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final tool = CanvasTool(clock: () => DateTime(2025));
      final out = await tool.run(
        {'title': 'Pomodoro', 'html': '<html><body>hi</body></html>'},
        _Ctx(tmp.path),
      );
      expect(out, contains('CANVAS ARTIFACT: '));
      expect(out, contains(' v1 '));
      expect(out, contains('| title: Pomodoro'));
      final match = RegExp(r'CANVAS ARTIFACT: (\S+) v(\d+) (\S+)').firstMatch(out)!;
      expect(File(match.group(3)!).existsSync(), isTrue);
    });

    test('update with artifact_id creates v2', () async {
      final tmp = Directory.systemTemp.createTempSync('canvas_tool2');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final tool = CanvasTool();
      final out1 = await tool.run(
          {'title': 'T', 'html': 'a'}, _Ctx(tmp.path));
      final id = RegExp(r'CANVAS ARTIFACT: (\S+)').firstMatch(out1)!.group(1)!;
      final out2 = await tool.run(
          {'title': 'T', 'html': 'b', 'artifact_id': id}, _Ctx(tmp.path));
      expect(out2, contains(' v2 '));
    });

    test('validates required args', () async {
      final tool = CanvasTool();
      expect(await tool.run({'html': 'x'}, _Ctx('/tmp')),
          contains('title is required'));
      expect(await tool.run({'title': 'T'}, _Ctx('/tmp')),
          contains('html is required'));
    });
  });

  group('youtube parsing', () {
    test('extracts video ids from many URL shapes', () {
      expect(extractVideoId('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
          'dQw4w9WgXcQ');
      expect(extractVideoId('https://youtu.be/dQw4w9WgXcQ?t=42'),
          'dQw4w9WgXcQ');
      expect(
          extractVideoId('https://www.youtube.com/shorts/abcdefghijk'), 'abcdefghijk');
      expect(extractVideoId('dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(extractVideoId('not a youtube link'), isNull);
    });

    test('extractPlayerResponse finds the balanced JSON object', () {
      const html = '<script>var x = 1; ytInitialPlayerResponse = '
          '{"videoDetails":{"title":"Test \\"quoted\\" video","lengthSeconds":'
          '"213"},"captions":null};</script>';
      final player = extractPlayerResponse(html);
      expect(player, isNotNull);
      expect(player!['videoDetails']['title'], 'Test "quoted" video');
      expect(player['videoDetails']['lengthSeconds'], '213');
    });

    test('extractPlayerResponse returns null when marker absent', () {
      expect(extractPlayerResponse('<html>nothing here</html>'), isNull);
    });

    test('extractMetadata formats duration as MM:SS / H:MM:SS', () {
      final meta = extractMetadata({
        'videoDetails': {
          'title': 'My Video',
          'author': 'Channel',
          'lengthSeconds': '3675',
          'shortDescription': 'desc',
        },
      });
      expect(meta['title'], 'My Video');
      expect(meta['channel'], 'Channel');
      expect(meta['duration'], '1:01:15');
      expect(meta['durationSeconds'], '3675');
    });

    test('extractChapters parses ordered timestamped lines', () {
      const desc = '''
Intro
00:00 Welcome
01:30 Setup — how to begin
12:05 Deep dive: advanced usage
2:05:10 Wrap up
''';
      final chapters = extractChapters(desc);
      expect(chapters.length, 4);
      expect(chapters.first.label, 'Welcome');
      expect(chapters.first.startSeconds, 0);
      expect(chapters.last.startSeconds, 7510);
      expect(formatTimestamp(chapters.last.startSeconds), '2:05:10');
    });

    test('extractChapters ignores unstructured text (<3 items)', () {
      expect(extractChapters('one 0:01 x\ntwo 0:02 y'), isEmpty);
      expect(extractChapters('no timestamps at all'), isEmpty);
    });

    test('pickCaptionTrack prefers bn > manual en > auto', () {
      final player = {
        'captions': {
          'playerCaptionsTracklistRenderer': {
            'captionTracks': [
              {
                'baseUrl': 'https://x/auto',
                'languageCode': 'en',
                'kind': 'asr',
                'name': {'simpleText': 'English (auto)'},
              },
              {
                'baseUrl': 'https://x/bn',
                'languageCode': 'bn',
                'name': {'simpleText': 'বাংলা'},
              },
              {
                'baseUrl': 'https://x/en',
                'languageCode': 'en',
                'name': {'simpleText': 'English'},
              },
            ],
          },
        },
      };
      final track = pickCaptionTrack(player, preferred: 'bn');
      expect(track!.baseUrl, 'https://x/bn');

      final en = pickCaptionTrack({
        'captions': {
          'playerCaptionsTracklistRenderer': {
            'captionTracks': [
              {
                'baseUrl': 'https://x/auto',
                'languageCode': 'en',
                'kind': 'asr',
                'name': {'simpleText': 'English (auto)'},
              },
              {
                'baseUrl': 'https://x/en',
                'languageCode': 'en',
                'name': {'simpleText': 'English'},
              },
            ],
          },
        },
      }, preferred: 'bn');
      expect(en!.baseUrl, 'https://x/en');
    });

    test('pickCaptionTrack returns null with no captions', () {
      expect(pickCaptionTrack({'captions': null}), isNull);
    });

    test('parseJson3Transcript produces [MM:SS] lines and dedupes', () {
      final body = jsonEncode({
        'events': [
          {
            'tStartMs': 0,
            'segs': [
              {'utf8': 'Hello'},
              {'utf8': ' world'},
            ],
          },
          {
            'tStartMs': 65000,
            'segs': [
              {'utf8': 'Second line'},
            ],
          },
          {
            'tStartMs': 65000,
            'segs': [
              {'utf8': 'Second line'},
            ],
          },
          {'tStartMs': 70000, 'segs': []},
        ],
      });
      final lines = parseJson3Transcript(body);
      expect(lines.length, 2);
      expect(lines[0].rendered, '[0:00] Hello world');
      expect(lines[1].rendered, '[1:05] Second line');
    });

    test('parseTimedTextXml fallback works', () {
      const xml = '<transcript><text start="12.4">First &amp; one</text>'
          '<text start="75.0"><b>Bold</b> second</text></transcript>';
      final lines = parseTimedTextXml(xml);
      expect(lines.length, 2);
      expect(lines[0].rendered, '[0:12] First & one');
      expect(lines[1].rendered, '[1:15] Bold second');
    });

    test('timestamp round-trips', () {
      expect(parseTimestamp('1:05'), 65);
      expect(parseTimestamp('2:05:10'), 7510);
      expect(formatTimestamp(65), '1:05');
      expect(formatTimestamp(7510), '2:05:10');
    });
  });
}

class _Ctx extends ToolContext {
  _Ctx(String root) : super(projectRoot: root);
}
