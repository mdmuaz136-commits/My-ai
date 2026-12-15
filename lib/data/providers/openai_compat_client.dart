import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/logger.dart';
import '../../domain/models/models.dart';
import '../../domain/providers/llm_client.dart';
import 'sse_parser.dart';

/// OpenAI-compatible API (Mistral, DeepSeek, OpenRouter, Groq, কাস্টম URL)।
/// POST {baseUrl}/chat/completions, stream: true (SSE)।
class OpenAiCompatClient implements LlmClient {
  OpenAiCompatClient({
    required this.baseUrl,
    required this.apiKey,
    required this.modelId,
    Dio? dio,
  }) : _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = _normalizeBaseUrl(baseUrl)
      ..headers['Authorization'] = 'Bearer $apiKey'
      ..connectTimeout = const Duration(seconds: 30)
      ..receiveTimeout = const Duration(minutes: 10);
  }

  final String baseUrl;
  final String apiKey;
  final String modelId;
  final Dio _dio;

  static String _normalizeBaseUrl(String url) {
    var u = url.trim();
    if (u.endsWith('/')) u = u.substring(0, u.length - 1);
    // /v1 না থাকলে যোগ করা — বেশিরভাগ OpenAI-compatible সার্ভারে লাগে।
    if (!u.endsWith('/v1')) u = '$u/v1';
    return u;
  }

  @override
  Stream<LlmEvent> streamChat({
    required List<LlmMessage> messages,
    List<ToolSpec> tools = const [],
    LlmOptions options = const LlmOptions(),
  }) {
    final controller = StreamController<LlmEvent>();
    late Response<ResponseBody> response;

    Future<void> run() async {
      try {
        response = await _dio.post<ResponseBody>(
          '/chat/completions',
          data: {
            'model': modelId,
            'messages': _encodeMessages(messages),
            'stream': true,
            if (tools.isNotEmpty) 'tools': _encodeTools(tools),
            if (tools.isNotEmpty) 'stream_options': {'include_usage': true},
            if (options.temperature != null) 'temperature': options.temperature,
            if (options.maxTokens != null) 'max_tokens': options.maxTokens,
          },
          options: Options(responseType: ResponseType.stream),
        );

        final parser = SseParser();
        final pendingToolCalls = <String, _PartialToolCall>{};

        await for (final chunk
            in response.data!.stream.cast<List<int>>().transform(utf8.decoder)) {
          if (options.cancelToken?.isCancelled ?? false) {
            controller.add(const DoneEvent(stopReason: 'cancelled'));
            break;
          }
          final payloads = parser.add(chunk);
          for (final payload in payloads) {
            if (payload == '[DONE]') {
              controller.add(const DoneEvent());
              break;
            }
            final event = _decodeChunk(payload, pendingToolCalls);
            if (event == null) continue;
            if (event is ToolCallCompleted) {
              controller.add(event);
            } else if (event is UsageEvent) {
              controller.add(event);
            } else if (event is TextDelta) {
              controller.add(event);
            } else if (event is ReasoningDelta) {
              controller.add(event);
            } else if (event is ToolCallDelta) {
              controller.add(event);
            }
          }
        }
      } on DioException catch (e) {
        if (options.cancelToken?.isCancelled ?? false) {
          controller.add(const DoneEvent(stopReason: 'cancelled'));
        } else {
          controller.add(ErrorEvent(
            _friendlyError(e.response?.data, e.message),
            statusCode: e.response?.statusCode,
          ));
        }
      } catch (e) {
        AppLog.e('openai-client', e);
        controller.add(ErrorEvent('Unexpected error: $e'));
      } finally {
        await controller.close();
      }
    }

    unawaited(run());
    return controller.stream;
  }

  /// টেস্টের জন্য খোলা হেল্পার (production কোড সরাসরি ব্যবহার করবে না)।
  static LlmEvent? decodeChunkPublic(String payload) =>
      _decodeChunk(payload, {});

  /// একটি SSE chunk-কে ইভেন্টে রূপ দেয় (pure — টেস্টযোগ্য)।
  static LlmEvent? _decodeChunk(
    String payload,
    Map<String, _PartialToolCall> pendingToolCalls,
  ) {
    dynamic json;
    try {
      json = jsonDecode(payload);
    } catch (_) {
      return ErrorEvent('Malformed JSON from provider: $payload');
    }
    if (json is! Map<String, dynamic>) return null;
    final choices = json['choices'];
    if (choices is List && choices.isNotEmpty) {
      final delta = choices.first['delta'];
      if (delta is Map<String, dynamic>) {
        final reasoning = delta['reasoning'] ?? delta['reasoning_content'];
        if (reasoning is String && reasoning.isNotEmpty) {
          return ReasoningDelta(reasoning);
        }
        final content = delta['content'];
        if (content is String && content.isNotEmpty) {
          return TextDelta(content);
        }
        final toolCalls = delta['tool_calls'];
        if (toolCalls is List) {
          for (final tc in toolCalls) {
            if (tc is! Map<String, dynamic>) continue;
            final index = (tc['index'] ?? 0).toString();
            final partial = pendingToolCalls.putIfAbsent(
                index, () => _PartialToolCall());
            final id = tc['id'];
            if (id is String) partial.id = id;
            final fn = tc['function'];
            if (fn is Map<String, dynamic>) {
              final name = fn['name'];
              if (name is String) partial.name.write(name);
              final args = fn['arguments'];
              if (args is String) partial.arguments.write(args);
            }
            if (partial.isComplete) {
              pendingToolCalls.remove(index);
              return ToolCallCompleted(partial.toToolCall());
            }
          }
          return const ToolCallDelta('');
        }
      }
    }
    final usage = json['usage'];
    if (usage is Map<String, dynamic>) {
      return UsageEvent(Usage(
        tokensIn: (usage['prompt_tokens'] ?? 0) as int,
        tokensOut: (usage['completion_tokens'] ?? 0) as int,
      ));
    }
    return null;
  }

  static String _friendlyError(dynamic body, String? fallback) {
    if (body is Map<String, dynamic>) {
      final err = body['error'];
      if (err is Map<String, dynamic> && err['message'] is String) {
        return err['message'] as String;
      }
      if (err is String) return err;
    }
    return fallback ?? 'Unknown provider error';
  }

  /// টেস্টের জন্য public helper — vision payload যাচাই।
  static List<Map<String, dynamic>> encodeMessagesPublic(
          List<LlmMessage> msgs) =>
      _encodeMessages(msgs);

  static List<Map<String, dynamic>> _encodeMessages(List<LlmMessage> msgs) {
    return [
      for (final m in msgs)
        if (m.role == 'assistant' && m.toolCalls.isNotEmpty)
          {
            'role': 'assistant',
            if (m.content.isNotEmpty) 'content': m.content,
            'tool_calls': [
              for (final tc in m.toolCalls)
                {
                  'id': tc.id,
                  'type': 'function',
                  'function': {
                    'name': tc.name,
                    'arguments': jsonEncode(tc.arguments),
                  },
                },
            ],
          }
        else if (m.role == 'tool')
          {
            'role': 'tool',
            'tool_call_id': m.toolCallId,
            'content': m.content,
          }
        else if (m.images.isNotEmpty)
          {
            'role': m.role,
            'content': [
              {'type': 'text', 'text': m.content},
              for (final img in m.images)
                {
                  'type': 'image_url',
                  'image_url': {'url': 'data:${img.mimeType};base64,${img.base64}'},
                },
            ],
          }
        else
          {'role': m.role, 'content': m.content},
    ];
  }

  static List<Map<String, dynamic>> _encodeTools(List<ToolSpec> tools) {
    return [
      for (final t in tools)
        {
          'type': 'function',
          'function': {
            'name': t.name,
            'description': t.description,
            'parameters': t.parametersJsonSchema,
          },
        },
    ];
  }
}

class _PartialToolCall {
  final StringBuffer arguments = StringBuffer();
  final StringBuffer name = StringBuffer();
  String? id;

  bool get isComplete => id != null && name.isNotEmpty && arguments.isNotEmpty;

  ToolCall toToolCall() {
    Map<String, dynamic> args;
    try {
      final decoded = jsonDecode(arguments.toString());
      args = decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      args = {'_raw': arguments.toString()};
    }
    return ToolCall(id: id ?? '', name: name.toString(), arguments: args);
  }
}
