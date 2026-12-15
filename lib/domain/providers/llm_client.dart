import '../models/models.dart';

/// সব প্রোভাইডার অ্যাডাপ্টারের একক ইন্টারফেস (মাস্টার প্রম্পট §4.6)।
/// ইভেন্ট স্ট্রিম শেষ হলে মডেলের উত্তর সম্পূর্ণ ধরা হয়।
abstract class LlmClient {
  Stream<LlmEvent> streamChat({
    required List<LlmMessage> messages,
    List<ToolSpec> tools = const [],
    LlmOptions options = const LlmOptions(),
  });
}

/// অ্যাডাপ্টার তৈরির সহায়ক: কোন apiFormat-এ কোন ক্লাস।
/// 'openai' (ডিফল্ট), 'gemini', 'anthropic' (Advanced)।
String normalizeApiFormat(String raw) {
  final v = raw.trim().toLowerCase();
  if (v == 'gemini' || v == 'anthropic') return v;
  return 'openai';
}
