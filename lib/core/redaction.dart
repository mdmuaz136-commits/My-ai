/// M10 (§17): সিক্রেট রিড্যাকশন — টুল আউটপুট/লগে কী যাওয়ার আগে
/// পরিচিত সিক্রেট প্যাটার্ন ও নির্দিষ্ট ভ্যালু মুছে ফেলা। Pure ফাংশন — টেস্টযোগ্য।
library;

/// সাধারণ সিক্রেট প্যাটার্ন: Bearer টোকেন, OpenAI sk-, GitHub PAT,
/// AWS AKIA, Gemini AIza, generic api_key=… ইত্যাদি।
final List<RegExp> _secretPatterns = [
  RegExp(r'Bearer\s+[A-Za-z0-9\-._~+/]+=*', caseSensitive: false),
  RegExp(r'\bsk-[A-Za-z0-9]{16,}\b'),
  RegExp(r'\bgh[pousr]_[A-Za-z0-9]{20,}\b'),
  RegExp(r'\bgithub_pat_[A-Za-z0-9_]{20,}\b'),
  RegExp(r'\bAKIA[0-9A-Z]{16}\b'),
  RegExp(r'\bAIza[0-9A-Za-z\-_]{30,}\b'),
  RegExp(r'(?:api[_-]?key|token|password|secret)\s*[=:]\s*\S+',
      caseSensitive: false),
];

/// ব্যবহারকারীর নিজের সিক্রেটগুলো [secrets]-এ দিলে সেগুলোও █████ হয়ে যায়।
String redactSecrets(String input, {List<String> secrets = const []}) {
  var out = input;
  for (final s in secrets) {
    if (s.length >= 6) out = out.replaceAll(s, '█████');
  }
  for (final p in _secretPatterns) {
    out = out.replaceAllMapped(p, (m) {
      final v = m.group(0)!;
      final prefix = v.contains(' ') && !v.contains('=')
          ? '${v.split(' ').first} '
          : '';
      return '$prefix█████';
    });
  }
  return out;
}
