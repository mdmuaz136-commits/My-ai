import 'dart:async';

import '../../data/native/native_bridge.dart';

/// মার্কডাউন থেকে স্পিচ-বান্ধব প্লেইন টেক্সট — pure, ইউনিট-টেস্টযোগ্য।
/// - কোড ব্লক → "Code block skipped."
/// - ছবি/লিংক → শুধু ভিজিবল টেক্সট, URL বাদ
/// - heading/bold/italic/quote মার্কআপ বাদ
/// - টেবিল সারি (|...|) বাদ
String cleanMarkdownForSpeech(String markdown) {
  final lines = markdown.replaceAll('\r\n', '\n').split('\n');
  final out = <String>[];
  var inCode = false;
  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.startsWith('```') || line.startsWith('~~~')) {
      if (!inCode) out.add('Code block skipped.');
      inCode = !inCode;
      continue;
    }
    if (inCode) continue;
    if (line.isEmpty) {
      if (out.isNotEmpty && out.last.isNotEmpty) out.add('');
      continue;
    }
    if (line.startsWith('|') || line.startsWith('+-') || line.startsWith('+=')) {
      continue;
    }
    var l = line
        .replaceFirst(RegExp(r'^#{1,6}\s+'), '')
        .replaceFirst(RegExp(r'^>\s?'), '')
        .replaceFirst(RegExp(r'^[-*+]\s+\[\s?\]\s*'), 'unchecked item: ')
        .replaceFirst(RegExp(r'^[-*+]\s+\[[xX]\]\s*'), 'checked item: ')
        .replaceFirst(RegExp(r'^[-*+]\s+'), '')
        .replaceFirst(RegExp(r'^\d+\.\s+'), '');
    // ছবি → বাদ, লিংক → শুধু টেক্সট
    l = l.replaceAll(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), '');
    l = l.replaceAllMapped(
        RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1) ?? '');
    // খালি দাঁড়ানো URL বাদ
    l = l.replaceAll(
        RegExp(r'https?://\S+'), '');
    // ইনলাইন মার্কআপ
    l = l
        .replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => m.group(1) ?? '')
        .replaceAllMapped(RegExp(r'\*([^*]+)\*'), (m) => m.group(1) ?? '')
        .replaceAllMapped(RegExp(r'__([^_]+)__'), (m) => m.group(1) ?? '')
        .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m.group(1) ?? '');
    l = l.trim();
    if (l.isNotEmpty) out.add(l);
  }
  return out.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// একটি সেনটেন্সে বাংলা অক্ষরের আধিপত্য আছে কি না।
bool isBengaliText(String text) {
  final bengali =
      RegExp(r'[\u0980-\u09FF]').allMatches(text).length;
  final latin = RegExp(r'[A-Za-z]').allMatches(text).length;
  return bengali > 0 && bengali >= latin;
}

