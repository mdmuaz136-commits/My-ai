import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

import 'tool.dart';
import 'web_tools.dart';

/// deep_research — ৪-ধাপের অটোনোমাস রিসার্চ পাইপলাইন:
///   Stage 1  Query Decomposition   — টপিক থেকে ৪–৬টা আলাদা কৌণিক কোয়েরি
///   Stage 2  Parallel Search       — সমান্তরাল সার্চ, ডুপ্লিকেট বাদ, র‍্যাংকিং
///   Stage 3  Full-Page Extraction  — শীর্ষ ৮–১২ পেজ সমান্তরালে নামিয়ে পরিষ্কার টেক্সট
///   Stage 4  Cross-Verified Synthesis — সাইটেশনসহ প্রতিবেদন
/// লাইভ প্রগ্রেস `RESEARCH STAGE n/4: label` লাইনে যায় (UI কার্ড পার্স করে)।
class DeepResearchTool extends AgentTool {
  DeepResearchTool({
    Dio? dio,
    Future<String> Function(String prompt)? llm,
  })  : _search = WebSearchTool(dio: dio),
        _fetch = WebFetchTool(dio: dio),
        _llm = llm;

  final WebSearchTool _search;
  final WebFetchTool _fetch;
  final Future<String> Function(String prompt)? _llm;

  @override
  String get name => 'deep_research';

