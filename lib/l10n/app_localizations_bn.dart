// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Bengali Bangla (`bn`).
class AppLocalizationsBn extends AppLocalizations {
  AppLocalizationsBn([String locale = 'bn']) : super(locale);

  @override
  String get appTitle => 'Seek Hunter';

  @override
  String get navNewChat => 'নতুন চ্যাট';

  @override
  String get navHistory => 'চ্যাট হিস্টোরি';

  @override
  String get navTasks => 'টাস্ক';

  @override
  String get navLibrary => 'লাইব্রেরি';

  @override
  String get navSettings => 'সেটিংস ও ব্যবহার';

  @override
  String get tabChat => 'চ্যাট';

  @override
  String get tabFiles => 'ফাইল';

  @override
  String get tabTerminal => 'টার্মিনাল';

  @override
  String get autonomySmart => 'স্মার্ট';

  @override
  String get autonomyAskEverything => 'সব কিছুতে জিজ্ঞেস';

  @override
  String get autonomyFullAuto => 'ফুল অটো';

  @override
  String get chatEmptyGreeting => 'Seek Hunter';

  @override
  String get chatEmptySubtitle => 'আপনার ব্যক্তিগত AI এজেন্ট। আজ কী খুঁজবে?';

  @override
  String get suggestion1 => 'একটা ছোট প্রজেক্টের প্ল্যান বানাও';

  @override
  String get suggestion2 => 'একটা বিষয় রিসার্চ করে সারসংক্ষেপ দাও';

  @override
  String get suggestion3 => 'প্রজেক্টের কোড লেখো ও ঠিক করো';

  @override
  String get suggestion4 => 'ফোনের একটা কাজ অটোমেট করো';

  @override
  String get inputHint => 'Seek Hunter-কে জিজ্ঞাসা করুন…';

  @override
  String comingSoon(int milestone) {
    return 'M$milestone-এ আসছে';
  }

  @override
  String get attachTooltip => 'ছবি, ফাইল বা PDF জুড়ুন';

  @override
  String get voiceTooltip => 'ভয়েস ইনপুট (bn / en)';

  @override
  String get modelPickerTooltip => 'মডেল বাছুন';

  @override
  String get sendTooltip => 'পাঠান';

  @override
  String get settingsTitle => 'সেটিংস';

  @override
  String get settingsLanguage => 'ভাষা';

  @override
  String get settingsLanguageAuto => 'ফোনের ভাষা অনুসরণ করুন';

  @override
  String get settingsTheme => 'থিম';

  @override
  String get themeDark => 'ডার্ক';

  @override
  String get themeLight => 'লাইট';

  @override
  String get themeSystem => 'সিস্টেম';

  @override
  String get settingsAppLock => 'অ্যাপ লক (ফিঙ্গারপ্রিন্ট / পিন)';

  @override
  String get settingsData => 'ডেটা (ব্যাকআপ / এক্সপোর্ট)';

  @override
  String get settingsAdvanced => 'অ্যাডভান্সড';

  @override
  String get settingsProviders => 'AI প্রোভাইডার';

  @override
  String get onboardingTitle => 'Seek Hunter-এ স্বাগতম';

  @override
  String get onboardingLanguageTitle => 'আপনার ভাষা বাছুন';

  @override
  String get onboardingLanguageBody =>
      'এটা সেটিংস থেকে যেকোনো সময় বদলাতে পারবেন।';

  @override
  String get onboardingProviderTitle => 'প্রথম AI প্রোভাইডার যোগ করুন';

  @override
  String get onboardingProviderBody =>
      'পরের মাইলস্টোনে (M2) Gemini, Mistral, DeepSeek, OpenRouter, Groq বা যেকোনো কাস্টম OpenAI-compatible প্রোভাইডার যোগ করতে পারবেন। এখন স্কিপ করতে পারেন।';

  @override
  String get onboardingPermissionsTitle => 'ফোন পারমিশন (ঐচ্ছিক)';

  @override
  String get onboardingPermissionsBody =>
      'Seek Hunter নোটিফিকেশন পড়তে, স্ক্রিন ট্যাপ করতে পারে — সবসময় আপনার অনুমতি নিয়ে। পরে সেটিংস থেকেও অনুমতি দিতে পারবেন।';

  @override
  String get onboardingSecurityTitle => 'অ্যাপ লক ও প্রথম প্রম্পট';

  @override
  String get onboardingSecurityBody =>
      'ফিঙ্গারপ্রিন্ট বা ফোনের পিন দিয়ে অ্যাপ সুরক্ষিত করুন, তারপর প্রথম প্রম্পট দিয়ে শুরু করুন।';

  @override
  String get onboardingNext => 'পরবর্তী';

  @override
  String get onboardingSkip => 'স্কিপ';

