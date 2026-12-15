import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/logger.dart';
import '../../domain/models/models.dart';
import '../../domain/providers/llm_client.dart';
import 'dio_error.dart';
import 'sse_parser.dart';

/// Google Gemini নেটিভ API (streamGenerateContent, SSE)।
class GeminiClient implements LlmClient {
  GeminiClient({
    required this.baseUrl,
    required this.apiKey,
    required this.modelId,
    Dio? dio,
  }) : _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = _normalizeBaseUrl(baseUrl)
      ..queryParameters['key'] = apiKey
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
    if (!u.contains('generativelanguage')) {
      // ডিফল্ট Gemini এন্ডপয়েন্ট।
      u = 'https://generativelanguage.googleapis.com/v1beta';
    }
    return u;
  }

  /// টেস্টের জন্য public helper — Gemini parts (inlineData সহ) যাচাই।
  static List<Map<String, dynamic>> encodePartsPublic(LlmMessage m) => [
        {'text': m.content},
        for (final img in m.images)
          {
            'inlineData': {'mimeType': img.mimeType, 'data': img.base64},
          },
      ];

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
          '/models/$modelId:streamGenerateContent',
          queryParameters: {'alt': 'sse'},
          data: {
            'contents': [
              for (final m in messages)
                if (m.role != 'system')
                  {
                    'role': m.role == 'assistant' ? 'model' : 'user',
                    'parts': [
                      {'text': m.content},
                      for (final img in m.images)
                        {
                          'inlineData': {
                            'mimeType': img.mimeType,
                            'data': img.base64,
                          },
                        },
                    ],
                  },
            ],
            if (messages.any((m) => m.role == 'system'))
              'systemInstruction': {
                'parts': [
                  {
                    'text': messages
                        .firstWhere((m) => m.role == 'system')
                        .content,
                  },
                ],
              },
            if (options.temperature != null)
              'generationConfig': {'temperature': options.temperature},
          },
          options: Options(responseType: ResponseType.stream),
        );

        final parser = SseParser();
        await for (final chunk
            in response.data!.stream.cast<List<int>>().transform(utf8.decoder)) {
          if (options.cancelToken?.isCancelled ?? false) {
            controller.add(const DoneEvent(stopReason: 'cancelled'));
            break;
          }
          for (final payload in parser.add(chunk)) {
            final event = _decodeChunk(payload);
            if (event != null) controller.add(event);
          }
        }
        controller.add(const DoneEvent());
      } on DioException catch (e) {
        if (options.cancelToken?.isCancelled ?? false) {
          controller.add(const DoneEvent(stopReason: 'cancelled'));
        } else {
          controller.add(ErrorEvent(
            await describeDioError(e, fallback: e.message ?? 'Gemini error'),
            statusCode: e.response?.statusCode,
          ));
        }
      } catch (e) {
        AppLog.e('gemini-client', e);
        controller.add(ErrorEvent('Unexpected error: $e'));
      } finally {
        await controller.close();
      }
    }

    unawaited(run());
    return controller.stream;
  }

  static LlmEvent? _decodeChunk(String payload) {
    dynamic json;
    try {
      json = jsonDecode(payload);
    } catch (_) {
      return ErrorEvent('Malformed JSON from Gemini: $payload');
    }
    if (json is! Map<String, dynamic>) return null;
    final candidates = json['candidates'];
    if (candidates is List && candidates.isNotEmpty) {
      final parts = candidates.first['content']?['parts'];
      if (parts is List) {
        final buffer = StringBuffer();
        for (final p in parts) {
          if (p is Map<String, dynamic> && p['text'] is String) {
            buffer.write(p['text']);
          }
        }
        if (buffer.isNotEmpty) return TextDelta(buffer.toString());
      }
    }
    final usage = json['usageMetadata'];
    if (usage is Map<String, dynamic>) {
      return UsageEvent(Usage(
        tokensIn: (usage['promptTokenCount'] ?? 0) as int,
        tokensOut: (usage['candidatesTokenCount'] ?? 0) as int,
      ));
    }
    return null;
  }
}