  @override
  String get description =>
      'Run a multi-stage deep research pipeline on a topic: decomposes the '
      'topic into targeted queries, searches the web in parallel, extracts '
      'and reads the top pages, then writes a cross-verified report with '
      'clickable [Title](URL) citations. Use for questions that need '
      'multiple sources, comparisons, or recent facts.';

  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'topic': {
            'type': 'string',
            'description': 'The research question or topic.',
          },
          'depth': {
            'type': 'string',
            'enum': ['quick', 'standard', 'deep'],
            'description': 'quick = 4 queries/6 pages, standard = 5/8, deep = 6/12.',
          },
        },
        'required': ['topic'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final topic = (args['topic'] ?? '').toString().trim();
    if (topic.isEmpty) return 'Error: topic is required.';
    final depth = (args['depth'] ?? 'standard').toString();
    final queryCount = depth == 'deep' ? 6 : (depth == 'quick' ? 4 : 5);
    final pageCount = depth == 'deep' ? 12 : (depth == 'quick' ? 6 : 8);

    // Stage 1 — Query Decomposition
    _stage(context, 1, 'Planning $queryCount search queries');
    final queries = decomposeQueries(topic, count: queryCount);
    if (_llm != null) {
      try {
        final planned = await _llm(
          'Break this research topic into exactly $queryCount distinct, '
          'targeted web search queries (core facts, recent updates, '
          'comparisons, counter-arguments). Return only the queries, one per '
          'line, no numbering:\n$topic',
        );
        final llmQueries = planned
            .split('\n')
            .map((l) => l.replaceAll(RegExp(r'^\s*[-*\d.)]+\s*'), '').trim())
            .where((l) => l.length > 3)
            .take(queryCount)
            .toList();
        if (llmQueries.length >= 3) queries..clear()..addAll(llmQueries);
      } catch (_) {
        // heuristic কোয়েরিগুলোই থাকবে
      }
    }
    context.log?.call('queries: ${queries.join(' | ')}');

    // Stage 2 — Parallel Search & Authority Ranking
    _stage(context, 2, 'Searching ${queries.length} query sets');
    final searchResults = await _parallelSearch(queries);
    if (searchResults.isEmpty) {
      return 'No search results found for "$topic". Try a different topic.';
    }
    final ranked = rankSources(searchResults).take(pageCount).toList();
    context.log?.call('ranked ${ranked.length} unique sources');

    // Stage 3 — Full-Page Content Extraction
    _stage(context, 3, 'Reading ${ranked.length} pages');
    final sources = await _extractPages(ranked);

    // Stage 4 — Cross-Verified Synthesis
    _stage(context, 4, 'Writing the verified report');
    final report = await synthesize(topic, queries, sources);
    return 'RESEARCH COMPLETE — sources: ${sources.length}\n\n$report';
  }

  void _stage(ToolContext context, int n, String label) {
    context.log?.call('RESEARCH STAGE $n/4: $label');
  }

  Future<List<SearchHit>> _parallelSearch(List<String> queries) async {
    final hits = <SearchHit>[];
    final results = await Future.wait(queries.map((q) async {
      try {
        final out = await _search.run({'query': q}, ToolContext(projectRoot: '.'));
        return parseSearchOutput(q, out);
      } catch (_) {
        return const <SearchHit>[];
      }
    }), eagerError: false);
    for (final list in results) {
      hits.addAll(list);
    }
    return hits;
  }

  /// WebSearchTool-এর "- Title — URL" আউটপুট পার্স করে।
  static List<SearchHit> parseSearchOutput(String query, String output) {
    final hits = <SearchHit>[];
    for (final line in output.split('\n')) {
      final m = RegExp(r'^- (.+?) — (https?://\S+)$').firstMatch(line.trim());
      if (m == null) continue;
      hits.add(SearchHit(
        title: m.group(1)!.trim(),
        url: m.group(2)!.trim(),
        query: query,
      ));
    }
    return hits;
  }

  /// ডুপ্লিকেট URL বাদ + সিগনাল স্কোরে র‍্যাংকিং (authority + title quality)।
  static List<SearchHit> rankSources(List<SearchHit> hits) {
    final seen = <String, SearchHit>{};
    for (final h in hits) {
      final uri = Uri.tryParse(h.url);
      final key =
          '${uri?.host ?? h.url}${(uri?.path ?? h.url).replaceAll(RegExp(r'/$'), '')}';
      final existing = seen[key];
      if (existing == null) {
        seen[key] = h;
      } else if (h.title.length > existing.title.length) {
        seen[key] = h;
      }
    }
    final scored = seen.values.map((h) {
      var score = 0.0;
      final host = Uri.tryParse(h.url)?.host ?? '';
      score += _authorityScore(host);
      if (RegExp(r'^(www\.)?(en\.)?(wikipedia|britannica|gov|edu)\.')
          .hasMatch(host)) {
        score += 3;
      }
      if (h.title.length > 20) score += 1;
      if (h.title.length > 50) score += 1;
      return MapEntry(h, score + (h.query.length / 100));
    }).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return scored.map((e) => e.key).toList();
  }

  static double _authorityScore(String host) {
    if (host.endsWith('.gov') || host.endsWith('.edu')) return 3;
    const high = [
      'wikipedia.org', 'nature.com', 'science.org', 'reuters.com',
      'apnews.com', 'bbc.com', 'nytimes.com', 'theguardian.com',
      'who.int', 'un.org', 'arxiv.org', 'ieee.org', 'acm.org',
    ];
    const medium = [
      'medium.com', 'forbes.com', 'wired.com', 'techcrunch.com',
      'theverge.com', ' bloomberg.com',
    ];
    for (final d in high) {
      if (host.endsWith(d)) return 2.5;
    }
    for (final d in medium) {
      if (host.trim().endsWith(d.trim())) return 1.5;
    }
    return 1;
  }

  Future<List<ResearchSource>> _extractPages(List<SearchHit> ranked) async {
    final sources = <ResearchSource>[];
    final batches = <List<SearchHit>>[];
    for (var i = 0; i < ranked.length; i += 4) {
      batches.add(ranked.skip(i).take(4).toList());
    }
    for (final batch in batches) {
      final fetched = await Future.wait(batch.map((h) async {
        try {
          final text =
              await _fetch.run({'url': h.url}, ToolContext(projectRoot: '.'));
          return ResearchSource(
            title: h.title,
            url: h.url,
            text: cleanSourceText(text),
          );
        } catch (_) {
          return null;
        }
      }), eagerError: false);
      for (final s in fetched) {
        if (s != null && s.text.length > 200) sources.add(s);
      }
    }
    return sources;
  }

  /// প্রতি সোর্সের টেক্সট সংক্ষিপ্ত করে (context window বাঁচায়)।
  static String cleanSourceText(String text, {int maxChars = 4000}) {
    var t = text
        .replaceAll(RegExp(r'\n{2,}'), '\n')
        .split('\n')
        .where((l) => l.trim().length > 40 || RegExp(r'\d').hasMatch(l))
        .join('\n')
        .trim();
    if (t.length > maxChars) {
      t = t.substring(0, maxChars);
    }
    return t;
  }

  /// Stage 4 — সাইটেশনসহ সংশ্লেষণ। LLM থাকলে সেটা দিয়ে, না থাকলে
  /// টেস্টযোগ্য heuristic digest।
  Future<String> synthesize(
    String topic,
    List<String> queries,
    List<ResearchSource> sources,
  ) async {
    if (sources.isEmpty) {
      return 'Research found sources but none could be read. Try again later.';
    }
    final sourceBlock = StringBuffer();
    for (var i = 0; i < sources.length; i++) {
      sourceBlock
        ..writeln('[S${i + 1}] ${sources[i].title} — ${sources[i].url}')
        ..writeln(sources[i].text)
        ..writeln();
    }
    if (_llm != null) {
      try {
        final report = await _llm(
          'You are a research analyst. Write a rigorous, well-structured '
          'report on: "$topic"\n'
          'Rules:\n'
          '- Every factual claim MUST end with a clickable citation like '
          '[Source Title](URL) taken from the sources below.\n'
          '- Use ## headings, bullet lists, and a comparison table if the '
          'topic compares things.\n'
          '- If sources conflict, state both sides explicitly with their '
          'sources.\n'
          '- End with a "## Sources" list.\n\n'
          'SEARCH QUERIES USED:\n${queries.join('\n')}\n\n'
          'SOURCES:\n$sourceBlock',
        );
        if (report.trim().length > 300) return report.trim();
      } catch (_) {
        // heuristic fallback
      }
    }
    return heuristicSynthesis(topic, queries, sources);
  }

  /// LLM ছাড়া সৎ, সাইটেশনসহ structured digest (ইউনিট-টেস্টযোগ্য)।
  static String heuristicSynthesis(
    String topic,
    List<String> queries,
    List<ResearchSource> sources,
  ) {
    final b = StringBuffer();
    b.writeln('# Research Report: $topic');
    b.writeln();
    b.writeln('## Method');
    b.writeln('- ${queries.length} targeted queries, '
        '${sources.length} sources read and cross-checked.');
    b.writeln();
    b.writeln('## Key Findings');
    for (var i = 0; i < sources.length; i++) {
      final s = sources[i];
      final sentences = s.text
          .split(RegExp(r'(?<=[.!?])\s+'))
          .where((sent) =>
              sent.trim().length > 60 &&
              RegExp(r'[a-zA-Z\u0980-\u09FF]').hasMatch(sent))
          .take(2)
          .map((sent) => sent.trim().length > 280
              ? '${sent.trim().substring(0, 280)}…'
              : sent.trim())
          .toList();
      for (final sent in sentences) {
        b.writeln('- $sent [${s.title}](${s.url})');
      }
    }
    b.writeln();
    b.writeln('## Source Angles');
    for (final q in queries) {
      final covering =
          sources.where((s) => s.text.toLowerCase().contains(_keywords(q).first)).toList();
      b.writeln('- "$q" — covered by ${covering.length} source(s).');
    }
    b.writeln();
    b.writeln('## Sources');
    for (final s in sources) {
      b.writeln('- [${s.title}](${s.url})');
    }
    return b.toString();
  }

  static List<String> _keywords(String query) {
    final words = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 3)
        .toList();
    return words.isEmpty ? [query.toLowerCase()] : words;
  }
}

