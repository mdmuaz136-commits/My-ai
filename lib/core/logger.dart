import 'package:flutter/foundation.dart';

/// সহজ লগার।
/// নিয়ম: কখনো গোপন তথ্য (API key ইত্যাদি) লগে যাবে না।
/// Advanced সেটিংসে পরে redacted log viewer যোগ হবে।
class AppLog {
  AppLog._();

  static void d(String tag, String message) {
    if (kDebugMode) {
      debugPrint('[SeekHunter][$tag] $message');
    }
  }

  static void e(String tag, Object error, [StackTrace? stack]) {
    debugPrint('[SeekHunter][$tag][ERROR] $error');
    if (stack != null && kDebugMode) {
      debugPrint('$stack');
    }
  }
}
