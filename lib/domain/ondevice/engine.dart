import 'dart:async';
import 'dart:io';

import 'package:fllama/fllama.dart' as fllama;
import 'package:fllama/fllama_type.dart';

import '../../core/logger.dart';
import '../models/models.dart';
import '../providers/llm_client.dart';

/// Upgrade 4: অন-ডিভাইস ইনফারেন্স ইঞ্জিন — সত্যিকারের llama.cpp (fllama
/// প্লাগইন) দিয়ে .gguf মডেল RAM-এ লোড করে টোকেন-স্ট্রিম দেয়।
///
/// fllama-র নেটিভ কনটেক্সট প্রসেস-গ্লোবাল আইডি দিয়ে চলে, তাই একটাই
/// সিঙ্গেলটন ইঞ্জিন ব্যবহার হয় — মডেল বদলালে [unload] দিয়ে পরিষ্কারভাবে
/// RAM ছাড়ানো হয়।
abstract class OnDeviceEngine {
  bool get isLoaded;

  String? get loadedModelPath;

  Future<void> load(String modelPath);

  Stream<String> generate({
    required String prompt,
    int maxTokens = 512,
    double temperature = 0.7,
    List<String> stop = const [],
  });

  /// চ্যাট মেসেজগুলোকে মডেলের chat template দিয়ে এক প্রম্পট স্ট্রিং-এ
  /// রূপান্তর (fllama-র getFormattedChat)।
  Future<String> formatChat(List<LlmMessage> messages);

  Future<void> unload();

  /// চলমান জেনারেশন থামানো (Stop বোতাম)।
  Future<void> stop();
}

/// fllama-র llama.cpp বাইন্ডিং ব্যবহার করে সত্যিকারের ইঞ্জিন।
class FllamaOnDeviceEngine implements OnDeviceEngine {
  fllama.Fllama get _api => fllama.Fllama.instance()!;

  double? _contextId;
  String? _modelPath;
  StreamSubscription<Map<Object?, dynamic>>? _eventSub;

  @override
  bool get isLoaded => _contextId != null;

  @override
  String? get loadedModelPath => _modelPath;

  @override
  Future<void> load(String modelPath) async {
    if (_contextId != null) await unload();
    final map = await _api.initContext(
      modelPath,
      nCtx: 2048,
      nBatch: 512,
      nThreads: _threads(),
      useMlock: false,
      useMmap: true,
      emitLoadProgress: true,
    );
    if (map == null || map['contextId'] == null) {
      throw const EngineException(
          'fllama.initContext returned no context — the .gguf model may be '
          'corrupt or unsupported.');
    }
    _contextId = (map['contextId'] as num).toDouble();
    _modelPath = modelPath;
    AppLog.d('ondevice', 'llama.cpp context loaded: $modelPath');
  }

  static int _threads() {
    final cores = Platform.numberOfProcessors;
    return cores < 2 ? 2 : (cores > 4 ? 4 : cores);
  }

  @override
  Stream<String> generate({
    required String prompt,
    int maxTokens = 512,
    double temperature = 0.7,
    List<String> stop = const [],
  }) {
    final controller = StreamController<String>();
    final contextId = _contextId;
    if (contextId == null) {
      controller.addError(const EngineException(
          'No on-device model is loaded — download a .gguf model in the '
          'On-Device tab and load it first.'));
      controller.close();
      return controller.stream;
    }

    late StreamSubscription<Map<Object?, dynamic>> sub;
    sub = _api.onTokenStream!.listen((event) {
      if (event['function'] != 'completion') return;
      if (event['contextId']?.toString() != _contextId.toString()) return;
      final result = event['result'];
      if (result is Map) {
        final token = result['token'];
        if (token is String && token.isNotEmpty && !controller.isClosed) {
          controller.add(token);
        }
      }
    }, onError: (Object e) {
      if (!controller.isClosed) controller.addError(e);
    });

    _api
        .completion(
      contextId,
      prompt: prompt,
      temperature: temperature,
      nPredict: maxTokens,
      stop: stop,
      emitRealtimeCompletion: true,
    )
        .whenComplete(() async {
      await sub.cancel();
      if (!controller.isClosed) controller.close();
    });

    _eventSub = sub;
    return controller.stream;
  }

  @override
  Future<String> formatChat(List<LlmMessage> messages) async {
    final contextId = _contextId;
    if (contextId == null) {
      throw const EngineException('No on-device model is loaded.');
    }
    final prompt = await _api.getFormattedChat(
      contextId,
      messages: [
        for (final m in messages)
          if (m.role == 'user' || m.role == 'assistant' || m.role == 'system')
            RoleContent(role: m.role, content: m.content),
      ],
    );
    return prompt ?? '';
  }

  @override
  Future<void> unload() async {
    final id = _contextId;
    if (id != null) {
      try {
        await _api.releaseContext(id);
      } catch (e) {
        AppLog.e('ondevice', 'releaseContext failed: $e');
      }
    }
    await _eventSub?.cancel();
    _eventSub = null;
    _contextId = null;
    _modelPath = null;
    AppLog.d('ondevice', 'llama.cpp context released');
  }

  @override
  Future<void> stop() async {
    final id = _contextId;
    if (id != null) await _api.stopCompletion(contextId: id);
  }
}

/// চ্যাটের জন্য [LlmClient] অ্যাডাপ্টার — একই streamChat ইন্টারফেসে
/// অন-ডিভাইস ইঞ্জিনকে বসায়, তাই ChatScreen-এর স্ট্রিমিং হুবহু কাজ করে।
///
/// সৎ সীমাবদ্ধতা: অন-ডিভাইস মডেল টুল-কল পারে না — tools উপেক্ষা হয়।
class OnDeviceLlmClient implements LlmClient {
  const OnDeviceLlmClient(this.engine);

  final OnDeviceEngine engine;

  @override
  Stream<LlmEvent> streamChat({
    required List<LlmMessage> messages,
    List<ToolSpec> tools = const [],
    LlmOptions options = const LlmOptions(),
  }) async* {
    if (!engine.isLoaded) {
      yield const ErrorEvent(
          'No on-device model is loaded — open On-Device tab, download a '
          '.gguf model and tap Load.');
      yield const DoneEvent(stopReason: 'error');
      return;
    }
    try {
      final prompt = await engine.formatChat(messages);
      yield* engine
          .generate(
        prompt: prompt,
        maxTokens: options.maxTokens ?? 512,
        temperature: options.temperature ?? 0.7,
      )
          .map((token) => TextDelta(token));
      yield const DoneEvent();
    } catch (e) {
      yield ErrorEvent(e.toString());
      yield const DoneEvent(stopReason: 'error');
    }
  }
}

class EngineException implements Exception {
  const EngineException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// প্রসেস-গ্লোবাল সিঙ্গেলটন — fllama কনটেক্সট আইডি গ্লোবাল, তাই একটাই
/// ইঞ্জিন ইনস্ট্যান্স সব স্ক্রিনে শেয়ার হয়।
final onDeviceEngine = FllamaOnDeviceEngine();
