import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/domain/models/models.dart';
import 'package:seek_hunter/domain/ondevice/engine.dart';

/// টেস্টের জন্য ডামি ইঞ্জিন — fllama-র নেটিভ পার্ট টেস্টে চলে না।
class _FakeEngine implements OnDeviceEngine {
  _FakeEngine({this.loaded = false});

  bool loaded;
  String? lastPrompt;

  @override
  bool get isLoaded => loaded;

  @override
  String? get loadedModelPath => loaded ? '/tmp/fake.gguf' : null;

  @override
  Future<void> load(String modelPath) async {
    loaded = true;
  }

  @override
  Stream<String> generate({
    required String prompt,
    int maxTokens = 512,
    double temperature = 0.7,
    List<String> stop = const [],
  }) async* {
    if (!loaded) {
      throw const EngineException('No on-device model is loaded.');
    }
    lastPrompt = prompt;
    yield 'নমস্কার';
    yield ' world';
  }

  @override
  Future<String> formatChat(List<LlmMessage> messages) async {
    return messages.map((m) => '${m.role}: ${m.content}').join('\n');
  }

  @override
  Future<void> unload() async {
    loaded = false;
  }

  @override
  Future<void> stop() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('OnDeviceLlmClient streams tokens as TextDelta then DoneEvent',
      () async {
    final engine = _FakeEngine(loaded: true);
    final client = OnDeviceLlmClient(engine);

    final events = await client
        .streamChat(messages: const [
          LlmMessage(role: 'system', content: 'be brief'),
          LlmMessage(role: 'user', content: 'hi'),
        ])
        .toList();

    expect(events.whereType<TextDelta>().map((e) => e.delta).join(),
        'নমস্কার world');
    expect(events.whereType<DoneEvent>(), isNotEmpty);
    expect(engine.lastPrompt, contains('user: hi'));
    expect(engine.lastPrompt, contains('system: be brief'));
  });

  test('OnDeviceLlmClient with no loaded model yields an honest ErrorEvent',
      () async {
    final client = OnDeviceLlmClient(_FakeEngine(loaded: false));
    final events = await client.streamChat(messages: const [
      LlmMessage(role: 'user', content: 'hi'),
    ]).toList();

    final error = events.whereType<ErrorEvent>().toList();
    expect(error, hasLength(1));
    expect(error.first.message, contains('No on-device model is loaded'));
    expect(events.last, isA<DoneEvent>());
  });

  test('FllamaOnDeviceEngine load/unload tracks state', () async {
    final engine = FllamaOnDeviceEngine();
    expect(engine.isLoaded, isFalse);
    await engine.unload();
    expect(engine.isLoaded, isFalse);
    expect(engine.loadedModelPath, isNull);
  });
}
