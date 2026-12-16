import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/data/voice/groq_whisper.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final Response<Uint8List> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final response = handler(options);
    final bytes = response.data ?? Uint8List(0);
    return ResponseBody.fromBytes(
      bytes,
      response.statusCode ?? 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('GroqWhisperClient exposes the documented endpoint and model', () {
    expect(
      GroqWhisperClient.endpoint,
      'https://api.groq.com/openai/v1/audio/transcriptions',
    );
    expect(GroqWhisperClient.model, 'whisper-large-v3-turbo');
  });

  test('transcribe sends multipart with model + file and parses JSON text',
      () async {
    final tmp = Directory.systemTemp.createTempSync('whisper_test');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final audio = File('${tmp.path}/voice_test.m4a')
      ..writeAsBytesSync([1, 2, 3, 4]);

    RequestOptions? captured;
    final dio = Dio();
    dio.httpClientAdapter = _FakeAdapter((options) {
      captured = options;
      final body =
          Uint8List.fromList('{"text":"  hello world "}'.codeUnits);
      return Response<Uint8List>(
        requestOptions: options,
        statusCode: 200,
        data: Uint8List.fromList(body),
      );
    });

    final client = GroqWhisperClient(dio: dio);
    final text = await client.transcribe(audioPath: audio.path, apiKey: 'gsk_x');

    expect(text, 'hello world');
    expect(captured!.uri.toString(), GroqWhisperClient.endpoint);
    expect(captured!.headers['Authorization'], 'Bearer gsk_x');
    final form = captured!.data as FormData;
    expect(
      form.fields.any((f) => f.key == 'model' && f.value == 'whisper-large-v3-turbo'),
      isTrue,
    );
    expect(
      form.fields.any((f) => f.key == 'response_format' && f.value == 'json'),
      isTrue,
    );
    expect(form.files.any((f) => f.key == 'file'), isTrue);
  });

  test('transcribe returns null on HTTP error so caller falls back to local',
      () async {
    final tmp = Directory.systemTemp.createTempSync('whisper_test_err');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final audio = File('${tmp.path}/voice_test.m4a')
      ..writeAsBytesSync([1, 2, 3]);

    final dio = Dio();
    dio.httpClientAdapter = _FakeAdapter((options) {
      final body = Uint8List.fromList('{"error":"rate limited"}'.codeUnits);
      return Response<Uint8List>(
        requestOptions: options,
        statusCode: 429,
        data: Uint8List.fromList(body),
      );
    });

    final client = GroqWhisperClient(dio: dio);
    final text = await client.transcribe(audioPath: audio.path, apiKey: 'gsk_x');
    expect(text, isNull);
  });

  test('transcribe returns null on malformed JSON instead of crashing',
      () async {
    final tmp = Directory.systemTemp.createTempSync('whisper_test_bad');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final audio = File('${tmp.path}/voice_test.m4a')
      ..writeAsBytesSync([9, 9]);

    final dio = Dio();
    dio.httpClientAdapter = _FakeAdapter((options) {
      final body = Uint8List.fromList('not json at all'.codeUnits);
      return Response<Uint8List>(
        requestOptions: options,
        statusCode: 200,
        data: Uint8List.fromList(body),
      );
    });

    final client = GroqWhisperClient(dio: dio);
    final text = await client.transcribe(audioPath: audio.path, apiKey: 'k');
    expect(text, isNull);
  });

  test('deleteRecording removes the temp file and tolerates missing files',
      () async {
    final tmp = Directory.systemTemp.createTempSync('whisper_test_del');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final audio = File('${tmp.path}/voice_del.m4a')
      ..writeAsBytesSync([1]);

    GroqWhisperClient.deleteRecording(audio.path);
    expect(audio.existsSync(), isFalse);

    GroqWhisperClient.deleteRecording(audio.path);
  });

  test('transcribe sends language + Banglish-lock prompt when provided',
      () async {
    final tmp = Directory.systemTemp.createTempSync('whisper_test_lang');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final audio = File('${tmp.path}/voice_bn.m4a')..writeAsBytesSync([1, 2]);

    RequestOptions? captured;
    final dio = Dio();
    dio.httpClientAdapter = _FakeAdapter((options) {
      captured = options;
      final body = Uint8List.fromList(utf8.encode('{"text":"বাংলা লেখা"}'));
      return Response<Uint8List>(
        requestOptions: options,
        statusCode: 200,
        data: body,
      );
    });

    final client = GroqWhisperClient(dio: dio);
    final text = await client.transcribe(
      audioPath: audio.path,
      apiKey: 'gsk_x',
      language: 'bn',
      prompt: 'বাংলায় পরিষ্কারভাবে লিখুন।',
    );

    expect(text, 'বাংলা লেখা');
    final form = captured!.data as FormData;
    expect(form.fields.any((f) => f.key == 'language' && f.value == 'bn'),
        isTrue);
    expect(
      form.fields.any((f) => f.key == 'prompt' && f.value.contains('বাংলায়')),
      isTrue,
    );
  });
}
