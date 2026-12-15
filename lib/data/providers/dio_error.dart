import 'dart:convert';

import 'package:dio/dio.dart';

/// DioException থেকে প্রোভাইডারের আসল JSON error message বের করা।
///
/// ResponseType.stream দিয়ে কল করলে error-এ `e.response.data` একটি
/// [ResponseBody] হয় — toString() করলে "Instance of 'ResponseBody'" ছাপায়।
/// এই হেল্পার স্ট্রিমের আসল টেক্সট পড়ে JSON থেকে প্রোভাইডারের
/// (Gemini / OpenAI-compatible / Anthropic) error message দেয়।
Future<String> describeDioError(
  DioException e, {
  String fallback = 'Unknown error',
}) async {
  try {
    final data = e.response?.data;
    if (data is ResponseBody) {
      final text = await utf8.decoder.bind(data.stream).join();
      return _extractFromText(text, e, fallback);
    }
    if (data is String) {
      return _extractFromText(data, e, fallback);
    }
    if (data is Map) {
      final msg = extractJsonErrorMessage(
        Map<String, dynamic>.from(data),
      );
      return msg ?? _statusLine(e, fallback);
    }
    return _statusLine(e, fallback);
  } catch (_) {
    return _statusLine(e, fallback);
  }
}

/// টেক্সট থেকে JSON error message বের করে; JSON না হলে কাটা কাঁচা টেক্সট।
String _extractFromText(String text, DioException e, String fallback) {
  final t = text.trim();
  if (t.isEmpty) return _statusLine(e, fallback);
  try {
    final json = jsonDecode(t);
    if (json is Map<String, dynamic>) {
      final msg = extractJsonErrorMessage(json);
      if (msg != null) return msg;
    }
  } catch (_) {}
  return t.length > 400 ? '${t.substring(0, 400)}…' : t;
}

/// প্রোভাইডারের JSON error body থেকে মানব-পাঠযোগ্য message:
/// - Gemini: `{"error": {"message": "...", "status": "..."}}`
/// - OpenAI-compatible: `{"error": {"message": "...", "type": "..."}}`
/// - Anthropic: `{"type": "error", "error": {"type": "...", "message": "..."}}`
String? extractJsonErrorMessage(Map<String, dynamic> json) {
  final err = json['error'];
  if (err is Map<String, dynamic>) {
    final msg = err['message'];
    if (msg is String && msg.isNotEmpty) return msg;
    final type = err['type'];
    if (type is String && type.isNotEmpty) return type;
  }
  if (err is String && err.isNotEmpty) return err;
  final msg = json['message'];
  if (msg is String && msg.isNotEmpty) return msg;
  return null;
}

String _statusLine(DioException e, String fallback) {
  final code = e.response?.statusCode;
  if (code != null) return '$fallback (HTTP $code)';
  return e.message ?? fallback;
}
