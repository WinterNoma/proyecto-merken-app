// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Pulsys';

  @override
  String get wordmark => 'PULSYS';

  @override
  String get navHistory => 'History';

  @override
  String get navBody => 'Body';

  @override
  String get navToday => 'Today';

  @override
  String get navRecommendations => 'Recommendations';

  @override
  String get navNeedHelp => 'Need help';

  @override
  String get navLoadingStatus => 'Loading current status…';

  @override
  String get navRetryStatus => 'Status could not be refreshed. Retry';

  @override
  String navPulseStatus(String status) {
    return 'Pulse · $status';
  }

  @override
  String navZoneStatus(String zone, String status) {
    return '$zone · $status';
  }

  @override
  String get navPressure => 'Pressure';

  @override
  String get navOxygen => 'SpO2';

  @override
  String get navMood => 'Mood';

  @override
  String get navTemperature => 'Temperature';

  @override
  String get navGlucose => 'Glucose';

  @override
  String get navSleep => 'Sleep';

  @override
  String get navNutrition => 'Nutrition';

  @override
  String get navRadiation => 'Radiation';

  @override
  String get navDistance => 'Distance';

  @override
  String get navSynchronization => 'Synchronization';

  @override
  String get navContactFlightSurgeons => 'Contact flight surgeons.';

  @override
  String get navGuidanceDisclaimer => 'This is guidance, not a diagnosis.';

  @override
  String get historyRange6Hours => '6 h';

  @override
  String get historyRange24Hours => '24 h';

  @override
  String get historyRange7Days => '7 days';

  @override
  String get historyIndicators => 'Indicators';

  @override
  String historyEscalation(String level) {
    return 'Escalation · $level';
  }

  @override
  String get historyContinueReading => 'Continue reading';

  @override
  String get historySelfCare => 'Self-care';

  @override
  String get historyFlagForGround => 'Flag for Ground';

  @override
  String get historyUrgent => 'Urgent';

  @override
  String get historySyncUnavailable => 'Synchronization · No data';

  @override
  String get navBodyRightMarker => 'R';

  @override
  String get navBodyLeftMarker => 'L';

  @override
  String get navBodyRightLabel => 'Astronaut’s right';

  @override
  String get navBodyLeftLabel => 'Astronaut’s left';

  @override
  String get historyTrendTitle => 'Pulse trend';

  @override
  String get historyDemoNotice => 'Includes demo readings.';

  @override
  String get historyUnavailable => 'Pulse history could not be loaded.';

  @override
  String historySampleSummary(int shown, int total) {
    final intl.NumberFormat shownNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String shownString = shownNumberFormat.format(shown);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Showing $shownString of the latest $totalString readings.';
  }

  @override
  String historyPlotRange(String minimum, String maximum) {
    return 'Scale $minimum–$maximum bpm';
  }

  @override
  String get historyTimeAxis => 'Time (UTC)';

  @override
  String get historyReadings => 'Readings';

  @override
  String get historyMeasuredColumn => 'Measured (UTC)';

  @override
  String get historyPulseColumn => 'Pulse';

  @override
  String historyMeasuredLabel(String time) {
    return 'Measured $time UTC';
  }

  @override
  String historyPulseLabel(String bpm) {
    return 'Pulse $bpm beats per minute';
  }

  @override
  String get pulseScreenTitle => 'Pulse';

  @override
  String get pulseSectionSubtitle =>
      'Record a heart rate reading in bpm. Saved on this device.';

  @override
  String get pulseBpmLabel => 'Pulse (bpm)';

  @override
  String get pulseBpmHint => 'e.g. 72';

  @override
  String get pulseBpmUnit => 'bpm';

  @override
  String get pulseTimeLabel => 'Measurement time (UTC, optional)';

  @override
  String get pulseTimeHint => 'YYYY-MM-DD HH:MM';

  @override
  String get pulseTimeHelper => 'Leave blank to use the current UTC time.';

  @override
  String get pulseNoteLabel => 'Note (optional)';

  @override
  String get pulseNoteHint => 'Add context such as rest or post-exercise.';

  @override
  String get pulseSaveAction => 'Save reading';

  @override
  String get pulseNewReadingAction => 'New reading';

  @override
  String get pulseSavingAction => 'Saving…';

  @override
  String get pulseSaveRealDataAction => 'Save real data';

  @override
  String get pulseSavedLocallyHeading => 'Saved locally';

  @override
  String pulseSavedReceipt(String bpm, String measuredAtUtc) {
    return '$bpm bpm · Measured $measuredAtUtc';
  }

  @override
  String get pulseSyncPending =>
      'Synchronization pending. Ground receipt is not confirmed.';

  @override
  String get pulseSyncLocalOnly => 'Saved on this device only.';

  @override
  String get pulseHistoryHeading => 'Recorded pulse history';

  @override
  String get pulseHistoryLoading => 'Loading pulse history…';

  @override
  String get pulseHistoryUnavailable => 'History unavailable. Try again.';

  @override
  String get pulseHistoryRetry => 'Retry';

  @override
  String get pulseHistoryEmptyTitle => 'No data';

  @override
  String get pulseHistoryEmptyBody => 'No pulse readings recorded yet.';

  @override
  String get pulseCorrectedLabel => 'Corrected';

  @override
  String get pulseDemoTag => 'DEMO';

  @override
  String get pulseSourceForm => 'Form';

  @override
  String get pulseSourceText => 'Text';

  @override
  String get pulseSourceVoice => 'Voice';

  @override
  String get pulseSourceEarth => 'Ground';

  @override
  String get pulseSourceGarmin => 'Garmin';

  @override
  String get pulseSourceSimulatedFeed => 'Simulated feed · observation time';

  @override
  String get pulseSourceSimulationArchive => 'Simulation archive';

  @override
  String get pulseStatusHeading => 'Current pulse status';

  @override
  String get statusStable => 'Stable';

  @override
  String get statusChange => 'Change detected';

  @override
  String get statusAlarm => 'Alarm';

  @override
  String get statusNotEvaluated => 'Not evaluated';

  @override
  String get statusNoData => 'No data';

  @override
  String get statusStale => 'Stale reading';

  @override
  String statusInsufficientHistory(int count, int needed) {
    return 'Insufficient history ($count/$needed)';
  }

  @override
  String get statusContextOnly => 'Context only';

  @override
  String get statusPersistent => 'Persistent';

  @override
  String zonesSummaryLabel(int count) {
    return 'Body zones evaluated: $count';
  }

  @override
  String get confirmDialogTitle => 'Confirm pulse reading?';

  @override
  String get confirmDialogDemoTitle => 'Demo data will be removed';

  @override
  String get confirmDialogDemoBody =>
      'Saving real data will remove the demo data.';

  @override
  String get confirmDialogWarningsIntro =>
      'Review these warnings before saving:';

  @override
  String get confirmDialogLocalNote =>
      'This reading will be saved locally on this device.';

  @override
  String get confirmDialogCancel => 'Cancel';

  @override
  String get confirmDialogConfirm => 'Confirm and save';

  @override
  String get warningUnusualValue =>
      'This pulse value is outside the typical range.';

  @override
  String get warningFutureTimestamp => 'The measurement time is in the future.';

  @override
  String get warningOldMeasurement =>
      'The measurement time is more than seven days old.';

  @override
  String warningFallback(String code) {
    return 'Review this reading before saving ($code).';
  }

  @override
  String get errorBpmRequired => 'Enter a pulse in bpm.';

  @override
  String get errorBpmInvalid => 'Enter a positive number in bpm.';

  @override
  String get errorTimeInvalid => 'Enter a valid UTC time (YYYY-MM-DD HH:MM).';

  @override
  String get errorNoteTooLong => 'Note must contain at most 2,000 characters.';

  @override
  String get errorIdempotencyConflict =>
      'This submission conflicts with a previously saved reading. Edit a field and try again.';

  @override
  String get errorActionExpired =>
      'The target profile changed before saving. Review and try again.';

  @override
  String get errorLocalServiceUnavailable =>
      'The local service could not be reached. This action was not confirmed.';

  @override
  String get errorStorageBusy =>
      'The local store is busy. Try again; your entry has been kept.';

  @override
  String get errorNotFoundReplaces =>
      'The original reading to correct was not found.';

  @override
  String get errorGenericSave =>
      'The reading could not be saved. Your entry has been kept.';

  @override
  String get semanticsBpmField => 'Pulse reading in beats per minute';

  @override
  String get semanticsTimeField => 'Optional measurement time in UTC';

  @override
  String get semanticsNoteField => 'Optional note for the pulse reading';

  @override
  String get semanticsSaveButton => 'Save pulse reading';

  @override
  String get startupStorageError => 'Pulsys could not open local storage.';

  @override
  String get pulseStatusLastAvailable => 'Last available pulse status';

  @override
  String get pulseStatusUnavailable => 'Pulse status could not be refreshed.';

  @override
  String get pulseStatusRetry => 'Retry pulse status';

  @override
  String get pulseHistoryLastAvailable => 'Last available pulse history';

  @override
  String get pulseRecoveryNewerVersion =>
      'A pending reading requires a newer app version. It has been kept on this device.';

  @override
  String get pulseRecoveryUnavailable =>
      'A pending reading could not be recovered. It has been kept on this device.';

  @override
  String get pulseRecoveryRetry => 'Retry recovery';

  @override
  String get pulseCorrectionHeading => 'Correcting a previous reading';

  @override
  String get pulseCorrectAction => 'Correct reading';

  @override
  String pulseDestinationLabel(String target) {
    return 'Save for $target';
  }

  @override
  String get pulseLocalProfile => 'Local profile';

  @override
  String get bodyLegendTitle => 'Zone status';

  @override
  String get bodyTitle => 'Body zones';

  @override
  String get bodyFront => 'Front view';

  @override
  String get bodyList => 'Zone list';

  @override
  String get bodyShowList => 'Show zone list';

  @override
  String get bodyShowFigure => 'Show body figure';

  @override
  String get bodyDemo => 'DEMO';

  @override
  String get bodyLoading => 'Loading body zones…';

  @override
  String get bodyLoadError => 'Body zones could not be loaded.';

  @override
  String get bodyRetry => 'Try again';

  @override
  String get bodyClose => 'Close';

  @override
  String get bodyStable => 'Stable';

  @override
  String get bodyChange => 'Change';

  @override
  String get bodyAlarm => 'Alarm';

  @override
  String get bodyNotEvaluated => 'Not evaluated';

  @override
  String get bodyStatusUnavailable => 'Status unavailable';

  @override
  String get bodySnapshotTime => 'Snapshot time (UTC)';

  @override
  String get bodyEvaluation => 'Symptom evaluation';

  @override
  String get bodyReason => 'Reason';

  @override
  String get bodyNoData => 'No data';

  @override
  String get bodyStale => 'Stale reading';

  @override
  String get bodyTooFewData => 'Insufficient history';

  @override
  String get bodyNotApplicable => 'Context only';

  @override
  String get bodyMissing => 'Not provided';

  @override
  String get bodyEvaluationTime => 'Evaluation time (UTC)';

  @override
  String get bodySourceKind => 'Source type';

  @override
  String get bodySourceRef => 'Source reference';

  @override
  String get bodyPublished => 'Published source';

  @override
  String get bodyApprovedProtocol => 'Approved protocol';

  @override
  String get bodyDemoHeuristic => 'Demo rule, not medical advice.';

  @override
  String get bodyRuleId => 'Rule ID';

  @override
  String get bodyRuleVersion => 'Rule version';

  @override
  String get bodyNoEvidence =>
      'No symptom evaluation was provided for this zone.';

  @override
  String get bodyHead => 'Head';

  @override
  String get bodyNeck => 'Neck';

  @override
  String get bodyChest => 'Chest';

  @override
  String get bodyAbdomen => 'Abdomen';

  @override
  String get bodyRightArm => 'Right arm';

  @override
  String get bodyLeftArm => 'Left arm';

  @override
  String get bodyRightHand => 'Right hand';

  @override
  String get bodyLeftHand => 'Left hand';

  @override
  String get bodyRightLeg => 'Right leg';

  @override
  String get bodyLeftLeg => 'Left leg';

  @override
  String get bodyRightFoot => 'Right foot';

  @override
  String get bodyLeftFoot => 'Left foot';

  @override
  String get bodyBack => 'Back';

  @override
  String get bodyOther => 'Other';

  @override
  String get navEvaluation => 'Evaluation';

  @override
  String get navReadings => 'Readings';

  @override
  String navPreviousResult(String result, String time) {
    return '$result could not be refreshed. Previous data from $time.';
  }

  @override
  String navResultFailed(String result) {
    return '$result could not be loaded.';
  }

  @override
  String navResultLoading(String result) {
    return '$result is loading.';
  }

  @override
  String get navEvaluationNotForReading =>
      'Evaluation unavailable for this reading.';

  @override
  String get navReason => 'Reason and evaluation';

  @override
  String get navSources => 'Sources';

  @override
  String get navMeasurements => 'Measurements used';

  @override
  String navEvidenceRecords(String ids) {
    return 'Evaluation record IDs: $ids';
  }

  @override
  String get historyPersistentAlert => 'Persistent pulse change';

  @override
  String historyRangeEmpty(String range) {
    return 'No pulse readings in the selected range ($range).';
  }

  @override
  String navEvaluatedRecord(String id) {
    return 'Evaluated record: $id';
  }

  @override
  String navEvidenceEvents(String ids) {
    return 'Evaluation event IDs: $ids';
  }

  @override
  String get navLatestPulse => 'Latest pulse reading';

  @override
  String get readingSymptom => 'Symptom';

  @override
  String get readingTemperature => 'Body temperature';

  @override
  String get readingScoreUnit => '/10';

  @override
  String get readingPressureUnit => 'mmHg';

  @override
  String get readingTempUnit => '°C';

  @override
  String get readingGlucoseUnit => 'mg/dL';

  @override
  String get readingSleepUnit => 'h';

  @override
  String get readingOxygenUnit => '%';

  @override
  String get readingRadiationUnit => 'µSv/h';

  @override
  String get readingDistanceUnit => 'km';

  @override
  String get readingNutritionUnit => 'kcal';

  @override
  String get readingQualityPoor => 'Poor';

  @override
  String get readingQualityFair => 'Fair';

  @override
  String get readingQualityGood => 'Good';

  @override
  String get eventNeedHelp => 'Help request';

  @override
  String get eventFeelingReport => 'How I feel';

  @override
  String get eventSyncope => 'Fainting';

  @override
  String get eventVisualFieldLoss => 'Visual field loss';

  @override
  String get eventSuspectedClot => 'Suspected clot';

  @override
  String get entryLog => 'Log a reading';

  @override
  String get formOpenPulse => 'Open Pulse';

  @override
  String get formRecoveryRejected =>
      'The local store rejected the earlier entry.';

  @override
  String get pulseRecoveryRejected =>
      'The local store rejected the earlier pulse reading. No reading was added.';

  @override
  String get reasonsAbove => 'Above the rule reference';

  @override
  String get reasonsBelow => 'Below the rule reference';

  @override
  String get reasonsBaseline => 'Personal reference';

  @override
  String get historyOpenDemo => 'Explore DEMO scenarios';

  @override
  String get entryType => 'Type';

  @override
  String get entryVoiceUnavailable => 'Voice unavailable';

  @override
  String get entryPick => 'Choose a reading';

  @override
  String get entryRecordDetail => 'Reading history';

  @override
  String get entryHelpDescription => 'Record an urgent event on this device.';

  @override
  String get entryPendingReview =>
      'Review the previous entry before saving another reading.';

  @override
  String get entryNoLink => 'Offline';

  @override
  String get entryAccess => 'Profile and reports';

  @override
  String entryLastUpdate(String time) {
    return 'Updated $time';
  }

  @override
  String entryCount(int count) {
    return '$count pending';
  }

  @override
  String entryFailed(int count) {
    return '$count failed';
  }

  @override
  String get entryReadings => 'Measurements';

  @override
  String get entrySaved => 'Saved on this device';

  @override
  String get entryNoAssessment => 'No assessment';

  @override
  String get entryDeviceData => 'On this device';

  @override
  String get entryRecordSymptom => 'Log a symptom';

  @override
  String get entryFeedback => 'Log how you feel';

  @override
  String get entryBodyLabel => 'Body map';

  @override
  String entryAlertCount(int count) {
    return 'View event alerts ($count)';
  }

  @override
  String formRecordTitle(String indicator) {
    return 'Record $indicator';
  }

  @override
  String formCorrectionTitle(String indicator) {
    return 'Correct $indicator';
  }

  @override
  String get formEventMessage => 'Message (optional)';

  @override
  String get formEventTime => 'Event time (UTC)';

  @override
  String get formReviewEvent => 'Review event';

  @override
  String get formReviewRecord => 'Review reading';

  @override
  String get formReviewPrior => 'Review an earlier entry';

  @override
  String get formPriorReceipt => 'Receipt for an earlier entry';

  @override
  String get formPriorDraftKept =>
      'Continue to this form after resolving the earlier entry.';

  @override
  String get formContinueToForm => 'Continue to form';

  @override
  String get formDone => 'Done';

  @override
  String get formCheckPending => 'Checking for a pending entry…';

  @override
  String get formPendingPulse =>
      'A pulse reading is pending. Open Pulse to resolve it before saving another entry.';

  @override
  String get formRecoveryBlocked =>
      'The app could not check for a pending entry. Retry recovery.';

  @override
  String get formRecoveryNewer =>
      'A pending entry needs a newer app version. It is still on this device.';

  @override
  String get formUnresolvedSave =>
      'The save result is unknown. Retry to check the same entry.';

  @override
  String get formUnresolvedDiscard =>
      'The discard result is unknown. Retry to resolve the pending review.';

  @override
  String get formRetrySave => 'Retry save';

  @override
  String get formRetryDiscard => 'Retry discard';

  @override
  String get formDiscardPending => 'Discard pending entry';

  @override
  String get formBackToEditing => 'Back to editing';

  @override
  String get formDiscardTitle => 'Discard this draft?';

  @override
  String get formDiscardBody => 'Your unsaved edits will be lost.';

  @override
  String get formKeepEditing => 'Keep editing';

  @override
  String get formDiscardDraft => 'Discard draft';

  @override
  String get formDestinationChanged =>
      'The destination changed. Review it before saving again.';

  @override
  String formInvalidField(String field) {
    return 'Check $field. The local store rejected this value.';
  }

  @override
  String get formRejected =>
      'The local store rejected this entry. Check the values and try again.';

  @override
  String get formConflictingKey =>
      'The local store could not match this submission to its entry. Your draft has been kept.';

  @override
  String get formInvalidCorrection =>
      'The original reading is unavailable for correction.';

  @override
  String get formSystolic => 'Systolic';

  @override
  String get formDiastolic => 'Diastolic';

  @override
  String formValueWithUnit(String value, String unit) {
    return '$value ($unit)';
  }

  @override
  String get formMoodScore => 'Mood score';

  @override
  String get formSymptomScore => 'Severity';

  @override
  String get formZoneRequired => 'Body zone';

  @override
  String get formZoneOptional => 'Body zone (optional)';

  @override
  String get formNoSelection => 'Not specified';

  @override
  String get formZoneError => 'Select a body zone.';

  @override
  String get formSleepStart => 'Went to bed (UTC)';

  @override
  String get formSleepEnd => 'Woke up (UTC)';

  @override
  String get formSleepQuality => 'Sleep quality (optional)';

  @override
  String get formSymptomDescription => 'Description (optional)';

  @override
  String get formDecimalRequired => 'Enter a number.';

  @override
  String get formScoreRequired => 'Enter a whole number from 0 to 10.';

  @override
  String get formTimeRequired => 'Enter a valid UTC time.';

  @override
  String get formTimeFormat => 'YYYY-MM-DD HH:MM, with optional seconds';

  @override
  String get formDemoDestination => 'DEMO data on this device';

  @override
  String get formReviewLocal => 'This entry will be saved on this device.';

  @override
  String formReceiptTime(String time) {
    return 'Entry time $time';
  }

  @override
  String formReceiptId(String id) {
    return 'Local receipt ID $id';
  }

  @override
  String get formWarningUnusual => 'This value is outside the usual range.';

  @override
  String get recordHistoryTitle => 'Record history';

  @override
  String get recordHistoryAdd => 'Add reading';

  @override
  String get recordHistoryAllTime => 'All time';

  @override
  String get recordHistoryShowSuperseded => 'Include superseded versions';

  @override
  String get recordHistoryZone => 'Body zone';

  @override
  String get recordHistoryAllZones => 'All zones';

  @override
  String get recordHistoryLoading => 'Loading records…';

  @override
  String get recordHistoryUnavailable => 'Records could not be loaded.';

  @override
  String get recordHistoryEmpty => 'No records match these filters.';

  @override
  String recordHistoryLimit(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'The table is limited to the latest $countString records for these filters.';
  }

  @override
  String get recordHistoryTrend => 'Trend';

  @override
  String get recordHistoryTrendChooseZone =>
      'Choose a body zone to view its trend.';

  @override
  String get recordHistoryTrendEmpty =>
      'No effective measurements are available for the trend.';

  @override
  String recordHistoryTrendSample(int shown, int total) {
    final intl.NumberFormat shownNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String shownString = shownNumberFormat.format(shown);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Plotting $shownString of $totalString effective readings.';
  }

  @override
  String recordHistoryScale(String minimum, String maximum, String unit) {
    return '$minimum–$maximum $unit';
  }

  @override
  String get recordHistoryPlotDescription =>
      'Trend chart. Exact readings and times are in the table below.';

  @override
  String get recordHistorySystolic => 'Systolic';

  @override
  String get recordHistoryDiastolic => 'Diastolic';

  @override
  String get recordHistoryMeasured => 'Measured';

  @override
  String get recordHistoryRecorded => 'Recorded';

  @override
  String get recordHistoryReading => 'Reading';

  @override
  String get recordHistoryDetails => 'Record details';

  @override
  String get recordHistoryViewDetails => 'View details';

  @override
  String get recordHistoryEffective => 'Effective';

  @override
  String get recordHistorySuperseded => 'Superseded';

  @override
  String get recordHistoryNonEffective => 'Non-effective';

  @override
  String get recordHistoryFuture => 'Future measurement';

  @override
  String get recordHistoryVersions => 'Other versions';

  @override
  String get recordHistoryVersionEmpty => 'No other versions were found.';

  @override
  String recordHistoryVersionsLimit(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Versions are drawn from the latest $countString records in this series.';
  }

  @override
  String get recordHistoryVersionsUnavailable =>
      'Record versions could not be loaded.';

  @override
  String get recordHistoryRecordId => 'Record ID';

  @override
  String get recordHistoryRootId => 'Root ID';

  @override
  String get recordHistoryReplaces => 'Replaces';

  @override
  String get recordHistorySupersededBy => 'Superseded by';

  @override
  String get recordHistorySource => 'Source';

  @override
  String get recordHistoryNote => 'Note';

  @override
  String get recordHistoryEvaluation => 'Evaluation';

  @override
  String get recordHistoryEvaluationUnavailable =>
      'Evaluation could not be loaded.';

  @override
  String get recordHistorySleepStart => 'Sleep started';

  @override
  String get recordHistorySleepEnd => 'Sleep ended';

  @override
  String get recordHistorySleepQuality => 'Sleep quality';

  @override
  String get recordHistoryDescription => 'Description';

  @override
  String get profileTitle => 'Profile';

  @override
  String get profileLoading => 'Loading local profile…';

  @override
  String get profileUnavailable => 'The local profile could not be loaded.';

  @override
  String get profileNoIdentity => 'No crew identity is saved on this device.';

  @override
  String get profileAstronautId => 'Crew member ID';

  @override
  String get profileMission => 'Mission';

  @override
  String get profileMissionId => 'Mission ID';

  @override
  String get profileMissionEpoch => 'Mission start';

  @override
  String get profileIdentityVersion => 'Profile version';

  @override
  String get profileOrigin => 'Origin';

  @override
  String get profileOriginLocal => 'Local profile';

  @override
  String get profileDemoNotice => 'Simulated records. Not uploaded to ground.';

  @override
  String get profileCoreVersion => 'Core version';

  @override
  String get profileRulesVersion => 'Rules version';

  @override
  String get profileScenarios => 'DEMO scenarios';

  @override
  String get profileRoutine => 'Routine';

  @override
  String get profilePersistentChange => 'Persistent change';

  @override
  String get profileAlarmEvent => 'Alarm event';

  @override
  String get profileDemoUnavailable =>
      'DEMO scenarios are unavailable while real data is stored on this device.';

  @override
  String get profileReplaceTitle => 'Replace the current DEMO scenario?';

  @override
  String get profileReplaceBody =>
      'The current simulated profile, records and events will be replaced on this device.';

  @override
  String get profileReplaceAction => 'Replace DEMO';

  @override
  String get profileClearTitle => 'Remove the current DEMO data?';

  @override
  String get profileClearBody =>
      'This removes the simulated profile, records and events from this device.';

  @override
  String get profileClearAction => 'Remove DEMO data';

  @override
  String get profileDemoWorking => 'Updating DEMO data…';

  @override
  String get profileDemoLoaded => 'DEMO scenario loaded.';

  @override
  String get profileDemoRemoved => 'DEMO data removed.';

  @override
  String get profileDemoLoadFailed => 'The DEMO scenario could not be loaded.';

  @override
  String get profileDemoClearFailed => 'DEMO data could not be removed.';

  @override
  String get profileOpenCrew => 'Other crew members';

  @override
  String profileRow(String label, String value) {
    return '$label: $value';
  }

  @override
  String get profileReportTitle => 'Report';

  @override
  String get profileReportPreview => 'Current state preview';

  @override
  String get profileReportLoading => 'Loading the report preview…';

  @override
  String get profileReportUnavailable =>
      'The report preview could not be loaded.';

  @override
  String get profileReportReading => 'Latest recorded value';

  @override
  String get profileReportReadingAt => 'Measured';

  @override
  String get profileReportEvaluationAt => 'Evaluated';

  @override
  String get profileReportOccurredAt => 'Occurred';

  @override
  String get profileReportState => 'Overall assessment';

  @override
  String get profileReportEscalation => 'Escalation';

  @override
  String get profileReportWorst => 'Main findings';

  @override
  String get profileReportSnapshot => 'Snapshot time';

  @override
  String get profileReportAlerts => 'Alerts';

  @override
  String get profileReportNoAlerts =>
      'No alerts were returned for this snapshot.';

  @override
  String get profileReportEvaluations => 'Evaluations and readings';

  @override
  String get profileReportNoEvaluations =>
      'No evaluations were returned for this snapshot.';

  @override
  String get profileReportContext => 'Context readings';

  @override
  String get profileReportNoContext =>
      'No context readings were returned for this snapshot.';

  @override
  String get profileReportSynchronization => 'Synchronization';

  @override
  String profileReportQueue(int pending, int failed) {
    return 'Pending: $pending · Failed: $failed';
  }

  @override
  String get profileReportLastPush => 'Last push';

  @override
  String get profileReportLastPull => 'Last pull';

  @override
  String get profileReportTelemetry => 'Include telemetry';

  @override
  String get profileReportExportBody =>
      'Save a complete JSON report on this device.';

  @override
  String get profileReportExport => 'Export JSON';

  @override
  String get profileReportExporting => 'Exporting…';

  @override
  String get profileReportExportFailed =>
      'The JSON report could not be exported.';

  @override
  String get profileReportTelemetryTooLarge =>
      'Telemetry exceeds the export limit. Export again without telemetry.';

  @override
  String get profileReportExported => 'JSON report saved on this device.';

  @override
  String get reportSaveCopy => 'Save a copy…';

  @override
  String get reportSavingCopy => 'Saving a copy…';

  @override
  String get reportCopyWarning =>
      'This file contains health data. Choose a private folder on this device.';

  @override
  String get reportCopyWarningIos =>
      'This file contains health data. Save a copy in Files under On My iPhone or iPad, Pulsys, Reports.';

  @override
  String get reportCopySavedIos =>
      'Copy saved in the Pulsys Reports folder on this device.';

  @override
  String get reportSaveCopyIos => 'Save to Files on this device';

  @override
  String get reportCopySaved => 'Copy saved.';

  @override
  String get reportCopyCancelled =>
      'Copy cancelled. The original is still available.';

  @override
  String get reportCopyFailed =>
      'Copy not confirmed. Check the destination before trying again.';

  @override
  String get profileReportExportedAt => 'Generated';

  @override
  String profileReportExportSize(int bytes) {
    return 'File size: $bytes bytes';
  }

  @override
  String profileReportExportCounts(
    int records,
    int events,
    int evaluations,
    int telemetry,
  ) {
    return 'Records: $records · Events: $events · Evaluations: $evaluations · Telemetry: $telemetry';
  }

  @override
  String get profileEventsTitle => 'Event history';

  @override
  String get profileEventsLoading => 'Loading events…';

  @override
  String get profileEventsUnavailable => 'Events could not be loaded.';

  @override
  String get profileEventsPrevious =>
      'Events could not be refreshed. Showing the previous list.';

  @override
  String profileEventsLimit(int limit) {
    return 'Showing up to $limit of the most recent events.';
  }

  @override
  String get profileEventsUrgent => 'Urgent events';

  @override
  String get profileEventsNormal => 'Other events';

  @override
  String get profileEventsNoUrgent => 'No urgent events in this list.';

  @override
  String get profileEventsNoNormal => 'No other events in this list.';

  @override
  String get profileEventsAdd => 'Record how you feel';

  @override
  String get profileEventsGroundUnknown => 'Ground receipt is not confirmed.';

  @override
  String get profileEventsStatePending => 'Synchronization pending';

  @override
  String get profileEventsStateFailed => 'Synchronization failed';

  @override
  String get profileEventsStateUnknown => 'Synchronization status unavailable';

  @override
  String get profileEventsLoggedAt => 'Saved';

  @override
  String get profileEventsIdentifier => 'Event ID';

  @override
  String get profileEventsZone => 'Body zone';

  @override
  String get profileEventsCertainty => 'Certainty';

  @override
  String get profileEventsSymptom => 'Reported symptom';

  @override
  String get profileEventsSuspicion => 'Suspicion';

  @override
  String reasonsOverallStatus(String status) {
    return 'Overall evaluation · $status';
  }

  @override
  String get reasonsNoPrincipal =>
      'No primary reason is available for this evaluation.';

  @override
  String get reasonsAlerts => 'Active event alerts';

  @override
  String get reasonsAnomalies => 'Measurement changes and alarms';

  @override
  String get reasonsZones => 'Zone evaluations';

  @override
  String get reasonsIncomplete => 'Incomplete measurement evaluations';

  @override
  String get reasonsEvidence => 'Evidence and sources';

  @override
  String get reasonsNoEvidence => 'No evidence ID is available.';

  @override
  String reasonsLatestRecord(String id) {
    return 'Record ID · $id';
  }

  @override
  String reasonsAlertEvent(String id) {
    return 'Event ID · $id';
  }

  @override
  String reasonsMeasuredAt(String time) {
    return 'Measured · $time';
  }

  @override
  String reasonsEventAt(String time) {
    return 'Occurred · $time';
  }

  @override
  String reasonsEarlierRecordIds(String ids) {
    return 'Earlier record IDs · $ids';
  }

  @override
  String get reasonsGroundUnconfirmed => 'Ground receipt is not confirmed.';

  @override
  String reasonsQueue(int pending, int failed) {
    return 'Local synchronization queue · $pending pending · $failed failed';
  }

  @override
  String get formPreparingUnavailable =>
      'The app could not prepare this entry. Your draft has been kept.';

  @override
  String get formMeasuredTime => 'Measurement time (UTC)';

  @override
  String get formMoodScale => '0 = very bad, 10 = very good';

  @override
  String get formSymptomScale => '0 = none, 10 = worst';

  @override
  String get crewTitle => 'Crew';

  @override
  String get crewDisconnected => 'Disconnected from Ground';

  @override
  String get crewSyntheticData =>
      'Both sources contain synthetic data. Crew selection is separate from this device’s diary.';

  @override
  String get crewFeedSource => 'Simulated Ground feed';

  @override
  String get crewArchiveSource => 'Synthetic simulation archive';

  @override
  String get crewRefreshFeed => 'Refresh simulated feed';

  @override
  String get crewRefreshBusy => 'Refreshing simulated feed…';

  @override
  String get crewRefreshFailed =>
      'The simulated refresh failed. Any previously loaded snapshot is still available.';

  @override
  String get crewCachedLoading => 'Reading the local snapshot…';

  @override
  String get crewCachedFailed => 'The local snapshot could not be read.';

  @override
  String get crewNoSnapshot => 'No simulated snapshot is cached.';

  @override
  String get crewNoFeedMembers =>
      'This simulated snapshot has no crew members.';

  @override
  String crewFeedReceived(String time) {
    return 'Simulated snapshot received $time';
  }

  @override
  String crewFeedCounts(int stored, int skipped) {
    return 'Latest simulation update: $stored stored, $skipped skipped';
  }

  @override
  String get crewArchiveLoading => 'Reading the local simulation archive…';

  @override
  String get crewArchiveFailed =>
      'The local simulation archive could not be read.';

  @override
  String get crewArchiveEmpty => 'The simulation archive has no crew members.';

  @override
  String crewMemberDetails(String name) {
    return 'Crew member: $name';
  }

  @override
  String crewFeedMemberId(int id) {
    return 'Feed ID $id';
  }

  @override
  String crewArchiveMemberId(String id) {
    return 'Archive ID $id';
  }

  @override
  String get crewSimLinked => 'Simulated device link: linked';

  @override
  String get crewSimUnlinked => 'Simulated device link: unlinked';

  @override
  String get crewSimContextMissing => 'Simulated context: unavailable';

  @override
  String get crewSimContextUnassessed => 'Simulated context: not assessed';

  @override
  String get crewSimContextMedical => 'Simulated context: “Review medical”';

  @override
  String get crewSimContextImmediate =>
      'Simulated context: “Immediate protocol”';

  @override
  String get crewSimContextNote =>
      'Link and context are scenario fields for demonstration only.';

  @override
  String get crewTelemetryTitle => 'Local simulated telemetry';

  @override
  String crewTelemetryScope(int limit) {
    return 'Showing up to $limit readings for this crew member.';
  }

  @override
  String get crewTelemetryTimeNote =>
      'Observation times reflect local capture of the simulation. Measurement times are unavailable.';

  @override
  String get crewAllIndicators => 'All indicators';

  @override
  String crewMetricFilter(String indicator) {
    return 'Filter indicator: $indicator';
  }

  @override
  String get crewMetricHrv => 'Heart rate variability';

  @override
  String get crewMetricBattery => 'Body battery';

  @override
  String get crewMetricOxygen => 'Blood oxygen';

  @override
  String get crewMetricPressure => 'Blood pressure';

  @override
  String get crewMetricDistance => 'Distance from Earth';

  @override
  String crewReadingValue(String value, String unit) {
    return '$value $unit';
  }

  @override
  String crewObserved(String time) {
    return 'Observed $time';
  }

  @override
  String crewReadingId(int id) {
    return 'Reading ID $id';
  }

  @override
  String get crewTelemetryLoading => 'Reading local telemetry…';

  @override
  String get crewTelemetryEmpty =>
      'No simulated readings match this selection.';

  @override
  String get crewTelemetryFailed => 'Local telemetry could not be read.';

  @override
  String get crewChainTitle => 'Local chain integrity';

  @override
  String get crewChainScope =>
      'The check covers this crew member’s local series regardless of the indicator filter.';

  @override
  String get crewChainLoading => 'Checking the local chain…';

  @override
  String get crewChainFailed => 'The local chain could not be checked.';

  @override
  String get crewChainValid => 'Local chain check passed.';

  @override
  String get crewChainInvalid =>
      'Local chain check found an integrity problem.';

  @override
  String get crewChainEmpty => 'No telemetry entries were available to check.';

  @override
  String crewChainCounts(int readings, int series) {
    return 'Checked $readings readings across $series series.';
  }

  @override
  String crewChainThrough(int id) {
    return 'Checked through reading ID $id.';
  }

  @override
  String crewChainBad(int id) {
    return 'First failed reading ID $id.';
  }

  @override
  String get crewChainLimitUnknown =>
      'The check did not return a final reading ID.';

  @override
  String get crewImportReview => 'Review DEMO import';

  @override
  String get crewImportBusy => 'Preparing the DEMO import…';

  @override
  String get crewImportConfirming => 'Importing into the DEMO diary…';

  @override
  String get crewImportGateLoading =>
      'Checking whether the local diary can accept DEMO data…';

  @override
  String get crewImportGateFailed =>
      'The local diary status could not be checked.';

  @override
  String get crewImportBlocked =>
      'The local diary currently blocks DEMO import.';

  @override
  String get crewImportPreviewFailed =>
      'The DEMO import preview could not be prepared.';

  @override
  String get crewImportFailed =>
      'The DEMO import could not be confirmed. Review the import again to retry.';

  @override
  String get crewImportGateChanged =>
      'The local diary no longer accepts this preview. Review the import again.';

  @override
  String get crewImportPreviewTitle =>
      'Import synthetic data into the DEMO diary?';

  @override
  String crewImportPreviewMember(String name) {
    return 'Crew member: $name';
  }

  @override
  String crewImportPreviewSource(String source) {
    return 'Source: $source';
  }

  @override
  String crewImportCounts(int accepted, int excluded) {
    return '$accepted eligible, $excluded excluded';
  }

  @override
  String crewImportCoverage(String start, String end) {
    return 'Coverage: $start to $end';
  }

  @override
  String get crewImportReplacement =>
      'This will replace the current DEMO diary.';

  @override
  String get crewImportWrite => 'This will create a DEMO diary on this device.';

  @override
  String get crewImportCommit => 'Import DEMO data';

  @override
  String get crewImportReplace => 'Replace DEMO data';

  @override
  String get crewImportCancel => 'Cancel';

  @override
  String get crewImportCancelled => 'DEMO import cancelled.';

  @override
  String crewImportDone(int imported, String name, int excluded) {
    return 'Imported $imported DEMO readings for $name. Excluded: $excluded.';
  }

  @override
  String crewImportReceiptSource(String source) {
    return 'Imported from $source';
  }

  @override
  String get crewRetry => 'Try again';

  @override
  String get crewReloadCache => 'Read cached snapshot again';

  @override
  String get crewImportFeedWindow =>
      'The feed can use up to the 48 most recent observations for each compatible indicator.';

  @override
  String get crewImportFeedTime =>
      'The import uses the time the simulation was observed locally. Sensor measurement times are unavailable.';

  @override
  String get crewImportOutcomeUnknown =>
      'The import outcome is uncertain. The receipt could not be checked.';

  @override
  String get crewImportNoReceipt =>
      'No receipt for this import is active in the local DEMO diary.';

  @override
  String get crewImportCheckReceipt => 'Check import receipt';

  @override
  String get crewImportCheckingReceipt => 'Checking the local import receipt…';

  @override
  String get crewImportReceiptUnavailable =>
      'The latest DEMO import receipt could not be read.';

  @override
  String get crewImportPendingPulse =>
      'Resolve the pending pulse entry in your diary before importing DEMO data.';

  @override
  String get crewImportPendingAction =>
      'Resolve the pending diary action before importing DEMO data.';

  @override
  String get recordHistoryObserved => 'Observed';

  @override
  String get recordHistoryFutureObservation => 'Future observation';

  @override
  String get recordReadingTime => 'Reading time';

  @override
  String formOriginalObservationTime(String time) {
    return 'Original observation time · $time';
  }

  @override
  String get formReplacementMeasurementTime =>
      'New measurement time (UTC, optional)';

  @override
  String get formKeepObservationTime =>
      'Leave blank to keep the original observation time.';

  @override
  String get pulseSourceSimulatedFeedCorrection =>
      'Correction · simulated feed observation time';

  @override
  String pulseReadingSummary(String bpm, String timestamp) {
    return '$bpm bpm · $timestamp';
  }

  @override
  String get warningFutureReadingTime => 'The reading time is in the future.';

  @override
  String get warningOldReadingTime =>
      'The reading time is more than seven days old.';

  @override
  String get overviewTitle => 'Daily overview';

  @override
  String get overviewEarth => 'Earth';

  @override
  String get overviewSync => 'Sync';

  @override
  String get overviewLocal => 'Profile';

  @override
  String get overviewFeeling => 'Feeling';

  @override
  String get overviewType => 'Type a reading';

  @override
  String get overviewNoAudio => 'No audio captured';

  @override
  String get overviewMicInfo =>
      'Microphone preview. Voice input is unavailable. No audio is captured.';

  @override
  String get overviewMicPreview => 'Hold to preview';

  @override
  String get overviewSampleData => 'Sample data';

  @override
  String get overviewTypeHint =>
      'Choose a form to enter your reading manually.';

  @override
  String get vitalTemperatureShort => 'Temp';

  @override
  String vitalHistoryShort(int count, int needed) {
    return 'History $count/$needed';
  }

  @override
  String get vitalReadingsLoading => 'Loading readings';

  @override
  String get vitalReadingsFailed => 'Readings failed';

  @override
  String get vitalReadingsPrevious => 'Previous reading';

  @override
  String get vitalEvaluationLoading => 'Loading evaluation';

  @override
  String get vitalEvaluationFailed => 'Evaluation failed';

  @override
  String get vitalEvaluationPrevious => 'Previous evaluation';

  @override
  String get vitalEvaluationUnmatched => 'No evaluation';

  @override
  String get formHelpLocalOnly =>
      'Pulsys saves this request on this device only. Ground delivery is unavailable.';

  @override
  String get formTimeAndNote => 'Time and note';

  @override
  String get reasonsSuggestionUnavailable => 'Suggested next step unavailable';

  @override
  String get reasonsLeisureUnavailable => 'Leisure preference unavailable';

  @override
  String get reasonsExerciseUnavailable =>
      'Mission exercise guidelines unavailable';

  @override
  String reasonsEvaluatedAt(String time) {
    return 'Evaluated $time';
  }

  @override
  String get pulseFormHeading => 'Record a reading';

  @override
  String get vitalContextShort => 'Context';

  @override
  String get pulseSaveDemoCorrectionAction => 'Save DEMO correction';

  @override
  String pulseDemoDestination(String target) {
    return 'Save for $target (DEMO)';
  }

  @override
  String get overviewUnavailable => 'Unavailable';

  @override
  String get overviewLoading => 'Loading…';

  @override
  String get overviewContextPrevious => 'Previous context and sync status';
}
