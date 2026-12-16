import 'dart:convert';

import 'package:dio/dio.dart';

import 'tool.dart';
import 'web_tools.dart';

/// youtube — keyless YouTube intelligence:
///   • metadata (title, channel, duration) + chapters
///   • caption tracks (bn → en → auto) as clean [MM:SS] transcripts
///   • long-video map-reduce chunking (LLM থাকলে প্রতি চাংকে সারাংশ)
class YoutubeTool extends AgentTool {
  YoutubeTool({Dio? dio, Future<String> Function(String prompt)? llm})
      : _dio = dio ?? Dio(),
        _llm = llm;

  final Dio _dio;
  final Future<String> Function(String prompt)? _llm;

  static const _maxTranscriptChars = 12000;
  static const _chunkChars = 3000;

  @override
  String get name => 'youtube';

  @override
  String get description =>
      'Extract YouTube video intelligence without any API key: title, channel, '
      'duration, chapters, and a clean [MM:SS] transcript (prefers Bengali, '
      'then English captions). Long videos are auto-chunked and summarized. '
      'Pass the video URL or ID.';

  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'url': {
            'type': 'string',
            'description': 'YouTube URL or 11-char video ID.',
          },
          'language': {
            'type': 'string',
            'description': 'Preferred caption language code (default: bn, fallback en).',
          },
          'summarize': {
            'type': 'boolean',
            'description': 'Map-reduce summarize long transcripts (default true).',
          },
        },
        'required': ['url'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final raw = (args['url'] ?? '').toString().trim();
    final videoId = extractVideoId(raw);
    if (videoId == null) {
      return 'Error: could not find a YouTube video ID in "$raw".';
    }
    final preferred = (args['language'] ?? 'bn').toString();
    final summarize = args['summarize'] is bool ? args['summarize'] as bool : true;

    final player = await _fetchPlayerResponse(videoId);
    if (player == null) {
      return 'Error: could not load video data (video may be private, removed, '
          'or blocked). Try another video.';
    }

    final meta = extractMetadata(player);
    final b = StringBuffer();
    b
      ..writeln('YouTube video: ${meta['title']}')
      ..writeln('Channel: ${meta['channel']}')
      ..writeln('Duration: ${meta['duration']} (${meta['durationSeconds']}s)');

    final chapters = extractChapters(meta['description']?.toString() ?? '');
    if (chapters.isNotEmpty) {
      b..writeln()..writeln('Chapters:');
      for (final c in chapters) {
        b.writeln('- ${c.label} [${formatTimestamp(c.startSeconds)}]');
      }
    }

    final track = pickCaptionTrack(player, preferred: preferred);
    if (track == null) {
      b
        ..writeln()
        ..writeln('No captions available for this video.');
      return b.toString();
    }
    b..writeln()..writeln('Transcript (${track.languageCode}):');

    final transcript = await _fetchTranscript(track);
    if (transcript.isEmpty) {
      b.writeln('(caption download failed)');
      return b.toString();
    }

    final fullText = transcript.map((l) => l.rendered).join('\n');
    if (summarize && _llm != null && fullText.length > _maxTranscriptChars) {
      b.write(await _mapReduce(fullText));
    } else if (fullText.length > _maxTranscriptChars) {
      // LLM না থাকলে সৎ ট্রাংকেশন — শুরু + শেষ, সবসময় টাইমস্ট্যাম্পসহ।
      final lines = transcript;
      final head = <TranscriptLine>[];
      var total = 0;
      for (final l in lines) {
        if (total + l.rendered.length > _maxTranscriptChars ~/ 2) break;
        head.add(l);
        total += l.rendered.length;
      }
      final tail = <TranscriptLine>[];
      total = 0;
      for (final l in lines.reversed) {
        if (total + l.rendered.length > _maxTranscriptChars ~/ 4) break;
        tail.add(l);
        total += l.rendered.length;
      }
      b
        ..writeln(head.map((l) => l.rendered).join('\n'))
        ..writeln('…[truncated — use summarize with an active model for full coverage]…')
        ..writeln(tail.reversed.map((l) => l.rendered).join('\n'));
    } else {
      b.write(fullText);
    }
    return b.toString();
  }

  // ---------- Stage helpers ----------

  /// ভিডিও পেজ থেকে ytInitialPlayerResponse JSON বের করে।
  Future<Map<String, dynamic>?> _fetchPlayerResponse(String videoId) async {
    try {
      final res = await _dio.get<String>(
        'https://www.youtube.com/watch',
        queryParameters: {'v': videoId, 'hl': 'en'},
        options: Options(
          responseType: ResponseType.plain,
          headers: {
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
            'Accept-Language': 'bn,en;q=0.8',
          },
        ),
      );
      return extractPlayerResponse(res.data ?? '');
    } catch (_) {
      return null;
    }
  }

  Future<List<TranscriptLine>> _fetchTranscript(CaptionTrack track) async {
    try {
      final url = track.baseUrl.contains('fmt=')
          ? track.baseUrl
          : '${track.baseUrl}&fmt=json3';
      final res = await _dio.get<String>(url,
          options: Options(
            responseType: ResponseType.plain,
            headers: {'User-Agent': 'Mozilla/5.0 (SeekHunter)'},
          ));
      return parseJson3Transcript(res.data ?? '');
    } catch (_) {
      return const [];
    }
  }

  /// লম্বা ট্রান্সক্রিপ্টের map-reduce: প্রতি চাংকে সারাংশ, তারপর ফাইনাল।
  Future<String> _mapReduce(String text) async {
    try {
      final chunks = <String>[];
      for (var i = 0; i < text.length; i += _chunkChars) {
        chunks.add(text.substring(i, i + _chunkChars > text.length ? text.length : i + _chunkChars));
      }
      final partials = <String>[];
      for (final c in chunks) {
        partials.add(await _llm!(
          'Summarize this section of a video transcript in 3-4 bullet points, '
          'keeping any key timestamps:\n\n$c',
        ));
      }
      return await _llm!(
        'These are section summaries of one YouTube video. Write a cohesive '
        'chapter-by-chapter summary with the most important timestamps, key '
        'insights and takeaways:\n\n${partials.join('\n\n')}',
      );
    } catch (e) {
      return '(auto-summary failed: $e)';
    }
  }
}

