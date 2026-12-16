import 'dart:io';

import 'package:dio/dio.dart';

import '../../core/logger.dart';

/// Groq Whisper (whisper-large-v3-turbo) voice transcription ক্লায়েন্ট।
/// রেকর্ড করা .m4a ফাইল multipart POST দিয়ে পাঠায় — মিশ্র বাংলা+ইংরেজিতে
/// দুর্দান্ত কাজ করে। যেকোনো ব্যর্থতায় null ফেরত দেয়, তাই কলার নীরবে
/// লোকাল speech_to_text-এ fallback করতে পারে।
class GroqWhisperClient {
  GroqWhisperClient({Dio? dio, this.timeout = const Duration(seconds: 60)})
      : _dio = dio ?? Dio();

  final Dio _dio;
  final Duration timeout;

  static const String endpoint =
      'https://api.groq.com/openai/v1/audio/transcriptions';
  static const String model = 'whisper-large-v3-turbo';

  /// সফল হলে স্বীকৃত টেক্সট; ব্যর্থ/অফলাইন/টাইমআউটে null (fallback সংকেত)।
  /// [prompt] — Whisper-কে ভাষা/শৈলী ইঙ্গিত দেয় (বাংলা লিপি লক করতে কাজে লাগে)।
  Future<String?> transcribe({
    required String audioPath,
    required String apiKey,
    String? language,
    String? prompt,
  }) async {
    try {
      final form = FormData.fromMap({
        'model': model,
        'response_format': 'json',
        if (language != null && language.isNotEmpty) 'language': language,
        if (prompt != null && prompt.isNotEmpty) 'prompt': prompt,
        'file': await MultipartFile.fromFile(audioPath,
            filename: 'voice.m4a',
            contentType: DioMediaType('audio', 'mp4')),
      });
      final res = await _dio.post<Map<String, dynamic>>(
        endpoint,
        data: form,
        options: Options(
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'multipart/form-data',
          },
          sendTimeout: timeout,
          receiveTimeout: timeout,
        ),
      );
      final text = res.data?['text'];
      final out = text is String ? text.trim() : '';
      if (out.isEmpty) {
        AppLog.d('whisper', 'Groq returned empty transcription');
        return null;
      }
      return out;
    } catch (e) {
      AppLog.e('whisper', e);
      return null;
    }
  }

  /// রেকর্ডিং বাতিল হলে temp অডিও ফাইল মুছে ফেলা।
  static void deleteRecording(String path) {
    try {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }
}
