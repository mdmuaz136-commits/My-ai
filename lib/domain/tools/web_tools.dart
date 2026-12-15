import 'dart:convert';

import 'package:dio/dio.dart';

import 'tool.dart';

/// web_search — DuckDuckGo HTML এন্ডপয়েন্ট (কী লাগে না), safe।
class WebSearchTool extends AgentTool {
  WebSearchTool({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  @override
  String get name => 'web_search';
  @override
  String get description =>
      'Search the web (DuckDuckGo). Returns a list of result titles + URLs.';
  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'query': {'type': 'string'},
        },
        'required': ['query'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final query = args['query'].toString();
    final res = await _dio.get<String>(
      'https://html.duckduckgo.com/html/',
      queryParameters: {'q': query},
      options: Options(headers: {'User-Agent': 'Mozilla/5.0 (SeekHunter)'}),
    );
    final html = res.data ?? '';
    final results = <String>[];
    final linkRe = RegExp(
      r'<a[^>]+class="result__a"[^>]+href="([^"]+)"[^>]*>([\s\S]*?)</a>',
    );
    for (final m in linkRe.allMatches(html).take(8)) {
      final url = _unwrapDdg(m.group(1)!);
      final title =
          m.group(2)!.replaceAll(RegExp(r'<[^>]+>'), '').trim();
      results.add('- $title — $url');
    }
    return results.isEmpty
        ? 'No results for "$query".'
        : results.join('\n');
  }

  /// DuckDuckGo রিডাইরেক্ট URL থেকে আসল URL বের করা।
  static String _unwrapDdg(String href) {
    final m = RegExp(r'uddg=([^&]+)').firstMatch(href);
    if (m == null) return href;
    return Uri.decodeComponent(m.group(1)!);
  }
}

/// web_fetch — পেজ নামিয়ে পাঠযোগ্য টেক্সট বানানো, safe।
class WebFetchTool extends AgentTool {
  WebFetchTool({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  @override
  String get name => 'web_fetch';
  @override
  String get description =>
      'Fetch a web page and return readable text (HTML tags stripped).';
  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'url': {'type': 'string'},
        },
        'required': ['url'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final url = args['url'].toString();
    final res = await _dio.get<String>(url,
        options: Options(
            headers: {'User-Agent': 'Mozilla/5.0 (SeekHunter)'},
            responseType: ResponseType.plain));
    return extractReadableText(res.data ?? '', maxChars: 8000);
  }

  /// HTML → টেক্সট (pure, টেস্টযোগ্য)। script/style বাদ, ট্যাগ বাদ।
  static String extractReadableText(String html, {int maxChars = 8000}) {
    var t = html
        .replaceAll(RegExp(r'<(script|style)[\s\S]*?</\1>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<(br|/p|/div|/li|/h[1-6]|/tr)[^>]*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), ' ');
    t = const HtmlUnescapeBasic().convert(t);
    t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n').replaceAll(RegExp(r'[ \t]{2,}'), ' ');
    t = t.trim();
    if (t.length > maxChars) {
      t = '${t.substring(0, maxChars)}\n…[truncated]';
    }
    return t;
  }
}

/// সাধারণ HTML entity আন-এস্কেপ (বাইরের ডিপেন্ডেন্সি ছাড়া)।
class HtmlUnescapeBasic {
  const HtmlUnescapeBasic();

  String convert(String input) {
    var t = input;
    final map = const {
      '&amp;': '&',
      '&lt;': '<',
      '&gt;': '>',
      '&quot;': '"',
      '&#39;': "'",
      '&apos;': "'",
      '&nbsp;': ' ',
    };
    for (final e in map.entries) {
      t = t.replaceAll(e.key, e.value);
    }
    // সংখ্যাযুক্ত entity: &#x27; / &#8217;
    t = t.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      return utf8.decode([int.parse(m.group(1)!, radix: 16)],
          allowMalformed: true);
    });
    t = t.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      return utf8.decode([int.parse(m.group(1)!)], allowMalformed: true);
    });
    return t;
  }
}
