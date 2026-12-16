import 'package:flutter/services.dart';

import '../../core/logger.dart';

/// Dart সাইডের নেটিভ ব্রিজ (MethodChannel "seek_hunter/native")।
/// ফোনে না চললে (টেস্ট/ডেস্কটপ) সব কল MissingPluginException হিসেবে ফেল করে।
class NativeBridge {
  static const _channel = MethodChannel('seek_hunter/native');

  Future<bool> get isAvailable async {
    try {
      await _channel.invokeMethod<void>('ping');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<dynamic> _call(String method, Map<String, dynamic> args) {
    return _channel.invokeMethod(method, args);
  }

  Future<List<dynamic>> notificationsRead() async =>
      (await _call('notifications_read', {})) as List? ?? [];

  Future<bool> notificationReply(String key, String message) async =>
      await _call('notification_reply', {'key': key, 'message': message}) == true;

  Future<bool> appOpen(String packageName) async =>
      await _call('app_open', {'package': packageName}) == true;

  Future<String> screenRead() async =>
      (await _call('screen_read', {}))?.toString() ?? '(unavailable)';

  Future<bool> screenTap(double x, double y) async =>
      await _call('screen_tap', {'x': x, 'y': y}) == true;

  Future<bool> screenSwipe(double x1, double y1, double x2, double y2) async =>
      await _call('screen_swipe',
          {'x1': x1, 'y1': y1, 'x2': x2, 'y2': y2}) == true;

  Future<bool> screenType(String text) async =>
      await _call('screen_type', {'text': text}) == true;

  Future<bool> screenBack() async => await _call('screen_back', {}) == true;
  Future<bool> screenHome() async => await _call('screen_home', {}) == true;

  Future<bool> alarmSet(int atMillis, String label) async =>
      await _call('alarm_set', {'atMillis': atMillis, 'label': label}) == true;

  Future<String?> calendarCreate(String title, int startMillis, int endMillis) =>
      _call('calendar_create',
          {'title': title, 'startMillis': startMillis, 'endMillis': endMillis})
          .then((v) => v?.toString());

  Future<bool> smsSend(String to, String message) async =>
      await _call('sms_send', {'to': to, 'message': message}) == true;

  Future<bool> callStart(String number) async =>
      await _call('call_start', {'number': number}) == true;

  /// Upgrade 2: PDF থেকে পেজ-বাই-পেজ টেক্সট (Android pdfbox ব্রিজ)।
  Future<String?> extractPdfText(String path, {int maxChars = 20000}) =>
      _call('pdf_extract_text', {'path': path, 'maxChars': maxChars})
          .then((v) => v?.toString());

  /// ফোন পারমিশন: বর্তমান অবস্থা + আসল Android runtime popups।
  Future<Map<String, bool>> permissionsStatus() async {
    final v = await _call('permissions_status', {});
    if (v is Map) {
      return v.map((k, value) => MapEntry(k.toString(), value == true));
    }
    return {};
  }

  Future<Map<String, bool>> requestPermissions(List<String> names) async {
    final v = await _call('request_permissions', {'permissions': names});
    if (v is Map) {
      return v.map((k, value) => MapEntry(k.toString(), value == true));
    }
    return {};
  }

  /// পরিচিতি খোঁজা — "Call Abbu" / "SMS Rahim"-এর নম্বর বের করতে।
  Future<List<Map<String, String>>> contactsSearch(String query) async {
    final v = await _call('contacts_search', {'query': query});
    if (v is List) {
      return [
        for (final e in v)
          if (e is Map)
            e.map((k, value) => MapEntry(k.toString(), value.toString())),
      ];
    }
    return const [];
  }

  Future<void> openAccessibilitySettings() =>
      _call('open_accessibility_settings', {});

  Future<void> openNotificationListenerSettings() =>
      _call('open_notification_listener_settings', {});

  /// তৈরি করা ফাইল সিস্টেম viewer অ্যাপে খোলা।
  Future<bool> openFile(String path) async =>
      await _call('open_file', {'path': path}) == true;

  /// Image Studio: জেনারেট হওয়া ছবি phone gallery (MediaStore) তে সেভ।
  Future<bool> saveImageToGallery(String path) async =>
      await _call('save_image_to_gallery', {'path': path}) == true;

  /// Read-Aloud: একটি সেগমেন্ট বলা শেষ হলে (utterance complete) রিটার্ন করে।
  Future<bool> ttsSpeak(String text, String lang, double speed) async =>
      await _call('tts_speak', {'text': text, 'lang': lang, 'speed': speed}) ==
      true;

  /// Read-Aloud: চলমান স্পিচ থামানো।
  Future<bool> ttsStop() async => await _call('tts_stop', {}) == true;

  Future<Map<String, String>?> sandboxInfo() async {
    final v = await _call('sandbox_info', {});
    if (v is Map) {
      return v.map((k, value) => MapEntry(k.toString(), value.toString()));
    }
    return null;
  }

  Future<String?> probeOnDevice() =>
      _call('on_device_probe', {}).then((v) => v?.toString());
}

/// ফোনে না থাকলে সুন্দর ব্যর্থতা।
Future<String> runNative(Future<String> Function(NativeBridge) block) async {
  final bridge = NativeBridge();
  try {
    return await block(bridge);
  } on MissingPluginException {
    return 'ERROR: phone-automation requires the Android app (native bridge '
        'unavailable here).';
  } on PlatformException catch (e) {
    AppLog.e('native-bridge', e);
    return 'ERROR: ${e.message ?? e.code}';
  }
}
