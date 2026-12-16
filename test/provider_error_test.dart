import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/data/providers/dio_error.dart';
import 'package:seek_hunter/data/providers/provider_repository.dart';

DioException _withData(dynamic data, {int statusCode = 400}) {
  final options = RequestOptions(path: '/test');
  return DioException(
    requestOptions: options,
    response: Response<dynamic>(
      requestOptions: options,
      statusCode: statusCode,
      data: data,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('stream error body (ResponseBody) is read and message extracted',
      () async {
    final body = ResponseBody.fromBytes(
      Uint8List.fromList(
        jsonEncode({
          'error': {
            'code': 404,
            'message': "models/gemini-1.5-pro is not found for API version",
            'status': 'NOT_FOUND',
          }
        }).codeUnits,
      ),
      404,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

    final msg = await describeDioError(_withData(body));
    expect(msg, contains('models/gemini-1.5-pro is not found for API version'));
  });

  test('OpenAI-compatible JSON error map is decoded', () async {
    final msg = await describeDioError(_withData({
      'error': {'message': 'Incorrect API key provided', 'type': 'auth_error'}
    }));
    expect(msg, contains('Incorrect API key provided'));
  });

  test('Anthropic JSON error map is decoded', () async {
    final msg = await describeDioError(_withData({
      'type': 'error',
      'error': {'type': 'authentication_error', 'message': 'invalid x-api-key'}
    }));
    expect(msg, contains('invalid x-api-key'));
  });

  test('plain text error body falls back to truncated text', () async {
    final msg = await describeDioError(_withData('plain gateway error'));
    expect(msg, contains('plain gateway error'));
  });

  test('stream error with non-JSON body falls back to raw text', () async {
    final body = ResponseBody.fromBytes(
      Uint8List.fromList('upstream timeout'.codeUnits),
      502,
    );
    final msg = await describeDioError(_withData(body));
    expect(msg, contains('upstream timeout'));
  });

  test('empty / non-HTTP errors fall back to a readable message', () async {
    final options = RequestOptions(path: '/test');
    final e = DioException(
      requestOptions: options,
      type: DioExceptionType.connectionTimeout,
      message: 'connection timed out',
    );
    expect(await describeDioError(e, fallback: 'Gemini error'),
        'connection timed out');
  });

  test('pickBestChatModel prefers new active flash over deprecated models',
      () {
    final picked = ProviderRepository.pickBestChatModel([
      const ModelInfo(modelId: 'gemini-1.0-pro', displayName: 'gemini-1.0-pro'),
      const ModelInfo(modelId: 'gemini-2.5-flash', displayName: 'gemini-2.5-flash'),
      const ModelInfo(
        modelId: 'embedding-001',
        displayName: 'embedding-001',
        supportsTools: false,
      ),
    ]);
    expect(picked, 'gemini-2.5-flash');
  });

  test('pickBestChatModel skips embedding/tts/image models', () {
    final picked = ProviderRepository.pickBestChatModel([
      const ModelInfo(
        modelId: 'text-embedding-3-small',
        displayName: 'text-embedding-3-small',
      ),
      const ModelInfo(
        modelId: 'mistral-large-latest',
        displayName: 'mistral-large-latest',
      ),
    ]);
    expect(picked, 'mistral-large-latest');
  });

  test('universal non-chat exclusion: whisper/guard/tts never auto-selected',
      () {
    final picked = ProviderRepository.pickBestChatModel([
      const ModelInfo(
        modelId: 'llama-guard-3-8b',
        displayName: 'llama-guard-3-8b',
      ),
      const ModelInfo(
        modelId: 'whisper-large-v3-turbo',
        displayName: 'whisper-large-v3-turbo',
      ),
      const ModelInfo(
        modelId: 'playai-tts',
        displayName: 'playai-tts',
      ),
      const ModelInfo(
        modelId: 'llama-3.3-70b-versatile',
        displayName: 'llama-3.3-70b-versatile',
      ),
    ], providerHint: 'Groq https://api.groq.com/openai/v1');
    expect(picked, 'llama-3.3-70b-versatile');
  });

  test('Gemini priority: gemini-2.5-flash first, embedding skipped', () {
    final picked = ProviderRepository.pickBestChatModel([
      const ModelInfo(modelId: 'gemini-2.0-flash', displayName: 'x'),
      const ModelInfo(
        modelId: 'text-embedding-004',
        displayName: 'e',
        supportsTools: false,
      ),
      const ModelInfo(modelId: 'gemini-2.5-flash', displayName: 'x'),
      const ModelInfo(modelId: 'gemini-2.5-flash-lite', displayName: 'x'),
    ], providerHint: 'Gemini generativelanguage.googleapis.com');
    expect(picked, 'gemini-2.5-flash');
  });

  test('DeepSeek priority: deepseek-chat before reasoner', () {
    final picked = ProviderRepository.pickBestChatModel([
      const ModelInfo(modelId: 'deepseek-reasoner', displayName: 'r'),
      const ModelInfo(modelId: 'deepseek-chat', displayName: 'c'),
    ], providerHint: 'DeepSeek api.deepseek.com');
    expect(picked, 'deepseek-chat');
  });

  test('Anthropic priority: newest sonnet picked', () {
    final picked = ProviderRepository.pickBestChatModel([
      const ModelInfo(modelId: 'claude-3-5-haiku-20241022', displayName: 'h'),
      const ModelInfo(modelId: 'claude-sonnet-4-20250514', displayName: 's'),
    ], providerHint: 'Claude api.anthropic.com');
    expect(picked, 'claude-sonnet-4-20250514');
  });

  test('crisp error: 401 becomes "401: Invalid API Key — <reason>"', () async {
    final body = ResponseBody.fromBytes(
      Uint8List.fromList(
        jsonEncode({
          'error': {'message': 'API key not valid. Please pass a valid API key.'}
        }).codeUnits,
      ),
      401,
    );
    final msg = await describeDioError(_withData(body, statusCode: 401));
    expect(msg.startsWith('401: Invalid API Key'), isTrue);
    expect(msg.contains('API key not valid'), isTrue);
  });

  test('crisp error: 429 maps to quota/rate limit wording', () async {
    final body = ResponseBody.fromBytes(
      Uint8List.fromList(jsonEncode({'error': {'message': 'limit'}}).codeUnits),
      429,
    );
    final msg = await describeDioError(_withData(body, statusCode: 429));
    expect(msg.contains('429: Quota/Rate limit exceeded'), isTrue);
  });
}
