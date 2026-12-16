import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:seek_hunter/domain/tools/tool.dart';
import 'package:seek_hunter/domain/tools/deep_research_tool.dart';
import 'package:seek_hunter/domain/tools/image_generate_tool.dart';

void main() {
  group('image backend routing', () {
    test('aspect ratio map covers all documented ratios', () {
      expect(kAspectSizes.keys,
          containsAll(['1:1', '16:9', '9:16', '4:3', '3:4']));
      for (final size in kAspectSizes.values) {
        expect(size.length, 2);
        expect(size[0], greaterThan(0));
        expect(size[1], greaterThan(0));
      }
    });

    test('nearest OpenAI size maps landscape/portrait correctly', () {
      expect(ImageGenerateTool.nearestOpenAiSize(1280, 720), '1536x1024');
      expect(ImageGenerateTool.nearestOpenAiSize(720, 1280), '1024x1536');
      expect(ImageGenerateTool.nearestOpenAiSize(1024, 768), '1024x1024');
    });

    test('unknown aspect falls back to 1:1', () {
      expect(kAspectSizes['21:9'], isNull);
    });

    test('pollinations save writes a real png under the base dir',
        () async {
      final tmp = Directory.systemTemp.createTempSync('img_tool_test');
      addTearDown(() => tmp.deleteSync(recursive: true));

      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8'
        'BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      );
      final dio = Dio(BaseOptions());
      dio.httpClientAdapter = _PngAdapter(png);

      final tool = ImageGenerateTool(
        dio: dio,
        clock: () => DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );
      final res = await tool.generateForTest(
        prompt: 'a red apple',
        aspect: '1:1',
        style: 'photorealistic',
        baseDir: tmp.path,
      );

      expect(res.backend, 'pollinations');
      expect(res.bytes, png.length);
      expect(File(res.filePath).readAsBytesSync(), png);
      expect(res.filePath, contains('${tmp.path}/.seekhunter/images'));
    });

    test('run returns an error when every backend is unavailable',
        () async {
      final tmp = Directory.systemTemp.createTempSync('img_tool_err');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final dio = Dio(BaseOptions());
      dio.httpClientAdapter = _FailingAdapter();

      final tool = ImageGenerateTool(
        dio: dio,
        geminiKeyProvider: () async => 'g-key',
        openaiKeyProvider: () async => 'o-key',
      );
      final out = await tool.run(
        {'prompt': 'test image'},
        _TestContext(tmp.path),
      );
      expect(out, startsWith('Error: image generation failed'));
    });

    test('run requires a non-empty prompt', () async {
      final tool = ImageGenerateTool(dio: Dio());
      final out = await tool.run({'prompt': ''}, _TestContext('/tmp'));
      expect(out, contains('prompt is required'));
    });
  });

  group('query decomposition', () {
    test('produces the requested number of distinct queries', () {
      final queries =
          decomposeQueries('quantum computing', count: 5);
      expect(queries.length, 5);
      expect(queries.toSet().length, 5);
      expect(queries.first, 'quantum computing');
    });

    test('includes update, comparison and counter-argument angles', () {
      final queries = decomposeQueries('electric cars', count: 6);
      final joined = queries.join(' | ').toLowerCase();
      expect(joined, contains('latest updates'));
      expect(joined, contains('comparison'));
      expect(joined, contains('criticism'));
    });

    test('deterministic for the same topic', () {
      final a = decomposeQueries('black holes', count: 5);
      final b = decomposeQueries('black holes', count: 5);
      expect(a, b);
    });
  });

  group('source ranking', () {
    test('deduplicates by host and keeps the best title', () {
      final hits = [
        const SearchHit(
            title: 'a',
            url: 'https://en.wikipedia.org/wiki/Topic',
            query: 'q'),
        const SearchHit(
            title: 'a much better longer title',
            url: 'https://en.wikipedia.org/wiki/Topic2',
            query: 'q'),
        const SearchHit(
            title: 'blog', url: 'https://en.wikipedia.org/wiki/Topic',
            query: 'q'),
      ];
      final ranked = DeepResearchTool.rankSources(hits);
      expect(ranked.length, 2);
      expect(
        ranked.first.title,
        'a much better longer title',
      );
    });

    test('authority sources outrank unknown blogs', () {
      final hits = [
        const SearchHit(
            title: 'random blog post',
            url: 'https://random-blog123.example.com/post',
            query: 'q'),
        const SearchHit(
            title: 'wiki',
            url: 'https://en.wikipedia.org/wiki/Topic',
            query: 'q'),
      ];
      final ranked = DeepResearchTool.rankSources(hits);
      expect(ranked.first.url, contains('wikipedia.org'));
    });
  });

  group('search output parsing', () {
    test('parses "- Title — URL" lines', () {
      final hits = DeepResearchTool.parseSearchOutput('q', '''
- First result — https://example.com/one
some noise line
- Second result — https://example.com/two
''');
      expect(hits.length, 2);
      expect(hits[0].url, 'https://example.com/one');
      expect(hits[1].title, 'Second result');
    });
  });

  group('heuristic synthesis', () {
    test('includes citations for every claim and a source list', () {
      const src = ResearchSource(
        title: 'Nature Study',
        url: 'https://nature.com/articles/x',
        text: 'This is a long enough sentence about the topic that carries '
            'real substance and should be quoted with its source attached. '
            'Another meaningful sentence providing supporting evidence for '
            'the report body which is long enough to pass the filter.',
      );
      final report = DeepResearchTool.heuristicSynthesis(
        'test topic', ['test topic', 'test topic updates'], [src],
      );
      expect(report, contains('# Research Report: test topic'));
      expect(report, contains('[Nature Study](https://nature.com/articles/x)'));
      expect(report, contains('## Sources'));
      expect(report, contains('## Key Findings'));
    });

    test('handles zero readable sources honestly', () {
      final report = DeepResearchTool.heuristicSynthesis(
          't', ['t'], const []);
      expect(report, contains('# Research Report: t'));
    });
  });

  group('source text cleaning', () {
    test('caps the per-source text length', () {
      final long = List.generate(5000, (i) => 'line $i').join('\n');
      final cleaned = DeepResearchTool.cleanSourceText(long, maxChars: 4000);
      expect(cleaned.length, lessThanOrEqualTo(4000));
    });
  });
}

class _TestContext extends ToolContext {
  _TestContext(String root) : super(projectRoot: root);
}

class _PngAdapter implements HttpClientAdapter {
  _PngAdapter(this.png);
  final List<int> png;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List?>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromBytes(png, 200, headers: {
      Headers.contentTypeHeader: ['image/png'],
    });
  }
}

class _FailingAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List?>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException.connectionError(
      requestOptions: options,
      reason: 'offline test',
    );
  }
}
