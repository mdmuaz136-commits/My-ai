/// পুরো অ্যাপে ব্যবহৃত স্থির মান (constant)।
class AppConstants {
  AppConstants._();

  /// এই কী-গুলো Drift-এর settings টেবিলে key-value হিসেবে থাকে।
  static const String settingLanguage = 'language'; // 'bn' | 'en' | 'system'
  static const String settingTheme = 'theme'; // 'dark' | 'light' | 'system'
  static const String settingOnboarded = 'onboarded'; // 'true' | 'false'
  static const String settingAppLock = 'app_lock'; // 'true' | 'false'

  /// Secure storage-তে API কী-গুলো এই prefix দিয়ে সেভ হবে (M2 থেকে ব্যবহৃত)।
  static const String secureKeyPrefix = 'sh_';
}
