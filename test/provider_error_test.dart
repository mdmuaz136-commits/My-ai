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
    expect(msg, 'models/gemini-1.5-pro is not found for API version');
  });

  test('OpenAI-compatible JSON error map is decoded', () async {
    final msg = await describeDioError(_withData({
      'error': {'message': 'Incorrect API key provided', 'type': 'auth_error'}
    }));
    expect(msg, 'Incorrect API key provided');
  });

  test('Anthropic JSON error map is decoded', () async {
    final msg = await describeDioError(_withData({
      'type': 'error',
      'error': {'type': 'authentication_error', 'message': 'invalid x-api-key'}
    }));
    expect(msg, 'invalid x-api-key');
  });

  test('plain text error body falls back to truncated text', () async {
    final msg = await describeDioError(_withData('plain gateway error'));
    expect(msg, 'plain gateway error');
  });

  test('stream error with non-JSON body falls back to raw text', () async {
    final body = ResponseBody.fromBytes(
      Uint8List.fromList('upstream timeout'.codeUnits),
      502,
    );
    final msg = await describeDioError(_withData(body));
    expect(msg, 'upstream timeout');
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
      ModelInfo(modelId: 'gemini-1.0-pro', displayName: 'gemini-1.0-pro'),
      ModelInfo(modelId: 'gemini-2.5-flash', displayName: 'gemini-2.5-flash'),
      ModelInfo(
        modelId: 'embedding-001',
        displayName: 'embedding-001',
        supportsTools: false,
      ),
    ]);
    expect(picked, 'gemini-2.5-flash');
  });

  test('pickBestChatModel skips embedding/tts/image models', () {
    final picked = ProviderRepository.pickBestChatModel([
      ModelInfo(
        modelId: 'text-embedding-3-small',
        displayName: 'text-embedding-3-small',
      ),
      ModelInfo(
        modelId: 'mistral-large-latest',
        displayName: 'mistral-large-latest',
      ),
    ]);
    expect(picked, 'mistral-large-latest');
  });
}
