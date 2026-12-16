import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/domain/audio/tts_service.dart';
import 'package:seek_hunter/domain/tools/chart_tool.dart';

void main() {
  group('Chart data validation', () {
    final series = [ChartSeries(name: 'Sales', values: [10, 20, 30])];

    test('accepts a valid bar chart', () {
      expect(
        validateChartData(
            type: 'bar', labels: ['Jan', 'Feb', 'Mar'], series: series),
        isNull,
      );
    });

    test('rejects unknown type', () {
      expect(
        validateChartData(type: 'hologram', labels: ['a'], series: series),
        contains('Unknown chart type'),
      );
    });

    test('rejects label/value count mismatch', () {
      expect(
        validateChartData(
            type: 'line', labels: ['Jan', 'Feb'], series: series),
        contains('counts must match'),
      );
    });

    test('pie accepts only one series', () {
      expect(
        validateChartData(
            type: 'pie',
            labels: ['a', 'b'],
            series: [series.first, series.first]),
        contains('exactly one series'),
      );
    });

    test('grouped_bar needs two series', () {
      expect(
        validateChartData(type: 'grouped_bar', labels: ['a', 'b'], series: series),
        contains('at least 2 series'),
      );
    });

    test('rejects NaN values', () {
      final bad = [
        ChartSeries(name: 'x', values: [double.nan, 1]),
      ];
      expect(
        validateChartData(type: 'bar', labels: ['a', 'b'], series: bad),
        contains('NaN'),
      );
    });
  });

  group('Matplotlib script builder', () {
    test('bar chart script contains data, Agg backend and output path', () {
      final script = buildMatplotlibScript(
        type: 'bar',
        title: 'Monthly "Sales"',
        labels: ['Jan', 'Feb'],
        series: [ChartSeries(name: 'Sales', values: [10.5, 20])],
        dark: true,
        dataLabels: true,
        outPath: '/tmp/chart.png',
      );
      expect(script, contains("matplotlib.use('Agg')"));
      expect(script, contains("savefig(\"/tmp/chart.png\""));
      expect(script, contains('10.500000'));
      expect(script, contains(r'Monthly \"Sales\"'));
    });

    test('pie script draws a donut circle', () {
      final script = buildMatplotlibScript(
        type: 'donut',
        title: 'Share',
        labels: ['a', 'b'],
        series: [ChartSeries(name: 's', values: [1, 2])],
        dark: false,
        dataLabels: true,
        outPath: '/tmp/p.png',
      );
      expect(script, contains('Circle((0, 0), 0.55'));
    });
  });

  group('Markdown-to-speech cleaning', () {
    test('strips headings, bold, links and inline code', () {
      final out = cleanMarkdownForSpeech(
          '### **Important** note\nSee [the docs](https://example.com/x) '
          'and `run_tests`.');
      expect(out, contains('Important note'));
      expect(out, contains('See the docs'));
      expect(out, contains('run_tests'));
      expect(out.contains('#'), isFalse);
      expect(out.contains('**'), isFalse);
      expect(out.contains('https://'), isFalse);
      expect(out.contains('['), isFalse);
    });

    test('replaces code blocks with a skipped marker', () {
      final out = cleanMarkdownForSpeech(
          'Before.\n```dart\nvoid main() { print("hi"); }\n```\nAfter.');
      expect(out, contains('Code block skipped.'));
      expect(out.contains('void main'), isFalse);
      expect(out, contains('After.'));
    });

    test('drops table rows and images', () {
      final out = cleanMarkdownForSpeech(
          '| Col A | Col B |\n|---|---|\n| 1 | 2 |\n\n![logo](img.png) Text');
      expect(out.contains('|'), isFalse);
      expect(out, contains('Text'));
    });
  });

  group('Speech segments (bn/en auto switch)', () {
    test('Bengali and English sentences split into separate segments', () {
      final segments = buildSpeechSegments(
          'আমি বাংলায় কথা বলি। But this sentence is English. আবার বাংলা।');
      expect(segments.first.lang, 'bn-BD');
      expect(segments[1].lang, 'en-US');
      expect(segments.last.lang, 'bn-BD');
      expect(segments.length, 3);
    });

    test('consecutive same-language sentences merge into one segment', () {
      final segments = buildSpeechSegments(
          'First sentence. Second sentence. Third one!');
      expect(segments.length, 1);
      expect(segments.single.parts.length, 3);
    });

    test('pure Bengali detection', () {
      expect(isBengaliText('এটি বাংলা বাক্য।'), isTrue);
      expect(isBengaliText('This is English.'), isFalse);
    });
  });
}