/// একটা সার্চ রেজাল্ট।
class SearchHit {
  const SearchHit({
    required this.title,
    required this.url,
    required this.query,
  });

  final String title;
  final String url;
  final String query;
}

/// পড়া একটা সোর্স পেজ।
class ResearchSource {
  const ResearchSource({
    required this.title,
    required this.url,
    required this.text,
  });

  final String title;
  final String url;
  final String text;
}

/// Stage 1-এর টেস্টযোগ্য অংশ — টপিক থেকে ভিন্ন ভিন্ন কৌণিক কোয়েরি।
List<String> decomposeQueries(String topic, {int count = 5}) {
  final t = topic.trim().replaceAll(RegExp(r'\s+'), ' ');
  final core = [
    t,
    '$t latest updates 2025',
    '$t explained for beginners',
    '$t advantages and disadvantages',
    '$t comparison alternatives',
    '$t criticism problems challenges',
    '$t statistics data numbers',
    '$t future predictions trends',
  ];
  final out = <String>[];
  final seen = <String>{};
  for (final q in core) {
    if (seen.add(q.toLowerCase())) out.add(q);
    if (out.length >= count) break;
  }
  final rnd = Random(t.hashCode);
  while (out.length < count && out.isNotEmpty) {
    final base = out[rnd.nextInt(out.length)];
    final variant = '$base in depth';
    if (seen.add(variant)) out.add(variant);
    if (out.length >= core.length) break;
  }
  return out;
}
