import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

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
/// import 'generated/app_localizations.dart';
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

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Pulsys'**
  String get appTitle;

  /// No description provided for @wordmark.
  ///
  /// In en, this message translates to:
  /// **'PULSYS'**
  String get wordmark;

  /// No description provided for @navHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get navHistory;

  /// No description provided for @navBody.
  ///
  /// In en, this message translates to:
  /// **'Body'**
  String get navBody;

  /// No description provided for @navToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get navToday;

  /// No description provided for @navRecommendations.
  ///
  /// In en, this message translates to:
  /// **'Recommendations'**
  String get navRecommendations;

  /// No description provided for @navNeedHelp.
  ///
  /// In en, this message translates to:
  /// **'Need help'**
  String get navNeedHelp;

  /// No description provided for @navLoadingStatus.
  ///
  /// In en, this message translates to:
  /// **'Loading current status…'**
  String get navLoadingStatus;

  /// No description provided for @navRetryStatus.
  ///
  /// In en, this message translates to:
  /// **'Status could not be refreshed. Retry'**
  String get navRetryStatus;

  /// No description provided for @navPulseStatus.
  ///
  /// In en, this message translates to:
  /// **'Pulse · {status}'**
  String navPulseStatus(String status);

  /// No description provided for @navZoneStatus.
  ///
  /// In en, this message translates to:
  /// **'{zone} · {status}'**
  String navZoneStatus(String zone, String status);

  /// No description provided for @navPressure.
  ///
  /// In en, this message translates to:
  /// **'Pressure'**
  String get navPressure;

  /// No description provided for @navOxygen.
  ///
  /// In en, this message translates to:
  /// **'SpO2'**
  String get navOxygen;

  /// No description provided for @navMood.
  ///
  /// In en, this message translates to:
  /// **'Mood'**
  String get navMood;

  /// No description provided for @navTemperature.
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get navTemperature;

  /// No description provided for @navGlucose.
  ///
  /// In en, this message translates to:
  /// **'Glucose'**
  String get navGlucose;

  /// No description provided for @navSleep.
  ///
  /// In en, this message translates to:
  /// **'Sleep'**
  String get navSleep;

  /// No description provided for @navNutrition.
  ///
  /// In en, this message translates to:
  /// **'Nutrition'**
  String get navNutrition;

  /// No description provided for @navRadiation.
  ///
  /// In en, this message translates to:
  /// **'Radiation'**
  String get navRadiation;

  /// No description provided for @navDistance.
  ///
  /// In en, this message translates to:
  /// **'Distance'**
  String get navDistance;

  /// No description provided for @navSynchronization.
  ///
  /// In en, this message translates to:
  /// **'Synchronization'**
  String get navSynchronization;

  /// No description provided for @navContactFlightSurgeons.
  ///
  /// In en, this message translates to:
  /// **'Contact flight surgeons.'**
  String get navContactFlightSurgeons;

  /// No description provided for @navGuidanceDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'This is guidance, not a diagnosis.'**
  String get navGuidanceDisclaimer;

  /// No description provided for @historyRange6Hours.
  ///
  /// In en, this message translates to:
  /// **'6 h'**
  String get historyRange6Hours;

  /// No description provided for @historyRange24Hours.
  ///
  /// In en, this message translates to:
  /// **'24 h'**
  String get historyRange24Hours;

  /// No description provided for @historyRange7Days.
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get historyRange7Days;

  /// No description provided for @historyIndicators.
  ///
  /// In en, this message translates to:
  /// **'Indicators'**
  String get historyIndicators;

  /// No description provided for @historyEscalation.
  ///
  /// In en, this message translates to:
  /// **'Escalation · {level}'**
  String historyEscalation(String level);

  /// No description provided for @historyContinueReading.
  ///
  /// In en, this message translates to:
  /// **'Continue reading'**
  String get historyContinueReading;

  /// No description provided for @historySelfCare.
  ///
  /// In en, this message translates to:
  /// **'Self-care'**
  String get historySelfCare;

  /// No description provided for @historyFlagForGround.
  ///
  /// In en, this message translates to:
  /// **'Flag for Ground'**
  String get historyFlagForGround;

  /// No description provided for @historyUrgent.
  ///
  /// In en, this message translates to:
  /// **'Urgent'**
  String get historyUrgent;

  /// No description provided for @historySyncUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Synchronization · No data'**
  String get historySyncUnavailable;

  /// No description provided for @navBodyRightMarker.
  ///
  /// In en, this message translates to:
  /// **'R'**
  String get navBodyRightMarker;

  /// No description provided for @navBodyLeftMarker.
  ///
  /// In en, this message translates to:
  /// **'L'**
  String get navBodyLeftMarker;

  /// No description provided for @navBodyRightLabel.
  ///
  /// In en, this message translates to:
  /// **'Astronaut’s right'**
  String get navBodyRightLabel;

  /// No description provided for @navBodyLeftLabel.
  ///
  /// In en, this message translates to:
  /// **'Astronaut’s left'**
  String get navBodyLeftLabel;

  /// No description provided for @historyTrendTitle.
  ///
  /// In en, this message translates to:
  /// **'Pulse trend'**
  String get historyTrendTitle;

  /// No description provided for @historyDemoNotice.
  ///
  /// In en, this message translates to:
  /// **'Includes demo readings.'**
  String get historyDemoNotice;

  /// No description provided for @historyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Pulse history could not be loaded.'**
  String get historyUnavailable;

  /// No description provided for @historySampleSummary.
  ///
  /// In en, this message translates to:
  /// **'Showing {shown} of the latest {total} readings.'**
  String historySampleSummary(int shown, int total);

  /// No description provided for @historyPlotRange.
  ///
  /// In en, this message translates to:
  /// **'Scale {minimum}–{maximum} bpm'**
  String historyPlotRange(String minimum, String maximum);

  /// No description provided for @historyTimeAxis.
  ///
  /// In en, this message translates to:
  /// **'Time (UTC)'**
  String get historyTimeAxis;

  /// No description provided for @historyReadings.
  ///
  /// In en, this message translates to:
  /// **'Readings'**
  String get historyReadings;

  /// No description provided for @historyMeasuredColumn.
  ///
  /// In en, this message translates to:
  /// **'Measured (UTC)'**
  String get historyMeasuredColumn;

  /// No description provided for @historyPulseColumn.
  ///
  /// In en, this message translates to:
  /// **'Pulse'**
  String get historyPulseColumn;

  /// No description provided for @historyMeasuredLabel.
  ///
  /// In en, this message translates to:
  /// **'Measured {time} UTC'**
  String historyMeasuredLabel(String time);

  /// No description provided for @historyPulseLabel.
  ///
  /// In en, this message translates to:
  /// **'Pulse {bpm} beats per minute'**
  String historyPulseLabel(String bpm);

  /// No description provided for @pulseScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Pulse'**
  String get pulseScreenTitle;

  /// No description provided for @pulseSectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Record a heart rate reading in bpm. Saved on this device.'**
  String get pulseSectionSubtitle;

  /// No description provided for @pulseBpmLabel.
  ///
  /// In en, this message translates to:
  /// **'Pulse (bpm)'**
  String get pulseBpmLabel;

  /// No description provided for @pulseBpmHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 72'**
  String get pulseBpmHint;

  /// No description provided for @pulseBpmUnit.
  ///
  /// In en, this message translates to:
  /// **'bpm'**
  String get pulseBpmUnit;

  /// No description provided for @pulseTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Measurement time (UTC, optional)'**
  String get pulseTimeLabel;

  /// No description provided for @pulseTimeHint.
  ///
  /// In en, this message translates to:
  /// **'YYYY-MM-DD HH:MM'**
  String get pulseTimeHint;

  /// No description provided for @pulseTimeHelper.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to use the current UTC time.'**
  String get pulseTimeHelper;

  /// No description provided for @pulseNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get pulseNoteLabel;

  /// No description provided for @pulseNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Add context such as rest or post-exercise.'**
  String get pulseNoteHint;

  /// No description provided for @pulseSaveAction.
  ///
  /// In en, this message translates to:
  /// **'Save reading'**
  String get pulseSaveAction;

  /// No description provided for @pulseNewReadingAction.
  ///
  /// In en, this message translates to:
  /// **'New reading'**
  String get pulseNewReadingAction;

  /// No description provided for @pulseSavingAction.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get pulseSavingAction;

  /// No description provided for @pulseSaveRealDataAction.
  ///
  /// In en, this message translates to:
  /// **'Save real data'**
  String get pulseSaveRealDataAction;

  /// No description provided for @pulseSavedLocallyHeading.
  ///
  /// In en, this message translates to:
  /// **'Saved locally'**
  String get pulseSavedLocallyHeading;

  /// No description provided for @pulseSavedReceipt.
  ///
  /// In en, this message translates to:
  /// **'{bpm} bpm · Measured {measuredAtUtc}'**
  String pulseSavedReceipt(String bpm, String measuredAtUtc);

  /// No description provided for @pulseSyncPending.
  ///
  /// In en, this message translates to:
  /// **'Synchronization pending. Ground receipt is not confirmed.'**
  String get pulseSyncPending;

  /// No description provided for @pulseSyncLocalOnly.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device only.'**
  String get pulseSyncLocalOnly;

  /// No description provided for @pulseHistoryHeading.
  ///
  /// In en, this message translates to:
  /// **'Recorded pulse history'**
  String get pulseHistoryHeading;

  /// No description provided for @pulseHistoryLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading pulse history…'**
  String get pulseHistoryLoading;

  /// No description provided for @pulseHistoryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'History unavailable. Try again.'**
  String get pulseHistoryUnavailable;

  /// No description provided for @pulseHistoryRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get pulseHistoryRetry;

  /// No description provided for @pulseHistoryEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No data'**
  String get pulseHistoryEmptyTitle;

  /// No description provided for @pulseHistoryEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'No pulse readings recorded yet.'**
  String get pulseHistoryEmptyBody;

  /// No description provided for @pulseCorrectedLabel.
  ///
  /// In en, this message translates to:
  /// **'Corrected'**
  String get pulseCorrectedLabel;

  /// No description provided for @pulseDemoTag.
  ///
  /// In en, this message translates to:
  /// **'DEMO'**
  String get pulseDemoTag;

  /// No description provided for @pulseSourceForm.
  ///
  /// In en, this message translates to:
  /// **'Form'**
  String get pulseSourceForm;

  /// No description provided for @pulseSourceText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get pulseSourceText;

  /// No description provided for @pulseSourceVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get pulseSourceVoice;

  /// No description provided for @pulseSourceEarth.
  ///
  /// In en, this message translates to:
  /// **'Ground'**
  String get pulseSourceEarth;

  /// No description provided for @pulseSourceGarmin.
  ///
  /// In en, this message translates to:
  /// **'Garmin'**
  String get pulseSourceGarmin;

  /// No description provided for @pulseSourceSimulatedFeed.
  ///
  /// In en, this message translates to:
  /// **'Simulated feed · observation time'**
  String get pulseSourceSimulatedFeed;

  /// No description provided for @pulseSourceSimulationArchive.
  ///
  /// In en, this message translates to:
  /// **'Simulation archive'**
  String get pulseSourceSimulationArchive;

  /// No description provided for @pulseStatusHeading.
  ///
  /// In en, this message translates to:
  /// **'Current pulse status'**
  String get pulseStatusHeading;

  /// No description provided for @statusStable.
  ///
  /// In en, this message translates to:
  /// **'Stable'**
  String get statusStable;

  /// No description provided for @statusChange.
  ///
  /// In en, this message translates to:
  /// **'Change detected'**
  String get statusChange;

  /// No description provided for @statusAlarm.
  ///
  /// In en, this message translates to:
  /// **'Alarm'**
  String get statusAlarm;

  /// No description provided for @statusNotEvaluated.
  ///
  /// In en, this message translates to:
  /// **'Not evaluated'**
  String get statusNotEvaluated;

  /// No description provided for @statusNoData.
  ///
  /// In en, this message translates to:
  /// **'No data'**
  String get statusNoData;

  /// No description provided for @statusStale.
  ///
  /// In en, this message translates to:
  /// **'Stale reading'**
  String get statusStale;

  /// No description provided for @statusInsufficientHistory.
  ///
  /// In en, this message translates to:
  /// **'Insufficient history ({count}/{needed})'**
  String statusInsufficientHistory(int count, int needed);

  /// No description provided for @statusContextOnly.
  ///
  /// In en, this message translates to:
  /// **'Context only'**
  String get statusContextOnly;

  /// No description provided for @statusPersistent.
  ///
  /// In en, this message translates to:
  /// **'Persistent'**
  String get statusPersistent;

  /// No description provided for @zonesSummaryLabel.
  ///
  /// In en, this message translates to:
  /// **'Body zones evaluated: {count}'**
  String zonesSummaryLabel(int count);

  /// No description provided for @confirmDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm pulse reading?'**
  String get confirmDialogTitle;

  /// No description provided for @confirmDialogDemoTitle.
  ///
  /// In en, this message translates to:
  /// **'Demo data will be removed'**
  String get confirmDialogDemoTitle;

  /// No description provided for @confirmDialogDemoBody.
  ///
  /// In en, this message translates to:
  /// **'Saving real data will remove the demo data.'**
  String get confirmDialogDemoBody;

  /// No description provided for @confirmDialogWarningsIntro.
  ///
  /// In en, this message translates to:
  /// **'Review these warnings before saving:'**
  String get confirmDialogWarningsIntro;

  /// No description provided for @confirmDialogLocalNote.
  ///
  /// In en, this message translates to:
  /// **'This reading will be saved locally on this device.'**
  String get confirmDialogLocalNote;

  /// No description provided for @confirmDialogCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get confirmDialogCancel;

  /// No description provided for @confirmDialogConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm and save'**
  String get confirmDialogConfirm;

  /// No description provided for @warningUnusualValue.
  ///
  /// In en, this message translates to:
  /// **'This pulse value is outside the typical range.'**
  String get warningUnusualValue;

  /// No description provided for @warningFutureTimestamp.
  ///
  /// In en, this message translates to:
  /// **'The measurement time is in the future.'**
  String get warningFutureTimestamp;

  /// No description provided for @warningOldMeasurement.
  ///
  /// In en, this message translates to:
  /// **'The measurement time is more than seven days old.'**
  String get warningOldMeasurement;

  /// No description provided for @warningFallback.
  ///
  /// In en, this message translates to:
  /// **'Review this reading before saving ({code}).'**
  String warningFallback(String code);

  /// No description provided for @errorBpmRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a pulse in bpm.'**
  String get errorBpmRequired;

  /// No description provided for @errorBpmInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a positive number in bpm.'**
  String get errorBpmInvalid;

  /// No description provided for @errorTimeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid UTC time (YYYY-MM-DD HH:MM).'**
  String get errorTimeInvalid;

  /// No description provided for @errorNoteTooLong.
  ///
  /// In en, this message translates to:
  /// **'Note must contain at most 2,000 characters.'**
  String get errorNoteTooLong;

  /// No description provided for @errorIdempotencyConflict.
  ///
  /// In en, this message translates to:
  /// **'This submission conflicts with a previously saved reading. Edit a field and try again.'**
  String get errorIdempotencyConflict;

  /// No description provided for @errorActionExpired.
  ///
  /// In en, this message translates to:
  /// **'The target profile changed before saving. Review and try again.'**
  String get errorActionExpired;

  /// No description provided for @errorLocalServiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The local service could not be reached. This action was not confirmed.'**
  String get errorLocalServiceUnavailable;

  /// No description provided for @errorStorageBusy.
  ///
  /// In en, this message translates to:
  /// **'The local store is busy. Try again; your entry has been kept.'**
  String get errorStorageBusy;

  /// No description provided for @errorNotFoundReplaces.
  ///
  /// In en, this message translates to:
  /// **'The original reading to correct was not found.'**
  String get errorNotFoundReplaces;

  /// No description provided for @errorGenericSave.
  ///
  /// In en, this message translates to:
  /// **'The reading could not be saved. Your entry has been kept.'**
  String get errorGenericSave;

  /// No description provided for @semanticsBpmField.
  ///
  /// In en, this message translates to:
  /// **'Pulse reading in beats per minute'**
  String get semanticsBpmField;

  /// No description provided for @semanticsTimeField.
  ///
  /// In en, this message translates to:
  /// **'Optional measurement time in UTC'**
  String get semanticsTimeField;

  /// No description provided for @semanticsNoteField.
  ///
  /// In en, this message translates to:
  /// **'Optional note for the pulse reading'**
  String get semanticsNoteField;

  /// No description provided for @semanticsSaveButton.
  ///
  /// In en, this message translates to:
  /// **'Save pulse reading'**
  String get semanticsSaveButton;

  /// No description provided for @startupStorageError.
  ///
  /// In en, this message translates to:
  /// **'Pulsys could not open local storage.'**
  String get startupStorageError;

  /// No description provided for @pulseStatusLastAvailable.
  ///
  /// In en, this message translates to:
  /// **'Last available pulse status'**
  String get pulseStatusLastAvailable;

  /// No description provided for @pulseStatusUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Pulse status could not be refreshed.'**
  String get pulseStatusUnavailable;

  /// No description provided for @pulseStatusRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry pulse status'**
  String get pulseStatusRetry;

  /// No description provided for @pulseHistoryLastAvailable.
  ///
  /// In en, this message translates to:
  /// **'Last available pulse history'**
  String get pulseHistoryLastAvailable;

  /// No description provided for @pulseRecoveryNewerVersion.
  ///
  /// In en, this message translates to:
  /// **'A pending reading requires a newer app version. It has been kept on this device.'**
  String get pulseRecoveryNewerVersion;

  /// No description provided for @pulseRecoveryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'A pending reading could not be recovered. It has been kept on this device.'**
  String get pulseRecoveryUnavailable;

  /// No description provided for @pulseRecoveryRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry recovery'**
  String get pulseRecoveryRetry;

  /// No description provided for @pulseCorrectionHeading.
  ///
  /// In en, this message translates to:
  /// **'Correcting a previous reading'**
  String get pulseCorrectionHeading;

  /// No description provided for @pulseCorrectAction.
  ///
  /// In en, this message translates to:
  /// **'Correct reading'**
  String get pulseCorrectAction;

  /// No description provided for @pulseDestinationLabel.
  ///
  /// In en, this message translates to:
  /// **'Save for {target}'**
  String pulseDestinationLabel(String target);

  /// No description provided for @pulseLocalProfile.
  ///
  /// In en, this message translates to:
  /// **'Local profile'**
  String get pulseLocalProfile;

  /// No description provided for @bodyLegendTitle.
  ///
  /// In en, this message translates to:
  /// **'Zone status'**
  String get bodyLegendTitle;

  /// Título de pantalla.
  ///
  /// In en, this message translates to:
  /// **'Body zones'**
  String get bodyTitle;

  /// Encabezado de la figura anatómica frontal.
  ///
  /// In en, this message translates to:
  /// **'Front view'**
  String get bodyFront;

  /// Encabezado de la lista equivalente.
  ///
  /// In en, this message translates to:
  /// **'Zone list'**
  String get bodyList;

  /// Abre la lista desde la figura.
  ///
  /// In en, this message translates to:
  /// **'Show zone list'**
  String get bodyShowList;

  /// Vuelve a la figura desde la lista.
  ///
  /// In en, this message translates to:
  /// **'Show body figure'**
  String get bodyShowFigure;

  /// Marca datos simulados en pantalla y ficha.
  ///
  /// In en, this message translates to:
  /// **'DEMO'**
  String get bodyDemo;

  /// Lectura de zonas en curso.
  ///
  /// In en, this message translates to:
  /// **'Loading body zones…'**
  String get bodyLoading;

  /// Fallo de lectura de las zonas.
  ///
  /// In en, this message translates to:
  /// **'Body zones could not be loaded.'**
  String get bodyLoadError;

  /// Reintenta la consulta.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get bodyRetry;

  /// Cierra la ficha de zona.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get bodyClose;

  /// Estado estable devuelto por Rust.
  ///
  /// In en, this message translates to:
  /// **'Stable'**
  String get bodyStable;

  /// Cambio devuelto por Rust.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get bodyChange;

  /// Alarma devuelta por Rust.
  ///
  /// In en, this message translates to:
  /// **'Alarm'**
  String get bodyAlarm;

  /// Estado sin evaluar devuelto por Rust.
  ///
  /// In en, this message translates to:
  /// **'Not evaluated'**
  String get bodyNotEvaluated;

  /// La respuesta no contiene esta zona.
  ///
  /// In en, this message translates to:
  /// **'Status unavailable'**
  String get bodyStatusUnavailable;

  /// Fecha del resumen completo.
  ///
  /// In en, this message translates to:
  /// **'Snapshot time (UTC)'**
  String get bodySnapshotTime;

  /// Encabezado de cada evaluación individual.
  ///
  /// In en, this message translates to:
  /// **'Symptom evaluation'**
  String get bodyEvaluation;

  /// Motivo devuelto en la evaluación.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get bodyReason;

  /// Motivo no_data.
  ///
  /// In en, this message translates to:
  /// **'No data'**
  String get bodyNoData;

  /// Motivo stale.
  ///
  /// In en, this message translates to:
  /// **'Stale reading'**
  String get bodyStale;

  /// Motivo too_few_data.
  ///
  /// In en, this message translates to:
  /// **'Insufficient history'**
  String get bodyTooFewData;

  /// Motivo not_applicable.
  ///
  /// In en, this message translates to:
  /// **'Context only'**
  String get bodyNotApplicable;

  /// El campo no aparece en la respuesta.
  ///
  /// In en, this message translates to:
  /// **'Not provided'**
  String get bodyMissing;

  /// Fecha de la evaluación individual.
  ///
  /// In en, this message translates to:
  /// **'Evaluation time (UTC)'**
  String get bodyEvaluationTime;

  /// Tipo de procedencia de la evaluación.
  ///
  /// In en, this message translates to:
  /// **'Source type'**
  String get bodySourceKind;

  /// Referencia de la fuente devuelta por el núcleo.
  ///
  /// In en, this message translates to:
  /// **'Source reference'**
  String get bodySourceRef;

  /// Tipo de fuente published.
  ///
  /// In en, this message translates to:
  /// **'Published source'**
  String get bodyPublished;

  /// Tipo de fuente approved_protocol.
  ///
  /// In en, this message translates to:
  /// **'Approved protocol'**
  String get bodyApprovedProtocol;

  /// Tipo de fuente demo_heuristic.
  ///
  /// In en, this message translates to:
  /// **'Demo rule, not medical advice.'**
  String get bodyDemoHeuristic;

  /// Identificador de regla sin traducir.
  ///
  /// In en, this message translates to:
  /// **'Rule ID'**
  String get bodyRuleId;

  /// Versión de la regla sin traducir.
  ///
  /// In en, this message translates to:
  /// **'Rule version'**
  String get bodyRuleVersion;

  /// La zona carece de evaluaciones individuales y sus metadatos.
  ///
  /// In en, this message translates to:
  /// **'No symptom evaluation was provided for this zone.'**
  String get bodyNoEvidence;

  /// Nombre anatómico de head.
  ///
  /// In en, this message translates to:
  /// **'Head'**
  String get bodyHead;

  /// Nombre anatómico de neck.
  ///
  /// In en, this message translates to:
  /// **'Neck'**
  String get bodyNeck;

  /// Nombre anatómico de chest.
  ///
  /// In en, this message translates to:
  /// **'Chest'**
  String get bodyChest;

  /// Nombre anatómico de abdomen.
  ///
  /// In en, this message translates to:
  /// **'Abdomen'**
  String get bodyAbdomen;

  /// Nombre anatómico de right_arm.
  ///
  /// In en, this message translates to:
  /// **'Right arm'**
  String get bodyRightArm;

  /// Nombre anatómico de left_arm.
  ///
  /// In en, this message translates to:
  /// **'Left arm'**
  String get bodyLeftArm;

  /// Nombre anatómico de right_hand.
  ///
  /// In en, this message translates to:
  /// **'Right hand'**
  String get bodyRightHand;

  /// Nombre anatómico de left_hand.
  ///
  /// In en, this message translates to:
  /// **'Left hand'**
  String get bodyLeftHand;

  /// Nombre anatómico de right_leg.
  ///
  /// In en, this message translates to:
  /// **'Right leg'**
  String get bodyRightLeg;

  /// Nombre anatómico de left_leg.
  ///
  /// In en, this message translates to:
  /// **'Left leg'**
  String get bodyLeftLeg;

  /// Nombre anatómico de right_foot.
  ///
  /// In en, this message translates to:
  /// **'Right foot'**
  String get bodyRightFoot;

  /// Nombre anatómico de left_foot.
  ///
  /// In en, this message translates to:
  /// **'Left foot'**
  String get bodyLeftFoot;

  /// Nombre anatómico de back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get bodyBack;

  /// Nombre anatómico de other.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get bodyOther;

  /// No description provided for @navEvaluation.
  ///
  /// In en, this message translates to:
  /// **'Evaluation'**
  String get navEvaluation;

  /// No description provided for @navReadings.
  ///
  /// In en, this message translates to:
  /// **'Readings'**
  String get navReadings;

  /// No description provided for @navPreviousResult.
  ///
  /// In en, this message translates to:
  /// **'{result} could not be refreshed. Previous data from {time}.'**
  String navPreviousResult(String result, String time);

  /// No description provided for @navResultFailed.
  ///
  /// In en, this message translates to:
  /// **'{result} could not be loaded.'**
  String navResultFailed(String result);

  /// No description provided for @navResultLoading.
  ///
  /// In en, this message translates to:
  /// **'{result} is loading.'**
  String navResultLoading(String result);

  /// No description provided for @navEvaluationNotForReading.
  ///
  /// In en, this message translates to:
  /// **'Evaluation unavailable for this reading.'**
  String get navEvaluationNotForReading;

  /// No description provided for @navReason.
  ///
  /// In en, this message translates to:
  /// **'Reason and evaluation'**
  String get navReason;

  /// No description provided for @navSources.
  ///
  /// In en, this message translates to:
  /// **'Sources'**
  String get navSources;

  /// No description provided for @navMeasurements.
  ///
  /// In en, this message translates to:
  /// **'Measurements used'**
  String get navMeasurements;

  /// No description provided for @navEvidenceRecords.
  ///
  /// In en, this message translates to:
  /// **'Evaluation record IDs: {ids}'**
  String navEvidenceRecords(String ids);

  /// No description provided for @historyPersistentAlert.
  ///
  /// In en, this message translates to:
  /// **'Persistent pulse change'**
  String get historyPersistentAlert;

  /// No description provided for @historyRangeEmpty.
  ///
  /// In en, this message translates to:
  /// **'No pulse readings in the selected range ({range}).'**
  String historyRangeEmpty(String range);

  /// No description provided for @navEvaluatedRecord.
  ///
  /// In en, this message translates to:
  /// **'Evaluated record: {id}'**
  String navEvaluatedRecord(String id);

  /// No description provided for @navEvidenceEvents.
  ///
  /// In en, this message translates to:
  /// **'Evaluation event IDs: {ids}'**
  String navEvidenceEvents(String ids);

  /// No description provided for @navLatestPulse.
  ///
  /// In en, this message translates to:
  /// **'Latest pulse reading'**
  String get navLatestPulse;

  /// No description provided for @readingSymptom.
  ///
  /// In en, this message translates to:
  /// **'Symptom'**
  String get readingSymptom;

  /// No description provided for @readingTemperature.
  ///
  /// In en, this message translates to:
  /// **'Body temperature'**
  String get readingTemperature;

  /// No description provided for @readingScoreUnit.
  ///
  /// In en, this message translates to:
  /// **'/10'**
  String get readingScoreUnit;

  /// No description provided for @readingPressureUnit.
  ///
  /// In en, this message translates to:
  /// **'mmHg'**
  String get readingPressureUnit;

  /// No description provided for @readingTempUnit.
  ///
  /// In en, this message translates to:
  /// **'°C'**
  String get readingTempUnit;

  /// No description provided for @readingGlucoseUnit.
  ///
  /// In en, this message translates to:
  /// **'mg/dL'**
  String get readingGlucoseUnit;

  /// No description provided for @readingSleepUnit.
  ///
  /// In en, this message translates to:
  /// **'h'**
  String get readingSleepUnit;

  /// No description provided for @readingOxygenUnit.
  ///
  /// In en, this message translates to:
  /// **'%'**
  String get readingOxygenUnit;

  /// No description provided for @readingRadiationUnit.
  ///
  /// In en, this message translates to:
  /// **'µSv/h'**
  String get readingRadiationUnit;

  /// No description provided for @readingDistanceUnit.
  ///
  /// In en, this message translates to:
  /// **'km'**
  String get readingDistanceUnit;

  /// No description provided for @readingNutritionUnit.
  ///
  /// In en, this message translates to:
  /// **'kcal'**
  String get readingNutritionUnit;

  /// No description provided for @readingQualityPoor.
  ///
  /// In en, this message translates to:
  /// **'Poor'**
  String get readingQualityPoor;

  /// No description provided for @readingQualityFair.
  ///
  /// In en, this message translates to:
  /// **'Fair'**
  String get readingQualityFair;

  /// No description provided for @readingQualityGood.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get readingQualityGood;

  /// No description provided for @eventNeedHelp.
  ///
  /// In en, this message translates to:
  /// **'Help request'**
  String get eventNeedHelp;

  /// No description provided for @eventFeelingReport.
  ///
  /// In en, this message translates to:
  /// **'How I feel'**
  String get eventFeelingReport;

  /// No description provided for @eventSyncope.
  ///
  /// In en, this message translates to:
  /// **'Fainting'**
  String get eventSyncope;

  /// No description provided for @eventVisualFieldLoss.
  ///
  /// In en, this message translates to:
  /// **'Visual field loss'**
  String get eventVisualFieldLoss;

  /// No description provided for @eventSuspectedClot.
  ///
  /// In en, this message translates to:
  /// **'Suspected clot'**
  String get eventSuspectedClot;

  /// No description provided for @entryLog.
  ///
  /// In en, this message translates to:
  /// **'Log a reading'**
  String get entryLog;

  /// No description provided for @formOpenPulse.
  ///
  /// In en, this message translates to:
  /// **'Open Pulse'**
  String get formOpenPulse;

  /// No description provided for @formRecoveryRejected.
  ///
  /// In en, this message translates to:
  /// **'The local store rejected the earlier entry.'**
  String get formRecoveryRejected;

  /// No description provided for @pulseRecoveryRejected.
  ///
  /// In en, this message translates to:
  /// **'The local store rejected the earlier pulse reading. No reading was added.'**
  String get pulseRecoveryRejected;

  /// No description provided for @reasonsAbove.
  ///
  /// In en, this message translates to:
  /// **'Above the rule reference'**
  String get reasonsAbove;

  /// No description provided for @reasonsBelow.
  ///
  /// In en, this message translates to:
  /// **'Below the rule reference'**
  String get reasonsBelow;

  /// No description provided for @reasonsBaseline.
  ///
  /// In en, this message translates to:
  /// **'Personal reference'**
  String get reasonsBaseline;

  /// No description provided for @historyOpenDemo.
  ///
  /// In en, this message translates to:
  /// **'Explore DEMO scenarios'**
  String get historyOpenDemo;

  /// No description provided for @entryType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get entryType;

  /// No description provided for @entryVoiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Voice unavailable'**
  String get entryVoiceUnavailable;

  /// No description provided for @entryPick.
  ///
  /// In en, this message translates to:
  /// **'Choose a reading'**
  String get entryPick;

  /// No description provided for @entryRecordDetail.
  ///
  /// In en, this message translates to:
  /// **'Reading history'**
  String get entryRecordDetail;

  /// No description provided for @entryHelpDescription.
  ///
  /// In en, this message translates to:
  /// **'Record an urgent event on this device.'**
  String get entryHelpDescription;

  /// No description provided for @entryPendingReview.
  ///
  /// In en, this message translates to:
  /// **'Review the previous entry before saving another reading.'**
  String get entryPendingReview;

  /// No description provided for @entryNoLink.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get entryNoLink;

  /// No description provided for @entryAccess.
  ///
  /// In en, this message translates to:
  /// **'Profile and reports'**
  String get entryAccess;

  /// No description provided for @entryLastUpdate.
  ///
  /// In en, this message translates to:
  /// **'Updated {time}'**
  String entryLastUpdate(String time);

  /// No description provided for @entryCount.
  ///
  /// In en, this message translates to:
  /// **'{count} pending'**
  String entryCount(int count);

  /// No description provided for @entryFailed.
  ///
  /// In en, this message translates to:
  /// **'{count} failed'**
  String entryFailed(int count);

  /// No description provided for @entryReadings.
  ///
  /// In en, this message translates to:
  /// **'Measurements'**
  String get entryReadings;

  /// No description provided for @entrySaved.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device'**
  String get entrySaved;

  /// No description provided for @entryNoAssessment.
  ///
  /// In en, this message translates to:
  /// **'No assessment'**
  String get entryNoAssessment;

  /// No description provided for @entryDeviceData.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get entryDeviceData;

  /// No description provided for @entryRecordSymptom.
  ///
  /// In en, this message translates to:
  /// **'Log a symptom'**
  String get entryRecordSymptom;

  /// No description provided for @entryFeedback.
  ///
  /// In en, this message translates to:
  /// **'Log how you feel'**
  String get entryFeedback;

  /// No description provided for @entryBodyLabel.
  ///
  /// In en, this message translates to:
  /// **'Body map'**
  String get entryBodyLabel;

  /// No description provided for @entryAlertCount.
  ///
  /// In en, this message translates to:
  /// **'View event alerts ({count})'**
  String entryAlertCount(int count);

  /// No description provided for @formRecordTitle.
  ///
  /// In en, this message translates to:
  /// **'Record {indicator}'**
  String formRecordTitle(String indicator);

  /// No description provided for @formCorrectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Correct {indicator}'**
  String formCorrectionTitle(String indicator);

  /// No description provided for @formEventMessage.
  ///
  /// In en, this message translates to:
  /// **'Message (optional)'**
  String get formEventMessage;

  /// No description provided for @formEventTime.
  ///
  /// In en, this message translates to:
  /// **'Event time (UTC)'**
  String get formEventTime;

  /// No description provided for @formReviewEvent.
  ///
  /// In en, this message translates to:
  /// **'Review event'**
  String get formReviewEvent;

  /// No description provided for @formReviewRecord.
  ///
  /// In en, this message translates to:
  /// **'Review reading'**
  String get formReviewRecord;

  /// No description provided for @formReviewPrior.
  ///
  /// In en, this message translates to:
  /// **'Review an earlier entry'**
  String get formReviewPrior;

  /// No description provided for @formPriorReceipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt for an earlier entry'**
  String get formPriorReceipt;

  /// No description provided for @formPriorDraftKept.
  ///
  /// In en, this message translates to:
  /// **'Continue to this form after resolving the earlier entry.'**
  String get formPriorDraftKept;

  /// No description provided for @formContinueToForm.
  ///
  /// In en, this message translates to:
  /// **'Continue to form'**
  String get formContinueToForm;

  /// No description provided for @formDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get formDone;

  /// No description provided for @formCheckPending.
  ///
  /// In en, this message translates to:
  /// **'Checking for a pending entry…'**
  String get formCheckPending;

  /// No description provided for @formPendingPulse.
  ///
  /// In en, this message translates to:
  /// **'A pulse reading is pending. Open Pulse to resolve it before saving another entry.'**
  String get formPendingPulse;

  /// No description provided for @formRecoveryBlocked.
  ///
  /// In en, this message translates to:
  /// **'The app could not check for a pending entry. Retry recovery.'**
  String get formRecoveryBlocked;

  /// No description provided for @formRecoveryNewer.
  ///
  /// In en, this message translates to:
  /// **'A pending entry needs a newer app version. It is still on this device.'**
  String get formRecoveryNewer;

  /// No description provided for @formUnresolvedSave.
  ///
  /// In en, this message translates to:
  /// **'The save result is unknown. Retry to check the same entry.'**
  String get formUnresolvedSave;

  /// No description provided for @formUnresolvedDiscard.
  ///
  /// In en, this message translates to:
  /// **'The discard result is unknown. Retry to resolve the pending review.'**
  String get formUnresolvedDiscard;

  /// No description provided for @formRetrySave.
  ///
  /// In en, this message translates to:
  /// **'Retry save'**
  String get formRetrySave;

  /// No description provided for @formRetryDiscard.
  ///
  /// In en, this message translates to:
  /// **'Retry discard'**
  String get formRetryDiscard;

  /// No description provided for @formDiscardPending.
  ///
  /// In en, this message translates to:
  /// **'Discard pending entry'**
  String get formDiscardPending;

  /// No description provided for @formBackToEditing.
  ///
  /// In en, this message translates to:
  /// **'Back to editing'**
  String get formBackToEditing;

  /// No description provided for @formDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard this draft?'**
  String get formDiscardTitle;

  /// No description provided for @formDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'Your unsaved edits will be lost.'**
  String get formDiscardBody;

  /// No description provided for @formKeepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get formKeepEditing;

  /// No description provided for @formDiscardDraft.
  ///
  /// In en, this message translates to:
  /// **'Discard draft'**
  String get formDiscardDraft;

  /// No description provided for @formDestinationChanged.
  ///
  /// In en, this message translates to:
  /// **'The destination changed. Review it before saving again.'**
  String get formDestinationChanged;

  /// No description provided for @formInvalidField.
  ///
  /// In en, this message translates to:
  /// **'Check {field}. The local store rejected this value.'**
  String formInvalidField(String field);

  /// No description provided for @formRejected.
  ///
  /// In en, this message translates to:
  /// **'The local store rejected this entry. Check the values and try again.'**
  String get formRejected;

  /// No description provided for @formConflictingKey.
  ///
  /// In en, this message translates to:
  /// **'The local store could not match this submission to its entry. Your draft has been kept.'**
  String get formConflictingKey;

  /// No description provided for @formInvalidCorrection.
  ///
  /// In en, this message translates to:
  /// **'The original reading is unavailable for correction.'**
  String get formInvalidCorrection;

  /// No description provided for @formSystolic.
  ///
  /// In en, this message translates to:
  /// **'Systolic'**
  String get formSystolic;

  /// No description provided for @formDiastolic.
  ///
  /// In en, this message translates to:
  /// **'Diastolic'**
  String get formDiastolic;

  /// No description provided for @formValueWithUnit.
  ///
  /// In en, this message translates to:
  /// **'{value} ({unit})'**
  String formValueWithUnit(String value, String unit);

  /// No description provided for @formMoodScore.
  ///
  /// In en, this message translates to:
  /// **'Mood score'**
  String get formMoodScore;

  /// No description provided for @formSymptomScore.
  ///
  /// In en, this message translates to:
  /// **'Severity'**
  String get formSymptomScore;

  /// No description provided for @formZoneRequired.
  ///
  /// In en, this message translates to:
  /// **'Body zone'**
  String get formZoneRequired;

  /// No description provided for @formZoneOptional.
  ///
  /// In en, this message translates to:
  /// **'Body zone (optional)'**
  String get formZoneOptional;

  /// No description provided for @formNoSelection.
  ///
  /// In en, this message translates to:
  /// **'Not specified'**
  String get formNoSelection;

  /// No description provided for @formZoneError.
  ///
  /// In en, this message translates to:
  /// **'Select a body zone.'**
  String get formZoneError;

  /// No description provided for @formSleepStart.
  ///
  /// In en, this message translates to:
  /// **'Went to bed (UTC)'**
  String get formSleepStart;

  /// No description provided for @formSleepEnd.
  ///
  /// In en, this message translates to:
  /// **'Woke up (UTC)'**
  String get formSleepEnd;

  /// No description provided for @formSleepQuality.
  ///
  /// In en, this message translates to:
  /// **'Sleep quality (optional)'**
  String get formSleepQuality;

  /// No description provided for @formSymptomDescription.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get formSymptomDescription;

  /// No description provided for @formDecimalRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a number.'**
  String get formDecimalRequired;

  /// No description provided for @formScoreRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number from 0 to 10.'**
  String get formScoreRequired;

  /// No description provided for @formTimeRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid UTC time.'**
  String get formTimeRequired;

  /// No description provided for @formTimeFormat.
  ///
  /// In en, this message translates to:
  /// **'YYYY-MM-DD HH:MM, with optional seconds'**
  String get formTimeFormat;

  /// No description provided for @formDemoDestination.
  ///
  /// In en, this message translates to:
  /// **'DEMO data on this device'**
  String get formDemoDestination;

  /// No description provided for @formReviewLocal.
  ///
  /// In en, this message translates to:
  /// **'This entry will be saved on this device.'**
  String get formReviewLocal;

  /// No description provided for @formReceiptTime.
  ///
  /// In en, this message translates to:
  /// **'Entry time {time}'**
  String formReceiptTime(String time);

  /// No description provided for @formReceiptId.
  ///
  /// In en, this message translates to:
  /// **'Local receipt ID {id}'**
  String formReceiptId(String id);

  /// No description provided for @formWarningUnusual.
  ///
  /// In en, this message translates to:
  /// **'This value is outside the usual range.'**
  String get formWarningUnusual;

  /// No description provided for @recordHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Record history'**
  String get recordHistoryTitle;

  /// No description provided for @recordHistoryAdd.
  ///
  /// In en, this message translates to:
  /// **'Add reading'**
  String get recordHistoryAdd;

  /// No description provided for @recordHistoryAllTime.
  ///
  /// In en, this message translates to:
  /// **'All time'**
  String get recordHistoryAllTime;

  /// No description provided for @recordHistoryShowSuperseded.
  ///
  /// In en, this message translates to:
  /// **'Include superseded versions'**
  String get recordHistoryShowSuperseded;

  /// No description provided for @recordHistoryZone.
  ///
  /// In en, this message translates to:
  /// **'Body zone'**
  String get recordHistoryZone;

  /// No description provided for @recordHistoryAllZones.
  ///
  /// In en, this message translates to:
  /// **'All zones'**
  String get recordHistoryAllZones;

  /// No description provided for @recordHistoryLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading records…'**
  String get recordHistoryLoading;

  /// No description provided for @recordHistoryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Records could not be loaded.'**
  String get recordHistoryUnavailable;

  /// No description provided for @recordHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No records match these filters.'**
  String get recordHistoryEmpty;

  /// No description provided for @recordHistoryLimit.
  ///
  /// In en, this message translates to:
  /// **'The table is limited to the latest {count} records for these filters.'**
  String recordHistoryLimit(int count);

  /// No description provided for @recordHistoryTrend.
  ///
  /// In en, this message translates to:
  /// **'Trend'**
  String get recordHistoryTrend;

  /// No description provided for @recordHistoryTrendChooseZone.
  ///
  /// In en, this message translates to:
  /// **'Choose a body zone to view its trend.'**
  String get recordHistoryTrendChooseZone;

  /// No description provided for @recordHistoryTrendEmpty.
  ///
  /// In en, this message translates to:
  /// **'No effective measurements are available for the trend.'**
  String get recordHistoryTrendEmpty;

  /// No description provided for @recordHistoryTrendSample.
  ///
  /// In en, this message translates to:
  /// **'Plotting {shown} of {total} effective readings.'**
  String recordHistoryTrendSample(int shown, int total);

  /// No description provided for @recordHistoryScale.
  ///
  /// In en, this message translates to:
  /// **'{minimum}–{maximum} {unit}'**
  String recordHistoryScale(String minimum, String maximum, String unit);

  /// No description provided for @recordHistoryPlotDescription.
  ///
  /// In en, this message translates to:
  /// **'Trend chart. Exact readings and times are in the table below.'**
  String get recordHistoryPlotDescription;

  /// No description provided for @recordHistorySystolic.
  ///
  /// In en, this message translates to:
  /// **'Systolic'**
  String get recordHistorySystolic;

  /// No description provided for @recordHistoryDiastolic.
  ///
  /// In en, this message translates to:
  /// **'Diastolic'**
  String get recordHistoryDiastolic;

  /// No description provided for @recordHistoryMeasured.
  ///
  /// In en, this message translates to:
  /// **'Measured'**
  String get recordHistoryMeasured;

  /// No description provided for @recordHistoryRecorded.
  ///
  /// In en, this message translates to:
  /// **'Recorded'**
  String get recordHistoryRecorded;

  /// No description provided for @recordHistoryReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get recordHistoryReading;

  /// No description provided for @recordHistoryDetails.
  ///
  /// In en, this message translates to:
  /// **'Record details'**
  String get recordHistoryDetails;

  /// No description provided for @recordHistoryViewDetails.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get recordHistoryViewDetails;

  /// No description provided for @recordHistoryEffective.
  ///
  /// In en, this message translates to:
  /// **'Effective'**
  String get recordHistoryEffective;

  /// No description provided for @recordHistorySuperseded.
  ///
  /// In en, this message translates to:
  /// **'Superseded'**
  String get recordHistorySuperseded;

  /// No description provided for @recordHistoryNonEffective.
  ///
  /// In en, this message translates to:
  /// **'Non-effective'**
  String get recordHistoryNonEffective;

  /// No description provided for @recordHistoryFuture.
  ///
  /// In en, this message translates to:
  /// **'Future measurement'**
  String get recordHistoryFuture;

  /// No description provided for @recordHistoryVersions.
  ///
  /// In en, this message translates to:
  /// **'Other versions'**
  String get recordHistoryVersions;

  /// No description provided for @recordHistoryVersionEmpty.
  ///
  /// In en, this message translates to:
  /// **'No other versions were found.'**
  String get recordHistoryVersionEmpty;

  /// No description provided for @recordHistoryVersionsLimit.
  ///
  /// In en, this message translates to:
  /// **'Versions are drawn from the latest {count} records in this series.'**
  String recordHistoryVersionsLimit(int count);

  /// No description provided for @recordHistoryVersionsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Record versions could not be loaded.'**
  String get recordHistoryVersionsUnavailable;

  /// No description provided for @recordHistoryRecordId.
  ///
  /// In en, this message translates to:
  /// **'Record ID'**
  String get recordHistoryRecordId;

  /// No description provided for @recordHistoryRootId.
  ///
  /// In en, this message translates to:
  /// **'Root ID'**
  String get recordHistoryRootId;

  /// No description provided for @recordHistoryReplaces.
  ///
  /// In en, this message translates to:
  /// **'Replaces'**
  String get recordHistoryReplaces;

  /// No description provided for @recordHistorySupersededBy.
  ///
  /// In en, this message translates to:
  /// **'Superseded by'**
  String get recordHistorySupersededBy;

  /// No description provided for @recordHistorySource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get recordHistorySource;

  /// No description provided for @recordHistoryNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get recordHistoryNote;

  /// No description provided for @recordHistoryEvaluation.
  ///
  /// In en, this message translates to:
  /// **'Evaluation'**
  String get recordHistoryEvaluation;

  /// No description provided for @recordHistoryEvaluationUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Evaluation could not be loaded.'**
  String get recordHistoryEvaluationUnavailable;

  /// No description provided for @recordHistorySleepStart.
  ///
  /// In en, this message translates to:
  /// **'Sleep started'**
  String get recordHistorySleepStart;

  /// No description provided for @recordHistorySleepEnd.
  ///
  /// In en, this message translates to:
  /// **'Sleep ended'**
  String get recordHistorySleepEnd;

  /// No description provided for @recordHistorySleepQuality.
  ///
  /// In en, this message translates to:
  /// **'Sleep quality'**
  String get recordHistorySleepQuality;

  /// No description provided for @recordHistoryDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get recordHistoryDescription;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// No description provided for @profileLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading local profile…'**
  String get profileLoading;

  /// No description provided for @profileUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The local profile could not be loaded.'**
  String get profileUnavailable;

  /// No description provided for @profileNoIdentity.
  ///
  /// In en, this message translates to:
  /// **'No crew identity is saved on this device.'**
  String get profileNoIdentity;

  /// No description provided for @profileAstronautId.
  ///
  /// In en, this message translates to:
  /// **'Crew member ID'**
  String get profileAstronautId;

  /// No description provided for @profileMission.
  ///
  /// In en, this message translates to:
  /// **'Mission'**
  String get profileMission;

  /// No description provided for @profileMissionId.
  ///
  /// In en, this message translates to:
  /// **'Mission ID'**
  String get profileMissionId;

  /// No description provided for @profileMissionEpoch.
  ///
  /// In en, this message translates to:
  /// **'Mission start'**
  String get profileMissionEpoch;

  /// No description provided for @profileIdentityVersion.
  ///
  /// In en, this message translates to:
  /// **'Profile version'**
  String get profileIdentityVersion;

  /// No description provided for @profileOrigin.
  ///
  /// In en, this message translates to:
  /// **'Origin'**
  String get profileOrigin;

  /// No description provided for @profileOriginLocal.
  ///
  /// In en, this message translates to:
  /// **'Local profile'**
  String get profileOriginLocal;

  /// No description provided for @profileDemoNotice.
  ///
  /// In en, this message translates to:
  /// **'Simulated records. Not uploaded to ground.'**
  String get profileDemoNotice;

  /// No description provided for @profileCoreVersion.
  ///
  /// In en, this message translates to:
  /// **'Core version'**
  String get profileCoreVersion;

  /// No description provided for @profileRulesVersion.
  ///
  /// In en, this message translates to:
  /// **'Rules version'**
  String get profileRulesVersion;

  /// No description provided for @profileScenarios.
  ///
  /// In en, this message translates to:
  /// **'DEMO scenarios'**
  String get profileScenarios;

  /// No description provided for @profileRoutine.
  ///
  /// In en, this message translates to:
  /// **'Routine'**
  String get profileRoutine;

  /// No description provided for @profilePersistentChange.
  ///
  /// In en, this message translates to:
  /// **'Persistent change'**
  String get profilePersistentChange;

  /// No description provided for @profileAlarmEvent.
  ///
  /// In en, this message translates to:
  /// **'Alarm event'**
  String get profileAlarmEvent;

  /// No description provided for @profileDemoUnavailable.
  ///
  /// In en, this message translates to:
  /// **'DEMO scenarios are unavailable while real data is stored on this device.'**
  String get profileDemoUnavailable;

  /// No description provided for @profileReplaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace the current DEMO scenario?'**
  String get profileReplaceTitle;

  /// No description provided for @profileReplaceBody.
  ///
  /// In en, this message translates to:
  /// **'The current simulated profile, records and events will be replaced on this device.'**
  String get profileReplaceBody;

  /// No description provided for @profileReplaceAction.
  ///
  /// In en, this message translates to:
  /// **'Replace DEMO'**
  String get profileReplaceAction;

  /// No description provided for @profileClearTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove the current DEMO data?'**
  String get profileClearTitle;

  /// No description provided for @profileClearBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the simulated profile, records and events from this device.'**
  String get profileClearBody;

  /// No description provided for @profileClearAction.
  ///
  /// In en, this message translates to:
  /// **'Remove DEMO data'**
  String get profileClearAction;

  /// No description provided for @profileDemoWorking.
  ///
  /// In en, this message translates to:
  /// **'Updating DEMO data…'**
  String get profileDemoWorking;

  /// No description provided for @profileDemoLoaded.
  ///
  /// In en, this message translates to:
  /// **'DEMO scenario loaded.'**
  String get profileDemoLoaded;

  /// No description provided for @profileDemoRemoved.
  ///
  /// In en, this message translates to:
  /// **'DEMO data removed.'**
  String get profileDemoRemoved;

  /// No description provided for @profileDemoLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'The DEMO scenario could not be loaded.'**
  String get profileDemoLoadFailed;

  /// No description provided for @profileDemoClearFailed.
  ///
  /// In en, this message translates to:
  /// **'DEMO data could not be removed.'**
  String get profileDemoClearFailed;

  /// No description provided for @profileOpenCrew.
  ///
  /// In en, this message translates to:
  /// **'Other crew members'**
  String get profileOpenCrew;

  /// No description provided for @profileRow.
  ///
  /// In en, this message translates to:
  /// **'{label}: {value}'**
  String profileRow(String label, String value);

  /// No description provided for @profileReportTitle.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get profileReportTitle;

  /// No description provided for @profileReportPreview.
  ///
  /// In en, this message translates to:
  /// **'Current state preview'**
  String get profileReportPreview;

  /// No description provided for @profileReportLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading the report preview…'**
  String get profileReportLoading;

  /// No description provided for @profileReportUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The report preview could not be loaded.'**
  String get profileReportUnavailable;

  /// No description provided for @profileReportReading.
  ///
  /// In en, this message translates to:
  /// **'Latest recorded value'**
  String get profileReportReading;

  /// No description provided for @profileReportReadingAt.
  ///
  /// In en, this message translates to:
  /// **'Measured'**
  String get profileReportReadingAt;

  /// No description provided for @profileReportEvaluationAt.
  ///
  /// In en, this message translates to:
  /// **'Evaluated'**
  String get profileReportEvaluationAt;

  /// No description provided for @profileReportOccurredAt.
  ///
  /// In en, this message translates to:
  /// **'Occurred'**
  String get profileReportOccurredAt;

  /// No description provided for @profileReportState.
  ///
  /// In en, this message translates to:
  /// **'Overall assessment'**
  String get profileReportState;

  /// No description provided for @profileReportEscalation.
  ///
  /// In en, this message translates to:
  /// **'Escalation'**
  String get profileReportEscalation;

  /// No description provided for @profileReportWorst.
  ///
  /// In en, this message translates to:
  /// **'Main findings'**
  String get profileReportWorst;

  /// No description provided for @profileReportSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Snapshot time'**
  String get profileReportSnapshot;

  /// No description provided for @profileReportAlerts.
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get profileReportAlerts;

  /// No description provided for @profileReportNoAlerts.
  ///
  /// In en, this message translates to:
  /// **'No alerts were returned for this snapshot.'**
  String get profileReportNoAlerts;

  /// No description provided for @profileReportEvaluations.
  ///
  /// In en, this message translates to:
  /// **'Evaluations and readings'**
  String get profileReportEvaluations;

  /// No description provided for @profileReportNoEvaluations.
  ///
  /// In en, this message translates to:
  /// **'No evaluations were returned for this snapshot.'**
  String get profileReportNoEvaluations;

  /// No description provided for @profileReportContext.
  ///
  /// In en, this message translates to:
  /// **'Context readings'**
  String get profileReportContext;

  /// No description provided for @profileReportNoContext.
  ///
  /// In en, this message translates to:
  /// **'No context readings were returned for this snapshot.'**
  String get profileReportNoContext;

  /// No description provided for @profileReportSynchronization.
  ///
  /// In en, this message translates to:
  /// **'Synchronization'**
  String get profileReportSynchronization;

  /// No description provided for @profileReportQueue.
  ///
  /// In en, this message translates to:
  /// **'Pending: {pending} · Failed: {failed}'**
  String profileReportQueue(int pending, int failed);

  /// No description provided for @profileReportLastPush.
  ///
  /// In en, this message translates to:
  /// **'Last push'**
  String get profileReportLastPush;

  /// No description provided for @profileReportLastPull.
  ///
  /// In en, this message translates to:
  /// **'Last pull'**
  String get profileReportLastPull;

  /// No description provided for @profileReportTelemetry.
  ///
  /// In en, this message translates to:
  /// **'Include telemetry'**
  String get profileReportTelemetry;

  /// No description provided for @profileReportExportBody.
  ///
  /// In en, this message translates to:
  /// **'Save a complete JSON report on this device.'**
  String get profileReportExportBody;

  /// No description provided for @profileReportExport.
  ///
  /// In en, this message translates to:
  /// **'Export JSON'**
  String get profileReportExport;

  /// No description provided for @profileReportExporting.
  ///
  /// In en, this message translates to:
  /// **'Exporting…'**
  String get profileReportExporting;

  /// No description provided for @profileReportExportFailed.
  ///
  /// In en, this message translates to:
  /// **'The JSON report could not be exported.'**
  String get profileReportExportFailed;

  /// No description provided for @profileReportTelemetryTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Telemetry exceeds the export limit. Export again without telemetry.'**
  String get profileReportTelemetryTooLarge;

  /// No description provided for @profileReportExported.
  ///
  /// In en, this message translates to:
  /// **'JSON report saved on this device.'**
  String get profileReportExported;

  /// No description provided for @reportSaveCopy.
  ///
  /// In en, this message translates to:
  /// **'Save a copy…'**
  String get reportSaveCopy;

  /// No description provided for @reportSavingCopy.
  ///
  /// In en, this message translates to:
  /// **'Saving a copy…'**
  String get reportSavingCopy;

  /// No description provided for @reportCopyWarning.
  ///
  /// In en, this message translates to:
  /// **'This file contains health data. Choose a private folder on this device.'**
  String get reportCopyWarning;

  /// No description provided for @reportCopyWarningIos.
  ///
  /// In en, this message translates to:
  /// **'This file contains health data. Save a copy in Files under On My iPhone or iPad, Pulsys, Reports.'**
  String get reportCopyWarningIos;

  /// No description provided for @reportCopySavedIos.
  ///
  /// In en, this message translates to:
  /// **'Copy saved in the Pulsys Reports folder on this device.'**
  String get reportCopySavedIos;

  /// No description provided for @reportSaveCopyIos.
  ///
  /// In en, this message translates to:
  /// **'Save to Files on this device'**
  String get reportSaveCopyIos;

  /// No description provided for @reportCopySaved.
  ///
  /// In en, this message translates to:
  /// **'Copy saved.'**
  String get reportCopySaved;

  /// No description provided for @reportCopyCancelled.
  ///
  /// In en, this message translates to:
  /// **'Copy cancelled. The original is still available.'**
  String get reportCopyCancelled;

  /// No description provided for @reportCopyFailed.
  ///
  /// In en, this message translates to:
  /// **'Copy not confirmed. Check the destination before trying again.'**
  String get reportCopyFailed;

  /// No description provided for @profileReportExportedAt.
  ///
  /// In en, this message translates to:
  /// **'Generated'**
  String get profileReportExportedAt;

  /// No description provided for @profileReportExportSize.
  ///
  /// In en, this message translates to:
  /// **'File size: {bytes} bytes'**
  String profileReportExportSize(int bytes);

  /// No description provided for @profileReportExportCounts.
  ///
  /// In en, this message translates to:
  /// **'Records: {records} · Events: {events} · Evaluations: {evaluations} · Telemetry: {telemetry}'**
  String profileReportExportCounts(
    int records,
    int events,
    int evaluations,
    int telemetry,
  );

  /// No description provided for @profileEventsTitle.
  ///
  /// In en, this message translates to:
  /// **'Event history'**
  String get profileEventsTitle;

  /// No description provided for @profileEventsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading events…'**
  String get profileEventsLoading;

  /// No description provided for @profileEventsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Events could not be loaded.'**
  String get profileEventsUnavailable;

  /// No description provided for @profileEventsPrevious.
  ///
  /// In en, this message translates to:
  /// **'Events could not be refreshed. Showing the previous list.'**
  String get profileEventsPrevious;

  /// No description provided for @profileEventsLimit.
  ///
  /// In en, this message translates to:
  /// **'Showing up to {limit} of the most recent events.'**
  String profileEventsLimit(int limit);

  /// No description provided for @profileEventsUrgent.
  ///
  /// In en, this message translates to:
  /// **'Urgent events'**
  String get profileEventsUrgent;

  /// No description provided for @profileEventsNormal.
  ///
  /// In en, this message translates to:
  /// **'Other events'**
  String get profileEventsNormal;

  /// No description provided for @profileEventsNoUrgent.
  ///
  /// In en, this message translates to:
  /// **'No urgent events in this list.'**
  String get profileEventsNoUrgent;

  /// No description provided for @profileEventsNoNormal.
  ///
  /// In en, this message translates to:
  /// **'No other events in this list.'**
  String get profileEventsNoNormal;

  /// No description provided for @profileEventsAdd.
  ///
  /// In en, this message translates to:
  /// **'Record how you feel'**
  String get profileEventsAdd;

  /// No description provided for @profileEventsGroundUnknown.
  ///
  /// In en, this message translates to:
  /// **'Ground receipt is not confirmed.'**
  String get profileEventsGroundUnknown;

  /// No description provided for @profileEventsStatePending.
  ///
  /// In en, this message translates to:
  /// **'Synchronization pending'**
  String get profileEventsStatePending;

  /// No description provided for @profileEventsStateFailed.
  ///
  /// In en, this message translates to:
  /// **'Synchronization failed'**
  String get profileEventsStateFailed;

  /// No description provided for @profileEventsStateUnknown.
  ///
  /// In en, this message translates to:
  /// **'Synchronization status unavailable'**
  String get profileEventsStateUnknown;

  /// No description provided for @profileEventsLoggedAt.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get profileEventsLoggedAt;

  /// No description provided for @profileEventsIdentifier.
  ///
  /// In en, this message translates to:
  /// **'Event ID'**
  String get profileEventsIdentifier;

  /// No description provided for @profileEventsZone.
  ///
  /// In en, this message translates to:
  /// **'Body zone'**
  String get profileEventsZone;

  /// No description provided for @profileEventsCertainty.
  ///
  /// In en, this message translates to:
  /// **'Certainty'**
  String get profileEventsCertainty;

  /// No description provided for @profileEventsSymptom.
  ///
  /// In en, this message translates to:
  /// **'Reported symptom'**
  String get profileEventsSymptom;

  /// No description provided for @profileEventsSuspicion.
  ///
  /// In en, this message translates to:
  /// **'Suspicion'**
  String get profileEventsSuspicion;

  /// No description provided for @reasonsOverallStatus.
  ///
  /// In en, this message translates to:
  /// **'Overall evaluation · {status}'**
  String reasonsOverallStatus(String status);

  /// No description provided for @reasonsNoPrincipal.
  ///
  /// In en, this message translates to:
  /// **'No primary reason is available for this evaluation.'**
  String get reasonsNoPrincipal;

  /// No description provided for @reasonsAlerts.
  ///
  /// In en, this message translates to:
  /// **'Active event alerts'**
  String get reasonsAlerts;

  /// No description provided for @reasonsAnomalies.
  ///
  /// In en, this message translates to:
  /// **'Measurement changes and alarms'**
  String get reasonsAnomalies;

  /// No description provided for @reasonsZones.
  ///
  /// In en, this message translates to:
  /// **'Zone evaluations'**
  String get reasonsZones;

  /// No description provided for @reasonsIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Incomplete measurement evaluations'**
  String get reasonsIncomplete;

  /// No description provided for @reasonsEvidence.
  ///
  /// In en, this message translates to:
  /// **'Evidence and sources'**
  String get reasonsEvidence;

  /// No description provided for @reasonsNoEvidence.
  ///
  /// In en, this message translates to:
  /// **'No evidence ID is available.'**
  String get reasonsNoEvidence;

  /// No description provided for @reasonsLatestRecord.
  ///
  /// In en, this message translates to:
  /// **'Record ID · {id}'**
  String reasonsLatestRecord(String id);

  /// No description provided for @reasonsAlertEvent.
  ///
  /// In en, this message translates to:
  /// **'Event ID · {id}'**
  String reasonsAlertEvent(String id);

  /// No description provided for @reasonsMeasuredAt.
  ///
  /// In en, this message translates to:
  /// **'Measured · {time}'**
  String reasonsMeasuredAt(String time);

  /// No description provided for @reasonsEventAt.
  ///
  /// In en, this message translates to:
  /// **'Occurred · {time}'**
  String reasonsEventAt(String time);

  /// No description provided for @reasonsEarlierRecordIds.
  ///
  /// In en, this message translates to:
  /// **'Earlier record IDs · {ids}'**
  String reasonsEarlierRecordIds(String ids);

  /// No description provided for @reasonsGroundUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Ground receipt is not confirmed.'**
  String get reasonsGroundUnconfirmed;

  /// No description provided for @reasonsQueue.
  ///
  /// In en, this message translates to:
  /// **'Local synchronization queue · {pending} pending · {failed} failed'**
  String reasonsQueue(int pending, int failed);

  /// No description provided for @formPreparingUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The app could not prepare this entry. Your draft has been kept.'**
  String get formPreparingUnavailable;

  /// No description provided for @formMeasuredTime.
  ///
  /// In en, this message translates to:
  /// **'Measurement time (UTC)'**
  String get formMeasuredTime;

  /// No description provided for @formMoodScale.
  ///
  /// In en, this message translates to:
  /// **'0 = very bad, 10 = very good'**
  String get formMoodScale;

  /// No description provided for @formSymptomScale.
  ///
  /// In en, this message translates to:
  /// **'0 = none, 10 = worst'**
  String get formSymptomScale;

  /// No description provided for @crewTitle.
  ///
  /// In en, this message translates to:
  /// **'Crew'**
  String get crewTitle;

  /// No description provided for @crewDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected from Ground'**
  String get crewDisconnected;

  /// No description provided for @crewSyntheticData.
  ///
  /// In en, this message translates to:
  /// **'Both sources contain synthetic data. Crew selection is separate from this device’s diary.'**
  String get crewSyntheticData;

  /// No description provided for @crewFeedSource.
  ///
  /// In en, this message translates to:
  /// **'Simulated Ground feed'**
  String get crewFeedSource;

  /// No description provided for @crewArchiveSource.
  ///
  /// In en, this message translates to:
  /// **'Synthetic simulation archive'**
  String get crewArchiveSource;

  /// No description provided for @crewRefreshFeed.
  ///
  /// In en, this message translates to:
  /// **'Refresh simulated feed'**
  String get crewRefreshFeed;

  /// No description provided for @crewRefreshBusy.
  ///
  /// In en, this message translates to:
  /// **'Refreshing simulated feed…'**
  String get crewRefreshBusy;

  /// No description provided for @crewRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'The simulated refresh failed. Any previously loaded snapshot is still available.'**
  String get crewRefreshFailed;

  /// No description provided for @crewCachedLoading.
  ///
  /// In en, this message translates to:
  /// **'Reading the local snapshot…'**
  String get crewCachedLoading;

  /// No description provided for @crewCachedFailed.
  ///
  /// In en, this message translates to:
  /// **'The local snapshot could not be read.'**
  String get crewCachedFailed;

  /// No description provided for @crewNoSnapshot.
  ///
  /// In en, this message translates to:
  /// **'No simulated snapshot is cached.'**
  String get crewNoSnapshot;

  /// No description provided for @crewNoFeedMembers.
  ///
  /// In en, this message translates to:
  /// **'This simulated snapshot has no crew members.'**
  String get crewNoFeedMembers;

  /// No description provided for @crewFeedReceived.
  ///
  /// In en, this message translates to:
  /// **'Simulated snapshot received {time}'**
  String crewFeedReceived(String time);

  /// No description provided for @crewFeedCounts.
  ///
  /// In en, this message translates to:
  /// **'Latest simulation update: {stored} stored, {skipped} skipped'**
  String crewFeedCounts(int stored, int skipped);

  /// No description provided for @crewArchiveLoading.
  ///
  /// In en, this message translates to:
  /// **'Reading the local simulation archive…'**
  String get crewArchiveLoading;

  /// No description provided for @crewArchiveFailed.
  ///
  /// In en, this message translates to:
  /// **'The local simulation archive could not be read.'**
  String get crewArchiveFailed;

  /// No description provided for @crewArchiveEmpty.
  ///
  /// In en, this message translates to:
  /// **'The simulation archive has no crew members.'**
  String get crewArchiveEmpty;

  /// No description provided for @crewMemberDetails.
  ///
  /// In en, this message translates to:
  /// **'Crew member: {name}'**
  String crewMemberDetails(String name);

  /// No description provided for @crewFeedMemberId.
  ///
  /// In en, this message translates to:
  /// **'Feed ID {id}'**
  String crewFeedMemberId(int id);

  /// No description provided for @crewArchiveMemberId.
  ///
  /// In en, this message translates to:
  /// **'Archive ID {id}'**
  String crewArchiveMemberId(String id);

  /// No description provided for @crewSimLinked.
  ///
  /// In en, this message translates to:
  /// **'Simulated device link: linked'**
  String get crewSimLinked;

  /// No description provided for @crewSimUnlinked.
  ///
  /// In en, this message translates to:
  /// **'Simulated device link: unlinked'**
  String get crewSimUnlinked;

  /// No description provided for @crewSimContextMissing.
  ///
  /// In en, this message translates to:
  /// **'Simulated context: unavailable'**
  String get crewSimContextMissing;

  /// No description provided for @crewSimContextUnassessed.
  ///
  /// In en, this message translates to:
  /// **'Simulated context: not assessed'**
  String get crewSimContextUnassessed;

  /// No description provided for @crewSimContextMedical.
  ///
  /// In en, this message translates to:
  /// **'Simulated context: “Review medical”'**
  String get crewSimContextMedical;

  /// No description provided for @crewSimContextImmediate.
  ///
  /// In en, this message translates to:
  /// **'Simulated context: “Immediate protocol”'**
  String get crewSimContextImmediate;

  /// No description provided for @crewSimContextNote.
  ///
  /// In en, this message translates to:
  /// **'Link and context are scenario fields for demonstration only.'**
  String get crewSimContextNote;

  /// No description provided for @crewTelemetryTitle.
  ///
  /// In en, this message translates to:
  /// **'Local simulated telemetry'**
  String get crewTelemetryTitle;

  /// No description provided for @crewTelemetryScope.
  ///
  /// In en, this message translates to:
  /// **'Showing up to {limit} readings for this crew member.'**
  String crewTelemetryScope(int limit);

  /// No description provided for @crewTelemetryTimeNote.
  ///
  /// In en, this message translates to:
  /// **'Observation times reflect local capture of the simulation. Measurement times are unavailable.'**
  String get crewTelemetryTimeNote;

  /// No description provided for @crewAllIndicators.
  ///
  /// In en, this message translates to:
  /// **'All indicators'**
  String get crewAllIndicators;

  /// No description provided for @crewMetricFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter indicator: {indicator}'**
  String crewMetricFilter(String indicator);

  /// No description provided for @crewMetricHrv.
  ///
  /// In en, this message translates to:
  /// **'Heart rate variability'**
  String get crewMetricHrv;

  /// No description provided for @crewMetricBattery.
  ///
  /// In en, this message translates to:
  /// **'Body battery'**
  String get crewMetricBattery;

  /// No description provided for @crewMetricOxygen.
  ///
  /// In en, this message translates to:
  /// **'Blood oxygen'**
  String get crewMetricOxygen;

  /// No description provided for @crewMetricPressure.
  ///
  /// In en, this message translates to:
  /// **'Blood pressure'**
  String get crewMetricPressure;

  /// No description provided for @crewMetricDistance.
  ///
  /// In en, this message translates to:
  /// **'Distance from Earth'**
  String get crewMetricDistance;

  /// No description provided for @crewReadingValue.
  ///
  /// In en, this message translates to:
  /// **'{value} {unit}'**
  String crewReadingValue(String value, String unit);

  /// No description provided for @crewObserved.
  ///
  /// In en, this message translates to:
  /// **'Observed {time}'**
  String crewObserved(String time);

  /// No description provided for @crewReadingId.
  ///
  /// In en, this message translates to:
  /// **'Reading ID {id}'**
  String crewReadingId(int id);

  /// No description provided for @crewTelemetryLoading.
  ///
  /// In en, this message translates to:
  /// **'Reading local telemetry…'**
  String get crewTelemetryLoading;

  /// No description provided for @crewTelemetryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No simulated readings match this selection.'**
  String get crewTelemetryEmpty;

  /// No description provided for @crewTelemetryFailed.
  ///
  /// In en, this message translates to:
  /// **'Local telemetry could not be read.'**
  String get crewTelemetryFailed;

  /// No description provided for @crewChainTitle.
  ///
  /// In en, this message translates to:
  /// **'Local chain integrity'**
  String get crewChainTitle;

  /// No description provided for @crewChainScope.
  ///
  /// In en, this message translates to:
  /// **'The check covers this crew member’s local series regardless of the indicator filter.'**
  String get crewChainScope;

  /// No description provided for @crewChainLoading.
  ///
  /// In en, this message translates to:
  /// **'Checking the local chain…'**
  String get crewChainLoading;

  /// No description provided for @crewChainFailed.
  ///
  /// In en, this message translates to:
  /// **'The local chain could not be checked.'**
  String get crewChainFailed;

  /// No description provided for @crewChainValid.
  ///
  /// In en, this message translates to:
  /// **'Local chain check passed.'**
  String get crewChainValid;

  /// No description provided for @crewChainInvalid.
  ///
  /// In en, this message translates to:
  /// **'Local chain check found an integrity problem.'**
  String get crewChainInvalid;

  /// No description provided for @crewChainEmpty.
  ///
  /// In en, this message translates to:
  /// **'No telemetry entries were available to check.'**
  String get crewChainEmpty;

  /// No description provided for @crewChainCounts.
  ///
  /// In en, this message translates to:
  /// **'Checked {readings} readings across {series} series.'**
  String crewChainCounts(int readings, int series);

  /// No description provided for @crewChainThrough.
  ///
  /// In en, this message translates to:
  /// **'Checked through reading ID {id}.'**
  String crewChainThrough(int id);

  /// No description provided for @crewChainBad.
  ///
  /// In en, this message translates to:
  /// **'First failed reading ID {id}.'**
  String crewChainBad(int id);

  /// No description provided for @crewChainLimitUnknown.
  ///
  /// In en, this message translates to:
  /// **'The check did not return a final reading ID.'**
  String get crewChainLimitUnknown;

  /// No description provided for @crewImportReview.
  ///
  /// In en, this message translates to:
  /// **'Review DEMO import'**
  String get crewImportReview;

  /// No description provided for @crewImportBusy.
  ///
  /// In en, this message translates to:
  /// **'Preparing the DEMO import…'**
  String get crewImportBusy;

  /// No description provided for @crewImportConfirming.
  ///
  /// In en, this message translates to:
  /// **'Importing into the DEMO diary…'**
  String get crewImportConfirming;

  /// No description provided for @crewImportGateLoading.
  ///
  /// In en, this message translates to:
  /// **'Checking whether the local diary can accept DEMO data…'**
  String get crewImportGateLoading;

  /// No description provided for @crewImportGateFailed.
  ///
  /// In en, this message translates to:
  /// **'The local diary status could not be checked.'**
  String get crewImportGateFailed;

  /// No description provided for @crewImportBlocked.
  ///
  /// In en, this message translates to:
  /// **'The local diary currently blocks DEMO import.'**
  String get crewImportBlocked;

  /// No description provided for @crewImportPreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'The DEMO import preview could not be prepared.'**
  String get crewImportPreviewFailed;

  /// No description provided for @crewImportFailed.
  ///
  /// In en, this message translates to:
  /// **'The DEMO import could not be confirmed. Review the import again to retry.'**
  String get crewImportFailed;

  /// No description provided for @crewImportGateChanged.
  ///
  /// In en, this message translates to:
  /// **'The local diary no longer accepts this preview. Review the import again.'**
  String get crewImportGateChanged;

  /// No description provided for @crewImportPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Import synthetic data into the DEMO diary?'**
  String get crewImportPreviewTitle;

  /// No description provided for @crewImportPreviewMember.
  ///
  /// In en, this message translates to:
  /// **'Crew member: {name}'**
  String crewImportPreviewMember(String name);

  /// No description provided for @crewImportPreviewSource.
  ///
  /// In en, this message translates to:
  /// **'Source: {source}'**
  String crewImportPreviewSource(String source);

  /// No description provided for @crewImportCounts.
  ///
  /// In en, this message translates to:
  /// **'{accepted} eligible, {excluded} excluded'**
  String crewImportCounts(int accepted, int excluded);

  /// No description provided for @crewImportCoverage.
  ///
  /// In en, this message translates to:
  /// **'Coverage: {start} to {end}'**
  String crewImportCoverage(String start, String end);

  /// No description provided for @crewImportReplacement.
  ///
  /// In en, this message translates to:
  /// **'This will replace the current DEMO diary.'**
  String get crewImportReplacement;

  /// No description provided for @crewImportWrite.
  ///
  /// In en, this message translates to:
  /// **'This will create a DEMO diary on this device.'**
  String get crewImportWrite;

  /// No description provided for @crewImportCommit.
  ///
  /// In en, this message translates to:
  /// **'Import DEMO data'**
  String get crewImportCommit;

  /// No description provided for @crewImportReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace DEMO data'**
  String get crewImportReplace;

  /// No description provided for @crewImportCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get crewImportCancel;

  /// No description provided for @crewImportCancelled.
  ///
  /// In en, this message translates to:
  /// **'DEMO import cancelled.'**
  String get crewImportCancelled;

  /// No description provided for @crewImportDone.
  ///
  /// In en, this message translates to:
  /// **'Imported {imported} DEMO readings for {name}. Excluded: {excluded}.'**
  String crewImportDone(int imported, String name, int excluded);

  /// No description provided for @crewImportReceiptSource.
  ///
  /// In en, this message translates to:
  /// **'Imported from {source}'**
  String crewImportReceiptSource(String source);

  /// No description provided for @crewRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get crewRetry;

  /// No description provided for @crewReloadCache.
  ///
  /// In en, this message translates to:
  /// **'Read cached snapshot again'**
  String get crewReloadCache;

  /// No description provided for @crewImportFeedWindow.
  ///
  /// In en, this message translates to:
  /// **'The feed can use up to the 48 most recent observations for each compatible indicator.'**
  String get crewImportFeedWindow;

  /// No description provided for @crewImportFeedTime.
  ///
  /// In en, this message translates to:
  /// **'The import uses the time the simulation was observed locally. Sensor measurement times are unavailable.'**
  String get crewImportFeedTime;

  /// No description provided for @crewImportOutcomeUnknown.
  ///
  /// In en, this message translates to:
  /// **'The import outcome is uncertain. The receipt could not be checked.'**
  String get crewImportOutcomeUnknown;

  /// No description provided for @crewImportNoReceipt.
  ///
  /// In en, this message translates to:
  /// **'No receipt for this import is active in the local DEMO diary.'**
  String get crewImportNoReceipt;

  /// No description provided for @crewImportCheckReceipt.
  ///
  /// In en, this message translates to:
  /// **'Check import receipt'**
  String get crewImportCheckReceipt;

  /// No description provided for @crewImportCheckingReceipt.
  ///
  /// In en, this message translates to:
  /// **'Checking the local import receipt…'**
  String get crewImportCheckingReceipt;

  /// No description provided for @crewImportReceiptUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The latest DEMO import receipt could not be read.'**
  String get crewImportReceiptUnavailable;

  /// No description provided for @crewImportPendingPulse.
  ///
  /// In en, this message translates to:
  /// **'Resolve the pending pulse entry in your diary before importing DEMO data.'**
  String get crewImportPendingPulse;

  /// No description provided for @crewImportPendingAction.
  ///
  /// In en, this message translates to:
  /// **'Resolve the pending diary action before importing DEMO data.'**
  String get crewImportPendingAction;

  /// Label for when the device captured a simulated feed observation.
  ///
  /// In en, this message translates to:
  /// **'Observed'**
  String get recordHistoryObserved;

  /// Status for a simulated feed observation with a capture time in the future.
  ///
  /// In en, this message translates to:
  /// **'Future observation'**
  String get recordHistoryFutureObservation;

  /// Timestamp label when the source of the reading is unavailable.
  ///
  /// In en, this message translates to:
  /// **'Reading time'**
  String get recordReadingTime;

  /// No description provided for @formOriginalObservationTime.
  ///
  /// In en, this message translates to:
  /// **'Original observation time · {time}'**
  String formOriginalObservationTime(String time);

  /// No description provided for @formReplacementMeasurementTime.
  ///
  /// In en, this message translates to:
  /// **'New measurement time (UTC, optional)'**
  String get formReplacementMeasurementTime;

  /// No description provided for @formKeepObservationTime.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to keep the original observation time.'**
  String get formKeepObservationTime;

  /// No description provided for @pulseSourceSimulatedFeedCorrection.
  ///
  /// In en, this message translates to:
  /// **'Correction · simulated feed observation time'**
  String get pulseSourceSimulatedFeedCorrection;

  /// No description provided for @pulseReadingSummary.
  ///
  /// In en, this message translates to:
  /// **'{bpm} bpm · {timestamp}'**
  String pulseReadingSummary(String bpm, String timestamp);

  /// No description provided for @warningFutureReadingTime.
  ///
  /// In en, this message translates to:
  /// **'The reading time is in the future.'**
  String get warningFutureReadingTime;

  /// No description provided for @warningOldReadingTime.
  ///
  /// In en, this message translates to:
  /// **'The reading time is more than seven days old.'**
  String get warningOldReadingTime;

  /// No description provided for @overviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Daily overview'**
  String get overviewTitle;

  /// No description provided for @overviewEarth.
  ///
  /// In en, this message translates to:
  /// **'Earth'**
  String get overviewEarth;

  /// No description provided for @overviewSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get overviewSync;

  /// No description provided for @overviewLocal.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get overviewLocal;

  /// No description provided for @overviewFeeling.
  ///
  /// In en, this message translates to:
  /// **'Feeling'**
  String get overviewFeeling;

  /// No description provided for @overviewType.
  ///
  /// In en, this message translates to:
  /// **'Type a reading'**
  String get overviewType;

  /// No description provided for @overviewNoAudio.
  ///
  /// In en, this message translates to:
  /// **'No audio captured'**
  String get overviewNoAudio;

  /// No description provided for @overviewMicInfo.
  ///
  /// In en, this message translates to:
  /// **'Microphone preview. Voice input is unavailable. No audio is captured.'**
  String get overviewMicInfo;

  /// No description provided for @overviewMicPreview.
  ///
  /// In en, this message translates to:
  /// **'Hold to preview'**
  String get overviewMicPreview;

  /// No description provided for @overviewSampleData.
  ///
  /// In en, this message translates to:
  /// **'Sample data'**
  String get overviewSampleData;

  /// No description provided for @overviewTypeHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a form to enter your reading manually.'**
  String get overviewTypeHint;

  /// No description provided for @vitalTemperatureShort.
  ///
  /// In en, this message translates to:
  /// **'Temp'**
  String get vitalTemperatureShort;

  /// No description provided for @vitalHistoryShort.
  ///
  /// In en, this message translates to:
  /// **'History {count}/{needed}'**
  String vitalHistoryShort(int count, int needed);

  /// No description provided for @vitalReadingsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading readings'**
  String get vitalReadingsLoading;

  /// No description provided for @vitalReadingsFailed.
  ///
  /// In en, this message translates to:
  /// **'Readings failed'**
  String get vitalReadingsFailed;

  /// No description provided for @vitalReadingsPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous reading'**
  String get vitalReadingsPrevious;

  /// No description provided for @vitalEvaluationLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading evaluation'**
  String get vitalEvaluationLoading;

  /// No description provided for @vitalEvaluationFailed.
  ///
  /// In en, this message translates to:
  /// **'Evaluation failed'**
  String get vitalEvaluationFailed;

  /// No description provided for @vitalEvaluationPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous evaluation'**
  String get vitalEvaluationPrevious;

  /// No description provided for @vitalEvaluationUnmatched.
  ///
  /// In en, this message translates to:
  /// **'No evaluation'**
  String get vitalEvaluationUnmatched;

  /// No description provided for @formHelpLocalOnly.
  ///
  /// In en, this message translates to:
  /// **'Pulsys saves this request on this device only. Ground delivery is unavailable.'**
  String get formHelpLocalOnly;

  /// No description provided for @formTimeAndNote.
  ///
  /// In en, this message translates to:
  /// **'Time and note'**
  String get formTimeAndNote;

  /// No description provided for @reasonsSuggestionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Suggested next step unavailable'**
  String get reasonsSuggestionUnavailable;

  /// No description provided for @reasonsLeisureUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Leisure preference unavailable'**
  String get reasonsLeisureUnavailable;

  /// No description provided for @reasonsExerciseUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Mission exercise guidelines unavailable'**
  String get reasonsExerciseUnavailable;

  /// No description provided for @reasonsEvaluatedAt.
  ///
  /// In en, this message translates to:
  /// **'Evaluated {time}'**
  String reasonsEvaluatedAt(String time);

  /// No description provided for @pulseFormHeading.
  ///
  /// In en, this message translates to:
  /// **'Record a reading'**
  String get pulseFormHeading;

  /// No description provided for @vitalContextShort.
  ///
  /// In en, this message translates to:
  /// **'Context'**
  String get vitalContextShort;

  /// No description provided for @pulseSaveDemoCorrectionAction.
  ///
  /// In en, this message translates to:
  /// **'Save DEMO correction'**
  String get pulseSaveDemoCorrectionAction;

  /// No description provided for @pulseDemoDestination.
  ///
  /// In en, this message translates to:
  /// **'Save for {target} (DEMO)'**
  String pulseDemoDestination(String target);

  /// No description provided for @overviewUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get overviewUnavailable;

  /// No description provided for @overviewLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get overviewLoading;

  /// No description provided for @overviewContextPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous context and sync status'**
  String get overviewContextPrevious;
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
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
