import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/logger.dart';
import '../../domain/models/models.dart';
import '../../domain/providers/llm_client.dart';
import 'dio_error.dart';
import 'sse_parser.dart';

/// Anthropic (Claude) Messages API অ্যাডাপ্টার।
/// POST {baseUrl}/messages, stream: true (SSE)।
/// - `x-api-key` + `anthropic-version: 2023-06-01` হেডার
/// - system প্রম্পট আলাদা top-level ফিল্ডে
/// - tool_use / tool_result ব্লক, ছবি base64 content block
class AnthropicClient implements LlmClient {
  AnthropicClient({
    required this.baseUrl,
    required this.apiKey,
    required this.modelId,
    Dio? dio,
  }) : _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = _normalizeBaseUrl(baseUrl)
      ..headers['x-api-key'] = apiKey
      ..headers['anthropic-version'] = '2023-06-01'
      ..headers['Content-Type'] = 'application/json'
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

    Future<void> run() async {
      try {
        final response = await _dio.post<ResponseBody>(
          '/messages',
          data: {
            'model': modelId,
            'max_tokens': options.maxTokens ?? 4096,
            if (options.temperature != null) 'temperature': options.temperature,
            if (messages.any((m) => m.role == 'system'))
              'system': messages
                  .where((m) => m.role == 'system')
                  .map((m) => m.content)
                  .join('\n\n'),
            'messages': encodeMessagesPublic(messages),
            if (tools.isNotEmpty) 'tools': _encodeTools(tools),
            'stream': true,
          },
          options: Options(responseType: ResponseType.stream),
        );

        final parser = SseParser();
        final decoder = AnthropicSseDecoder();
        await for (final chunk
            in response.data!.stream.cast<List<int>>().transform(utf8.decoder)) {
          if (options.cancelToken?.isCancelled ?? false) {
            controller.add(const DoneEvent(stopReason: 'cancelled'));
            break;
          }
          for (final payload in parser.add(chunk)) {
            for (final event in decoder.add(payload)) {
              controller.add(event);
            }
          }
        }
        controller.add(const DoneEvent());
      } on DioException catch (e) {
        if (options.cancelToken?.isCancelled ?? false) {
          controller.add(const DoneEvent(stopReason: 'cancelled'));
        } else {
          controller.add(ErrorEvent(
            await describeDioError(e, fallback: e.message ?? 'Anthropic error'),
            statusCode: e.response?.statusCode,
          ));
        }
      } catch (e) {
        AppLog.e('anthropic-client', e);
        controller.add(ErrorEvent('Unexpected error: $e'));
      } finally {
        await controller.close();
      }
    }

    unawaited(run());
    return controller.stream;
  }

  static List<Map<String, dynamic>> _encodeTools(List<ToolSpec> tools) => [
        for (final t in tools)
          {
            'name': t.name,
            'description': t.description,
            'input_schema': t.parametersJsonSchema,
          },
      ];

  /// টেস্টের জন্য public — LlmMessage তালিকাকে Anthropic messages অ্যারেতে
  /// রূপান্তর (system বাদ — সেটা top-level)।
  static List<Map<String, dynamic>> encodeMessagesPublic(
      List<LlmMessage> msgs) {
    final out = <Map<String, dynamic>>[];
    for (final m in msgs) {
      if (m.role == 'system') continue;
      if (m.role == 'tool') {
        out.add({
          'role': 'user',
          'content': [
            {
              'type': 'tool_result',
              'tool_use_id': m.toolCallId ?? '',
              'content': m.content,
            },
          ],
        });
      } else if (m.role == 'assistant') {
        out.add({
          'role': 'assistant',
          'content': [
            if (m.content.isNotEmpty) {'type': 'text', 'text': m.content},
            for (final c in m.toolCalls)
              {
                'type': 'tool_use',
                'id': c.id,
                'name': c.name,
                'input': c.arguments,
              },
          ],
        });
      } else {
        out.add({
          'role': 'user',
          'content': [
            {'type': 'text', 'text': m.content},
            for (final img in m.images)
              {
                'type': 'image',
                'source': {
                  'type': 'base64',
                  'media_type': img.mimeType,
                  'data': img.base64,
                },
              },
          ],
        });
      }
    }
    return out;
  }
}

/// Anthropic SSE ইভেন্ট ডিকোডার — content_block_start/delta/stop,
/// message_delta (stop_reason, usage), message_start (input tokens)।
/// stateful: tool_use ব্লক জুড়ে input JSON জমা রাখে।
class AnthropicSseDecoder {
  final StringBuffer _text = StringBuffer();
  final StringBuffer _toolJson = StringBuffer();
  String? _toolId;
  String? _toolName;
  String? _stopReason;

  List<LlmEvent> add(String payload) {
    final events = <LlmEvent>[];
    dynamic json;
    try {
      json = jsonDecode(payload);
    } catch (_) {
      return [ErrorEvent('Malformed JSON from Anthropic: $payload')];
    }
    if (json is! Map<String, dynamic>) return const [];

    switch (json['type']) {
      case 'content_block_start':
        final block = json['content_block'];
        if (block is Map<String, dynamic> && block['type'] == 'tool_use') {
          _toolId = block['id'] as String?;
          _toolName = block['name'] as String?;
          _toolJson.clear();
          final input = block['input'];
          if (input is Map && input.isNotEmpty) {
            _toolJson.write(jsonEncode(input));
          }
        }
      case 'content_block_delta':
        final delta = json['delta'];
        if (delta is! Map<String, dynamic>) break;
        if (delta['type'] == 'text_delta' && delta['text'] is String) {
          final text = delta['text'] as String;
          if (text.isNotEmpty) {
            _text.write(text);
            events.add(TextDelta(text));
          }
        } else if (delta['type'] == 'input_json_delta' &&
            delta['partial_json'] is String) {
          _toolJson.write(delta['partial_json'] as String);
        }
      case 'content_block_stop':
        if (_toolId != null) {
          Map<String, dynamic> args = {};
          try {
            final raw = _toolJson.toString();
            args = raw.isEmpty
                ? {}
                : jsonDecode(raw) as Map<String, dynamic>;
          } catch (e) {
            events.add(ErrorEvent(
                'Malformed tool arguments from Anthropic: ${_toolJson.toString()}'));
          }
          events.add(ToolCallCompleted(ToolCall(
            id: _toolId!,
            name: _toolName ?? '',
            arguments: args,
          )));
          _toolId = null;
          _toolName = null;
          _toolJson.clear();
        }
        _text.clear();
      case 'message_delta':
        final delta = json['delta'];
        if (delta is Map<String, dynamic> && delta['stop_reason'] is String) {
          _stopReason = delta['stop_reason'] as String;
        }
        final usage = json['usage'];
        if (usage is Map<String, dynamic>) {
          events.add(UsageEvent(Usage(
            tokensOut: (usage['output_tokens'] ?? 0) as int,
          )));
        }
      case 'message_start':
        final message = json['message'];
        if (message is Map<String, dynamic>) {
          final usage = message['usage'];
          if (usage is Map<String, dynamic>) {
            events.add(UsageEvent(Usage(
              tokensIn: (usage['input_tokens'] ?? 0) as int,
            )));
          }
        }
      case 'error':
        final err = json['error'];
        events.add(ErrorEvent(
          err is Map<String, dynamic>
              ? '${err['type'] ?? 'error'}: ${err['message'] ?? ''}'
              : 'Anthropic stream error',
        ));
    }
    return events;
  }

  /// স্ট্রিম শেষে stop_reason — 'tool_use' হলে এজেন্ট টুল-কল চালাবে।
  String? get stopReason => _stopReason;
}