  @override
  String get onboardingDone => 'শুরু করুন';

  @override
  String get lockTitle => 'Seek Hunter লক করা আছে';

  @override
  String get lockSubtitle => 'ফিঙ্গারপ্রিন্ট বা ফোনের পিন দিয়ে খুলুন।';

  @override
  String get lockUnlock => 'আনলক';

  @override
  String get unlockFailed => 'আনলক হয়নি। আবার চেষ্টা করুন।';

  @override
  String get historyEmpty => 'এখনো কোনো চ্যাট নেই। কথোপকথন এখানে দেখা যাবে।';

  @override
  String get librarySkills => 'স্কিল';

  @override
  String get libraryMemory => 'মেমরি';

  @override
  String get libraryMcp => 'MCP সার্ভার';

  @override
  String get tasksEmpty => 'এখনো কোনো শিডিউল টাস্ক নেই।';

  @override
  String get tasksNewTitle => 'নতুন শিডিউল টাস্ক';

  @override
  String get tasksTitleField => 'শিরোনাম';

  @override
  String get tasksPromptField => 'প্রম্পট (এজেন্ট কী করবে)';

  @override
  String get tasksPromptHint =>
      'যেমন: আমার ইনবক্স দেখে নতুন জিনিসের সারসংক্ষেপ দাও';

  @override
  String get tasksSave => 'টাস্ক সেভ করো';

  @override
  String get tasksToggle => 'চালু / বন্ধ';

  @override
  String get tasksRunNow => 'পরের চেকে চালাও';

  @override
  String get tasksRunHint =>
      'টাস্ক কুয়িউ হয়েছে — পরের ব্যাকগ্রাউন্ড চেকে চলবে।';

  @override
  String get tasksDelete => 'মুছে ফেলো';

  @override
  String get onDeviceTitle => 'অন-ডিভাইস মডেল';

  @override
  String onDeviceStorage(Object bytes) {
    return 'নামানো মডেলগুলো স্টোরেজে $bytes জায়গা নিয়েছে।';
  }

  @override
  String get onDeviceEngineNote =>
      'সত্যিকারের অন-ডিভাইস ইনফারেন্স: লোড করা .gguf মডেল llama.cpp দিয়ে সম্পূর্ণ অফলাইনে RAM-এ চলে এবং Chat-এ টোকেন স্ট্রিম হয়। বড় মডেল লোডে ফ্রি RAM লাগবে (মডেল সাইজের প্রায় ১.৫ গুণ)।';

  @override
  String get onDeviceUrlField => 'মডেল ফাইলের URL (.gguf)';

  @override
  String get onDeviceNameField => 'ফাইলের নাম (ঐচ্ছিক)';

  @override
  String get onDeviceDownload => 'ডাউনলোড';

  @override
  String get onDevicePause => 'থামাও';

  @override
  String get onDevicePaused =>
      'থেমে আছে — আবার ডাউনলোড চাপলে যেখানে ছেড়েছিল সেখান থেকেই চলবে।';

  @override
  String get onDeviceDone => 'ডাউনলোড শেষ।';

  @override
  String onDeviceError(Object error) {
    return 'ডাউনলোড ব্যর্থ: $error';
  }

  @override
  String get onDeviceNone => 'এখনো কোনো মডেল নামানো হয়নি।';

  @override
  String get onDeviceTryLoad => 'চালানোর চেষ্টা';

  @override
  String get onDeviceDelete => 'মুছে ফেলো';

  @override
  String get msgCopy => 'কপি';

  @override
  String get msgRegenerate => 'আবার তৈরি করো';

  @override
  String get msgCopied => 'ক্লিপবোর্ডে কপি হয়েছে।';

  @override
  String get settingsSoulSub =>
      'এজেন্টের ব্যক্তিত্ব ও নিয়ম সম্পাদনা (অ্যাডভান্সড)';

  @override
  String get settingsSoulHint => 'খালি রাখলে বিল্ট-ইন SOUL প্রম্পট চলবে';

  @override
  String get commonCancel => 'বাতিল';

  @override
  String get commonSave => 'সেভ';

  @override
  String get voiceNotAvailable => 'এই ডিভাইসে ভয়েস ইনপুট চলছে না।';

  @override
  String get voiceTranscribing => 'টাইপ করা হচ্ছে…';

  @override
  String get pdfExtractFailed => 'PDF পড়া গেল না।';

  @override
  String get errorGeneric => 'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।';

  @override
  String onDeviceLoaded(String name) {
    return 'লোড হয়েছে: $name — এখন Chat-এ ব্যবহৃত হবে';
  }

  @override
  String get onDeviceUnload => 'RAM থেকে আনলোড';

  @override
  String get onDeviceActive => 'চালু';

  @override
  String get chatGreeting => 'কী নিয়ে কাজ করবো?';
}
