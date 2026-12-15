// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Seek Hunter';

  @override
  String get navNewChat => 'New chat';

  @override
  String get navHistory => 'Chat history';

  @override
  String get navTasks => 'Tasks';

  @override
  String get navLibrary => 'Library';

  @override
  String get navSettings => 'Settings & usage';

  @override
  String get tabChat => 'Chat';

  @override
  String get tabFiles => 'Files';

  @override
  String get tabTerminal => 'Terminal';

  @override
  String get autonomySmart => 'Smart';

  @override
  String get autonomyAskEverything => 'Ask everything';

  @override
  String get autonomyFullAuto => 'Full auto';

  @override
  String get chatEmptyGreeting => 'Seek Hunter';

  @override
  String get chatEmptySubtitle =>
      'Your personal AI agent. What should we hunt today?';

  @override
  String get suggestion1 => 'Plan a small project';

  @override
  String get suggestion2 => 'Research a topic and summarize';

  @override
  String get suggestion3 => 'Write and fix code in my project';

  @override
  String get suggestion4 => 'Automate a phone task';

  @override
  String get inputHint => 'Ask Seek Hunter…';

  @override
  String comingSoon(int milestone) {
    return 'Coming in M$milestone';
  }

  @override
  String get attachTooltip => 'Attach image, file or PDF';

  @override
  String get voiceTooltip => 'Voice input (bn / en)';

  @override
  String get modelPickerTooltip => 'Pick a model';

  @override
  String get sendTooltip => 'Send';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageAuto => 'Follow phone language';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeLight => 'Light';

  @override
  String get themeSystem => 'System';

  @override
  String get settingsAppLock => 'App lock (fingerprint / PIN)';

  @override
  String get settingsData => 'Data (backup / export)';

  @override
  String get settingsAdvanced => 'Advanced';

  @override
  String get settingsProviders => 'AI providers';

  @override
  String get onboardingTitle => 'Welcome to Seek Hunter';

  @override
  String get onboardingLanguageTitle => 'Choose your language';

  @override
  String get onboardingLanguageBody =>
      'You can change this anytime in Settings.';

  @override
  String get onboardingProviderTitle => 'Add your first AI provider';

  @override
  String get onboardingProviderBody =>
      'In the next milestone (M2) you will add Gemini, Mistral, DeepSeek, OpenRouter, Groq or any custom OpenAI-compatible provider. You can skip for now.';

  @override
  String get onboardingPermissionsTitle => 'Phone permissions (optional)';

  @override
  String get onboardingPermissionsBody =>
      'Seek Hunter can read notifications, automate taps, and more — always with your approval. You can grant permissions later from Settings.';

  @override
  String get onboardingSecurityTitle => 'App lock & sample prompt';

  @override
  String get onboardingSecurityBody =>
      'Protect the app with your fingerprint or device PIN, then try your first prompt.';

  @override
  String get onboardingNext => 'Next';

  @override
  String get onboardingSkip => 'Skip';

  @override
  String get onboardingDone => 'Start hunting';

  @override
  String get lockTitle => 'Seek Hunter is locked';

  @override
  String get lockSubtitle => 'Unlock with your fingerprint or device PIN.';

  @override
  String get lockUnlock => 'Unlock';

  @override
  String get unlockFailed => 'Unlock failed. Try again.';

  @override
  String get historyEmpty =>
      'No chats yet. Your conversations will appear here.';

  @override
  String get librarySkills => 'Skills';

  @override
  String get libraryMemory => 'Memory';

  @override
  String get libraryMcp => 'MCP servers';

  @override
  String get tasksEmpty => 'No scheduled tasks yet.';

  @override
  String get tasksNewTitle => 'New scheduled task';

  @override
  String get tasksTitleField => 'Title';

  @override
  String get tasksPromptField => 'Prompt (what the agent will do)';

  @override
  String get tasksPromptHint => 'e.g. Check my inbox and summarise new items';

  @override
  String get tasksSave => 'Save task';

  @override
  String get tasksToggle => 'Enable / disable';

  @override
  String get tasksRunNow => 'Run at next check';

  @override
  String get tasksRunHint =>
      'Task queued — it will run at the next background check.';

  @override
  String get tasksDelete => 'Delete';

  @override
  String get onDeviceTitle => 'On-device models';

  @override
  String onDeviceStorage(Object bytes) {
    return 'Downloaded models use $bytes of storage.';
  }

  @override
  String get onDeviceEngineNote =>
      'Real on-device inference: a loaded .gguf model runs fully offline in RAM via llama.cpp and streams tokens in Chat. Loading a bigger model needs free RAM (about 1.5x model size).';

  @override
  String get onDeviceUrlField => 'Model file URL (.gguf)';

  @override
  String get onDeviceNameField => 'File name (optional)';

  @override
  String get onDeviceDownload => 'Download';

  @override
  String get onDevicePause => 'Pause';

  @override
  String get onDevicePaused =>
      'Paused — resume with Download (continues from where it stopped).';

  @override
  String get onDeviceDone => 'Download complete.';

  @override
  String onDeviceError(Object error) {
    return 'Download failed: $error';
  }

  @override
  String get onDeviceNone => 'No models downloaded yet.';

  @override
  String get onDeviceTryLoad => 'Try loading';

  @override
  String get onDeviceDelete => 'Delete';

  @override
  String get msgCopy => 'Copy';

  @override
  String get msgRegenerate => 'Regenerate';

  @override
  String get msgCopied => 'Copied to clipboard.';

  @override
  String get settingsSoulSub =>
      'Edit the agent\'s personality and rules (advanced)';

  @override
  String get settingsSoulHint => 'Leave empty to use the built-in SOUL prompt';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get voiceNotAvailable =>
      'Voice input is not available on this device.';

  @override
  String get voiceTranscribing => 'Transcribing…';

  @override
  String get pdfExtractFailed => 'Could not read the PDF.';

  @override
  String get errorGeneric => 'Something went wrong. Please try again.';

  @override
  String onDeviceLoaded(String name) {
    return 'Loaded: $name — now used in Chat';
  }

  @override
  String get onDeviceUnload => 'Unload from RAM';

  @override
  String get onDeviceActive => 'Active';

  @override
  String get chatGreeting => 'What should we hunt?';
}