// ---------- Pure, testable parsing ----------

/// URL বা আইডি থেকে ১১-ক্যারেক্টার ভিডিও আইডি।
String? extractVideoId(String raw) {
  final patterns = [
    RegExp(r'(?:v=|/videos/|embed/|youtu\.be/|/v/|/e/|shorts/)([a-zA-Z0-9_-]{11})'),
    RegExp(r'^([a-zA-Z0-9_-]{11})$'),
  ];
  for (final p in patterns) {
    final m = p.firstMatch(raw.trim());
    if (m != null) return m.group(1);
  }
  return null;
}

/// HTML থেকে ytInitialPlayerResponse JSON বের করা।
Map<String, dynamic>? extractPlayerResponse(String html) {
  final marker = 'ytInitialPlayerResponse = ';
  final start = html.indexOf(marker);
  if (start == -1) return null;
  var i = html.indexOf('{', start);
  if (i == -1) return null;
  var depth = 0;
  var inString = false;
  var escaped = false;
  for (; i < html.length; i++) {
    final ch = html[i];
    if (escaped) {
      escaped = false;
      continue;
    }
    if (ch == r'\' && inString) {
      escaped = true;
      continue;
    }
    if (ch == '"') inString = !inString;
    if (inString) continue;
    if (ch == '{') {
      depth++;
    } else if (ch == '}') {
      depth--;
      if (depth == 0) {
        try {
          return jsonDecode(html.substring(html.indexOf('{', start), i + 1))
              as Map<String, dynamic>;
        } catch (_) {
          return null;
        }
      }
    }
  }
  return null;
}

/// playerResponse থেকে বেসিক মেটাডেটা।
Map<String, String> extractMetadata(Map<String, dynamic> player) {
  final details = (player['videoDetails'] as Map?) ?? const {};
  final micro = (player['microformat']?['playerMicroformatRenderer'] as Map?) ?? const {};
  final lengthSeconds = int.tryParse('${details['lengthSeconds'] ?? '0'}') ?? 0;
  return {
    'title': '${details['title'] ?? micro['title']?['simpleText'] ?? 'Unknown'}',
    'channel': '${details['author'] ?? 'Unknown'}',
    'duration': formatTimestamp(lengthSeconds),
    'durationSeconds': '$lengthSeconds',
    'description': '${details['shortDescription'] ?? ''}',
  };
}

/// ডেসক্রিপশনের টাইমস্ট্যাম্প লাইন থেকে চ্যাপ্টার।
List<Chapter> extractChapters(String description) {
  final chapters = <Chapter>[];
  final re = RegExp(r'(\d{1,2}:\d{2}(?::\d{2})?)\s*[-–—:]?\s*(.+)');
  for (final line in description.split('\n')) {
    final m = re.firstMatch(line.trim());
    if (m == null) continue;
    final seconds = parseTimestamp(m.group(1)!);
    final label = m.group(2)!.trim();
    if (label.isEmpty) continue;
    chapters.add(Chapter(startSeconds: seconds, label: label));
  }
  // শুধু গোছানো চ্যাপ্টার লিস্ট ধরি — অন্তত ৩টা ও ঊর্ধ্বমুখী হলে।
  if (chapters.length < 3) return const [];
  for (var i = 1; i < chapters.length; i++) {
    if (chapters[i].startSeconds < chapters[i - 1].startSeconds) return const [];
  }
  return chapters;
}

