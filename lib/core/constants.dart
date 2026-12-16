/// পুরো অ্যাপে ব্যবহৃত স্থির মান (constant)।
class AppConstants {
  AppConstants._();

  /// এই কী-গুলো Drift-এর settings টেবিলে key-value হিসেবে থাকে।
  static const String settingLanguage = 'language'; // 'bn' | 'en' | 'system'
  static const String settingTheme = 'theme'; // 'dark' | 'light' | 'system'
  static const String settingOnboarded = 'onboarded'; // 'true' | 'false'
  static const String settingAppLock = 'app_lock'; // 'true' | 'false'
  static const String settingSoulPrompt = 'soul_prompt'; // M10: editable SOUL
  static const String settingDefaultModel = 'default_model'; // M3 fallback

  /// UX upgrade: ভয়েস টাইপিং ভাষা — 'bn' (পরিষ্কার বাংলা লিপি) | 'en'।
  static const String settingVoiceLanguage = 'voice_language';
  static const String settingImageFreeFallback = 'image_free_fallback';

  /// Upgrade 4: লোড করা অন-ডিভাইস .gguf মডেলের ফাইল-পাথ (খালি হলে বন্ধ)।
  static const String settingOnDeviceModel = 'ondevice_model_path';

  /// Secure storage-তে API কী-গুলো এই prefix দিয়ে সেভ হবে (M2 থেকে ব্যবহৃত)।
  static const String secureKeyPrefix = 'sh_';
}
