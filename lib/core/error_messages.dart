/// M10 (§17): ব্যবহারকারীর বোঝার উপযোগী bn/en এরর বার্তা —
/// কাঁচা এরর থেকে শ্রেণি বের করে localization key দেয়। Pure ফাংশন।
enum FriendlyError {
  network,
  auth,
  rateLimit,
  server,
  none,
}

FriendlyError classifyError(String rawError) {
  final r = rawError.toLowerCase();
  if (r.contains('401') || r.contains('403') || r.contains('invalid api key') ||
      r.contains('unauthorized') || r.contains('permission')) {
    return FriendlyError.auth;
  }
  if (r.contains('429') || r.contains('rate limit') || r.contains('quota')) {
    return FriendlyError.rateLimit;
  }
  if (r.contains('timeout') || r.contains('timed out') ||
      r.contains('connection') || r.contains('socket') ||
      r.contains('network')) {
    return FriendlyError.network;
  }
  if (RegExp(r'5\d\d').hasMatch(r) || r.contains('server error')) {
    return FriendlyError.server;
  }
  return FriendlyError.none;
}

/// শ্রেণি অনুযায়ী সহজ বার্তা — ব্যবহারকারীর ভাষা (bn/en) অনুযায়ী।
/// চেনা শ্রেণি না হলে কাঁচা এররটাই ফেরত দেয়।
String friendlyErrorMessage(String raw, {String language = 'en'}) {
  final bn = language == 'bn';
  switch (classifyError(raw)) {
    case FriendlyError.network:
      return bn
          ? 'নেটওয়ার্ক সমস্যা — ইন্টারনেট সংযোগ দেখে আবার চেষ্টা করুন।'
          : 'Network problem — check your connection and try again.';
    case FriendlyError.auth:
      return bn
          ? 'API কী ভুল বা অনুমতি নেই — Settings → AI providers চেক করুন।'
          : 'API key invalid or unauthorized — check Settings → AI providers.';
    case FriendlyError.rateLimit:
      return bn
          ? 'রেট লিমিট/কোটা শেষ — একটু পরে আবার চেষ্টা করুন।'
          : 'Rate limit or quota reached — try again later.';
    case FriendlyError.server:
      return bn
          ? 'প্রোভাইডারের সার্ভারে সমস্যা — পরে আবার চেষ্টা করুন।'
          : 'Provider server problem — try again later.';
    case FriendlyError.none:
      return raw;
  }
}
