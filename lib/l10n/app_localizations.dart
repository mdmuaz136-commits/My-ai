import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;
import 'package:flutter/material.dart';

import 'app_localizations_bn.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('bn'),
    Locale('en')
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Seek Hunter'**
  String get appTitle;

  /// No description provided for @navNewChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get navNewChat;

  /// No description provided for @navHistory.
  ///
  /// In en, this message translates to:
  /// **'Chat history'**
  String get navHistory;

  /// No description provided for @navTasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get navTasks;

  /// No description provided for @navLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get navLibrary;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings & usage'**
  String get navSettings;

  /// No description provided for @tabChat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get tabChat;

  /// No description provided for @tabFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get tabFiles;

  /// No description provided for @tabTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get tabTerminal;

  /// No description provided for @autonomySmart.
  ///
  /// In en, this message translates to:
  /// **'Smart'**
  String get autonomySmart;

  /// No description provided for @autonomyAskEverything.
  ///
  /// In en, this message translates to:
  /// **'Ask everything'**
  String get autonomyAskEverything;

  /// No description provided for @autonomyFullAuto.
  ///
  /// In en, this message translates to:
  /// **'Full auto'**
  String get autonomyFullAuto;

  /// No description provided for @chatEmptyGreeting.
  ///
  /// In en, this message translates to:
  /// **'Seek Hunter'**
  String get chatEmptyGreeting;

  /// No description provided for @chatEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your personal AI agent. What should we hunt today?'**
  String get chatEmptySubtitle;

  /// No description provided for @suggestion1.
  ///
  /// In en, this message translates to:
  /// **'Plan a small project'**
  String get suggestion1;

  /// No description provided for @suggestion2.
  ///
  /// In en, this message translates to:
  /// **'Research a topic and summarize'**
  String get suggestion2;

  /// No description provided for @suggestion3.
  ///
  /// In en, this message translates to:
  /// **'Write and fix code in my project'**
  String get suggestion3;

  /// No description provided for @suggestion4.
  ///
  /// In en, this message translates to:
  /// **'Automate a phone task'**
  String get suggestion4;

  /// No description provided for @inputHint.
  ///
  /// In en, this message translates to:
  /// **'Ask Seek Hunter…'**
  String get inputHint;

  /// No description provided for @comingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming in M{milestone}'**
  String comingSoon(int milestone);

  /// No description provided for @attachTooltip.
  ///
  /// In en, this message translates to:
  /// **'Attach image, file or PDF'**
  String get attachTooltip;

  /// No description provided for @voiceTooltip.
  ///
  /// In en, this message translates to:
  /// **'Voice input (bn / en)'**
  String get voiceTooltip;

  /// No description provided for @modelPickerTooltip.
  ///
  /// In en, this message translates to:
  /// **'Pick a model'**
  String get modelPickerTooltip;

  /// No description provided for @sendTooltip.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get sendTooltip;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageAuto.
  ///
  /// In en, this message translates to:
  /// **'Follow phone language'**
  String get settingsLanguageAuto;

  /// No description provided for @settingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsTheme;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @settingsAppLock.
  ///
  /// In en, this message translates to:
  /// **'App lock (fingerprint / PIN)'**
  String get settingsAppLock;

  /// No description provided for @settingsData.
  ///
  /// In en, this message translates to:
  /// **'Data (backup / export)'**
  String get settingsData;

  /// No description provided for @settingsAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get settingsAdvanced;

  /// No description provided for @settingsProviders.
  ///
  /// In en, this message translates to:
  /// **'AI providers'**
  String get settingsProviders;

  /// No description provided for @onboardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Seek Hunter'**
  String get onboardingTitle;

  /// No description provided for @onboardingLanguageTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose your language'**
  String get onboardingLanguageTitle;

  /// No description provided for @onboardingLanguageBody.
  ///
  /// In en, this message translates to:
  /// **'You can change this anytime in Settings.'**
  String get onboardingLanguageBody;

  /// No description provided for @onboardingProviderTitle.
  ///
  /// In en, this message translates to:
  /// **'Add your first AI provider'**
  String get onboardingProviderTitle;

  /// No description provided for @onboardingProviderBody.
  ///
  /// In en, this message translates to:
  /// **'In the next milestone (M2) you will add Gemini, Mistral, DeepSeek, OpenRouter, Groq or any custom OpenAI-compatible provider. You can skip for now.'**
  String get onboardingProviderBody;

  /// No description provided for @onboardingPermissionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Phone permissions (optional)'**
  String get onboardingPermissionsTitle;

  /// No description provided for @onboardingPermissionsBody.
  ///
  /// In en, this message translates to:
  /// **'Seek Hunter can read notifications, automate taps, and more — always with your approval. You can grant permissions later from Settings.'**
  String get onboardingPermissionsBody;

  /// No description provided for @onboardingSecurityTitle.
  ///
  /// In en, this message translates to:
  /// **'App lock & sample prompt'**
  String get onboardingSecurityTitle;

  /// No description provided for @onboardingSecurityBody.
  ///
  /// In en, this message translates to:
  /// **'Protect the app with your fingerprint or device PIN, then try your first prompt.'**
  String get onboardingSecurityBody;

  /// No description provided for @onboardingNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get onboardingNext;

  /// No description provided for @onboardingSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get onboardingSkip;

  /// No description provided for @onboardingDone.
  ///
  /// In en, this message translates to:
  /// **'Start hunting'**
  String get onboardingDone;

  /// No description provided for @lockTitle.
  ///
  /// In en, this message translates to:
  /// **'Seek Hunter is locked'**
  String get lockTitle;

  /// No description provided for @lockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock with your fingerprint or device PIN.'**
  String get lockSubtitle;

  /// No description provided for @lockUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get lockUnlock;

  /// No description provided for @unlockFailed.
  ///
  /// In en, this message translates to:
  /// **'Unlock failed. Try again.'**
  String get unlockFailed;

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'No chats yet. Your conversations will appear here.'**
  String get historyEmpty;

  /// No description provided for @librarySkills.
  ///
  /// In en, this message translates to:
  /// **'Skills'**
  String get librarySkills;

  /// No description provided for @libraryMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get libraryMemory;

  /// No description provided for @libraryMcp.
  ///
  /// In en, this message translates to:
  /// **'MCP servers'**
  String get libraryMcp;

  /// No description provided for @tasksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No scheduled tasks yet.'**
  String get tasksEmpty;

  /// No description provided for @tasksNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New scheduled task'**
  String get tasksNewTitle;

  /// No description provided for @tasksTitleField.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get tasksTitleField;

  /// No description provided for @tasksPromptField.
  ///
  /// In en, this message translates to:
  /// **'Prompt (what the agent will do)'**
  String get tasksPromptField;

  /// No description provided for @tasksPromptHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Check my inbox and summarise new items'**
  String get tasksPromptHint;

  /// No description provided for @tasksSave.
  ///
  /// In en, this message translates to:
  /// **'Save task'**
  String get tasksSave;

  /// No description provided for @tasksToggle.
  ///
  /// In en, this message translates to:
  /// **'Enable / disable'**
  String get tasksToggle;

  /// No description provided for @tasksRunNow.
  ///
  /// In en, this message translates to:
  /// **'Run at next check'**
  String get tasksRunNow;

  /// No description provided for @tasksRunHint.
  ///
  /// In en, this message translates to:
  /// **'Task queued — it will run at the next background check.'**
  String get tasksRunHint;

  /// No description provided for @tasksDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get tasksDelete;

  /// No description provided for @onDeviceTitle.
  ///
  /// In en, this message translates to:
  /// **'On-device models'**
  String get onDeviceTitle;

  /// No description provided for @onDeviceStorage.
  ///
  /// In en, this message translates to:
  /// **'Downloaded models use {bytes} of storage.'**
  String onDeviceStorage(Object bytes);

  /// No description provided for @onDeviceEngineNote.
  ///
  /// In en, this message translates to:
  /// **'Real on-device inference: a loaded .gguf model runs fully offline in RAM via llama.cpp and streams tokens in Chat. Loading a bigger model needs free RAM (about 1.5x model size).'**
  String get onDeviceEngineNote;

  /// No description provided for @onDeviceUrlField.
  ///
  /// In en, this message translates to:
  /// **'Model file URL (.gguf)'**
  String get onDeviceUrlField;

  /// No description provided for @onDeviceNameField.
  ///
  /// In en, this message translates to:
  /// **'File name (optional)'**
  String get onDeviceNameField;

  /// No description provided for @onDeviceDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get onDeviceDownload;

  /// No description provided for @onDevicePause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get onDevicePause;

  /// No description provided for @onDevicePaused.
  ///
  /// In en, this message translates to:
  /// **'Paused — resume with Download (continues from where it stopped).'**
  String get onDevicePaused;

  /// No description provided for @onDeviceDone.
  ///
  /// In en, this message translates to:
  /// **'Download complete.'**
  String get onDeviceDone;

  /// No description provided for @onDeviceError.
  ///
  /// In en, this message translates to:
  /// **'Download failed: {error}'**
  String onDeviceError(Object error);

  /// No description provided for @onDeviceNone.
  ///
  /// In en, this message translates to:
  /// **'No models downloaded yet.'**
  String get onDeviceNone;

  /// No description provided for @onDeviceTryLoad.
  ///
  /// In en, this message translates to:
  /// **'Try loading'**
  String get onDeviceTryLoad;

  /// No description provided for @onDeviceDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get onDeviceDelete;

  /// No description provided for @msgCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get msgCopy;

  /// No description provided for @msgRegenerate.
  ///
  /// In en, this message translates to:
  /// **'Regenerate'**
  String get msgRegenerate;

  /// No description provided for @msgCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard.'**
  String get msgCopied;

  /// No description provided for @settingsSoulSub.
  ///
  /// In en, this message translates to:
  /// **'Edit the agent\'s personality and rules (advanced)'**
  String get settingsSoulSub;

  /// No description provided for @settingsSoulHint.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to use the built-in SOUL prompt'**
  String get settingsSoulHint;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @commonSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// No description provided for @voiceNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Voice input is not available on this device.'**
  String get voiceNotAvailable;

  /// No description provided for @voiceTranscribing.
  ///
  /// In en, this message translates to:
  /// **'Transcribing…'**
  String get voiceTranscribing;

  /// No description provided for @pdfExtractFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read the PDF.'**
  String get pdfExtractFailed;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorGeneric;

  /// No description provided for @onDeviceLoaded.
  ///
  /// In en, this message translates to:
  /// **'Loaded: {name} — now used in Chat'**
  String onDeviceLoaded(String name);

  /// No description provided for @onDeviceUnload.
  ///
  /// In en, this message translates to:
  /// **'Unload from RAM'**
  String get onDeviceUnload;

  /// No description provided for @onDeviceActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get onDeviceActive;

  /// No description provided for @chatGreeting.
  ///
  /// In en, this message translates to:
  /// **'What should we hunt?'**
  String get chatGreeting;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['bn', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'bn':
      return AppLocalizationsBn();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