/// টেক্সটকে ভাষা-অনুযায়ী সেগমেন্টে ভাগ করে — pure, ইউনিট-টেস্টযোগ্য।
/// প্রতিটি সেগমেন্টে একই ভাষার (bn/en) এক বা একাধিক সেনটেন্স থাকে, যাতে
/// Android TTS ভয়েস মাঝপথে স্মুথলি বদলাতে পারে।
List<SpeechSegment> buildSpeechSegments(String plainText) {
  final sentences = plainText
      .replaceAll('\n', ' ')
      .split(RegExp(r'(?<=[।.!?])\s+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final segments = <SpeechSegment>[];
  for (final s in sentences) {
    final lang = isBengaliText(s) ? 'bn-BD' : 'en-US';
    if (segments.isNotEmpty && segments.last.lang == lang) {
      segments.last.parts.add(s);
    } else {
      segments.add(SpeechSegment(lang)..parts.add(s));
    }
  }
  return segments;
}

class SpeechSegment {
  SpeechSegment(this.lang);
  final String lang;
  final List<String> parts = [];

  String get text => parts.join(' ');
}

/// একটি TTS প্লেলিস্ট আইটেমের স্ন্যাপশট (প্লেয়ার UI-র জন্য)।
class TtsPlaybackState {
  const TtsPlaybackState({
    required this.totalSegments,
    required this.currentSegment,
    required this.speed,
    required this.playing,
  });

  final int totalSegments;
  final int currentSegment;
  final double speed;
  final bool playing;
}

/// ন্যাচারাল রিড-আলাউড সার্ভিস: Android TextToSpeech (bn-BD/en-US অটো
/// সুইচ) — NativeBridge-এর `tts_*` মেথডের ওপরে দৌড়ায়। প্রতিটি ভাষা-
/// সেগমেন্ট পরপর বলে; স্পিড 0.75x–1.5x; যেকোনো মুহূর্তে stop করা যায়।
class TtsService {
  TtsService({NativeBridge? bridge}) : _bridge = bridge ?? NativeBridge();

  final NativeBridge _bridge;
  final StreamController<TtsPlaybackState> _state =
      StreamController<TtsPlaybackState>.broadcast();
  List<SpeechSegment> _segments = const [];
  int _index = 0;
  double _speed = 1.0;
  bool _playing = false;
  bool _stopped = false;

  Stream<TtsPlaybackState> get stateStream => _state.stream;

  bool get playing => _playing;
  int get currentSegment => _index;
  int get totalSegments => _segments.length;
  double get speed => _speed;

  void _emit() {
    if (!_state.isClosed) {
      _state.add(TtsPlaybackState(
        totalSegments: _segments.length,
        currentSegment: _index,
        speed: _speed,
        playing: _playing,
      ));
    }
  }

  /// মার্কডাউন টেক্সট প্রস্তুত করে প্লে শুরু করে (আগের প্লেব্যাক বন্ধ করে)।
  Future<void> speakMarkdown(String markdown, {double speed = 1.0}) async {
    await stop();
    _stopped = false;
    _speed = speed;
    _segments = buildSpeechSegments(cleanMarkdownForSpeech(markdown));
    if (_segments.isEmpty) return;
    _playing = true;
    _index = 0;
    _emit();
    await _playAll();
  }

  Future<void> _playAll() async {
    while (!_stopped && _index < _segments.length) {
      final seg = _segments[_index];
      _emit();
      try {
        await _bridge.ttsSpeak(seg.text, seg.lang, _speed);
      } catch (_) {
        // নেটিভ TTS না থাকলে (টেস্ট/ডেস্কটপ) সাথে সাথে থেমে যাই।
        break;
      }
      if (_stopped) break;
      _index++;
    }
    _playing = false;
    _emit();
  }

  /// স্পিড বদল — চলমান সেগমেন্ট আবার বলা হয় নতুন স্পিডে।
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    _emit();
    if (_playing) {
      await _restartCurrent();
    }
  }

  Future<void> _restartCurrent() async {
    await _bridge.ttsStop();
    final seg = _segments[_index];
    _playing = true;
    _emit();
    unawaited(() async {
      try {
        await _bridge.ttsSpeak(seg.text, seg.lang, _speed);
      } catch (_) {
        return;
      }
      if (_stopped) return;
      _index++;
      await _playAll();
    }());
  }

  /// বর্তমান সেগমেন্ট থেকে আবার শুরু (Resume)।
  Future<void> resume() async {
    if (_segments.isEmpty) return;
    _stopped = false;
    _playing = true;
    _emit();
    unawaited(() async {
      try {
        await _bridge.ttsSpeak(
            _segments[_index].text, _segments[_index].lang, _speed);
      } catch (_) {
        return;
      }
      if (_stopped) return;
      _index++;
      await _playAll();
    }());
  }

  /// প্লেব্যাক বন্ধ — পজিশন রেখে দেয় (Resume-এ সেগমেন্ট থেকে চলবে)।
  Future<void> pause() async {
    _playing = false;
    _stopped = true;
    _emit();
    try {
      await _bridge.ttsStop();
    } catch (_) {}
  }

  /// সম্পূর্ণ বন্ধ + পজিশন রিসেট।
  Future<void> stop() async {
    _stopped = true;
    _playing = false;
    _index = 0;
    _emit();
    try {
      await _bridge.ttsStop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
    await _state.close();
  }
}
