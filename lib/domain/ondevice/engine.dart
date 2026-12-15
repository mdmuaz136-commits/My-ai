import 'dart:async';

import '../../data/native/native_bridge.dart';

/// M9 (§12): অন-ডিভাইস ইনফারেন্স ইঞ্জিনের ইন্টারফেস।
///
/// সৎ সীমাবদ্ধতা: llama.cpp / MediaPipe LLM Inference চালাতে হলে
/// native প্লাগইন (FFI + কম্পাইল করা .so) লাগবে — এই বিল্ডে তা নেই।
/// তাই এই ইঞ্জিন লোড করলে স্পষ্ট বার্তা দেয়; ডাউনলোড ম্যানেজার ও
/// ফাইল লেআউট প্রস্তুত আছে, প্লাগইন যোগ হলেই কাজ করবে।
abstract class OnDeviceEngine {
  Future<void> load(String modelPath);
  Stream<String> generate({required String prompt, int maxTokens = 512});
  Future<void> unload();
}

class EngineUnavailableException implements Exception {
  const EngineUnavailableException(this.reason);

  final String reason;

  @override
  String toString() => reason;
}

class OnDeviceEnginePlaceholder implements OnDeviceEngine {
  @override
  Future<void> load(String modelPath) async {
    // নেটিভ রানটাইম নেই — সৎ বার্তা দিই।
    final probed = await runNative((bridge) async {
      final v = await bridge.probeOnDevice();
      return v ?? 'ERROR: no native on-device engine is bundled in this build.';
    });
    throw EngineUnavailableException(probed.startsWith('ERROR')
        ? probed.substring(7).trim()
        : 'On-device engine needs a native llama.cpp plugin — '
            'this build can download and store the model, but not run it yet.');
  }

  @override
  Stream<String> generate({required String prompt, int maxTokens = 512}) async* {
    throw const EngineUnavailableException(
        'On-device generation is not available in this build.');
  }

  @override
  Future<void> unload() async {}
}