/// captionTracks থেকে ভাষা অগ্রাধিকার অনুযায়ী একটা ট্র্যাক।
CaptionTrack? pickCaptionTrack(
  Map<String, dynamic> player, {
  String preferred = 'bn',
}) {
  final tracks = ((player['captions']
          ?['playerCaptionsTracklistRenderer']?['captionTracks'] as List?) ??
      const [])
      .map((t) => CaptionTrack(
            baseUrl: '${(t as Map)['baseUrl']}',
            languageCode: '${t['languageCode'] ?? ''}',
            name: t['name']?['simpleText'] ??
                (t['name']?['runs'] as List?)?.firstOrNull?['text'] ??
                '',
            kind: '${t['kind'] ?? ''}',
          ))
      .toList();
  if (tracks.isEmpty) return null;

  int score(CaptionTrack t) {
    var s = 0;
    final lang = t.languageCode.toLowerCase();
    if (lang.startsWith(preferred.toLowerCase())) s += 100;
    if (lang.startsWith('en')) s += 50;
    if (t.kind != 'asr') s += 10; // ম্যানুয়াল ক্যাপশন > অটো-জেনারেটেড
    return s;
  }

  tracks.sort((a, b) => score(b).compareTo(score(a)));
  return tracks.first;
}

/// json3 ক্যাপশন → [MM:SS] ট্রান্সক্রিপ্ট লাইন।
List<TranscriptLine> parseJson3Transcript(String body) {
  try {
    final data = jsonDecode(body) as Map<String, dynamic>;
    final events = (data['events'] as List?) ?? const [];
    final out = <TranscriptLine>[];
    for (final e in events) {
      final segs = (e['segs'] as List?) ?? const [];
      final text = segs
          .map((s) => '${(s as Map)['utf8'] ?? ''}')
          .join()
          .replaceAll('\n', ' ')
          .trim();
      if (text.isEmpty) continue;
      final tStart = (e['tStartMs'] as num?)?.toInt() ?? 0;
      out.add(TranscriptLine(
        startSeconds: tStart ~/ 1000,
        text: text,
      ));
    }
    // পরপর ডুপ্লিকেট (রোলিং ক্যাপশন) বাদ।
    final deduped = <TranscriptLine>[];
    for (final l in out) {
      if (deduped.isNotEmpty && deduped.last.text == l.text) continue;
      deduped.add(l);
    }
    return deduped;
  } catch (_) {
    // পুরনো timedtext XML fallback
    return parseTimedTextXml(body);
  }
}

/// timedtext XML fallback।
List<TranscriptLine> parseTimedTextXml(String xml) {
  final out = <TranscriptLine>[];
  final re = RegExp(r'<text start="([\d.]+)"[^>]*>([\s\S]*?)</text>');
  for (final m in re.allMatches(xml)) {
    final text = HtmlUnescapeBasic()
        .convert(m.group(2)!)
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('\n', ' ')
        .trim();
    if (text.isEmpty) continue;
    final seconds = double.tryParse(m.group(1)!) ?? 0;
    out.add(TranscriptLine(startSeconds: seconds.round(), text: text));
  }
  return out;
}

/// সেকেন্ড → MM:SS বা H:MM:SS।
String formatTimestamp(int totalSeconds) {
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// "MM:SS" বা "H:MM:SS" → সেকেন্ড।
int parseTimestamp(String ts) {
  final parts = ts.split(':').map((p) => int.tryParse(p) ?? 0).toList();
  if (parts.length == 3) return parts[0] * 3600 + parts[1] * 60 + parts[2];
  if (parts.length == 2) return parts[0] * 60 + parts[1];
  return parts.isEmpty ? 0 : parts.first;
}

class CaptionTrack {
  const CaptionTrack({
    required this.baseUrl,
    required this.languageCode,
    required this.name,
    required this.kind,
  });

  final String baseUrl;
  final String languageCode;
  final String name;
  final String kind; // 'asr' = auto-generated
}

class TranscriptLine {
  const TranscriptLine({required this.startSeconds, required this.text});

  final int startSeconds;
  final String text;

  String get rendered => '[${formatTimestamp(startSeconds)}] $text';
}

class Chapter {
  const Chapter({required this.startSeconds, required this.label});

  final int startSeconds;
  final String label;
}
