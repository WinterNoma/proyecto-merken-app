import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';

String indicatorLabel(AppLocalizations l10n, Indicator value) =>
    switch (value) {
      Indicator.heartRate => l10n.pulseScreenTitle,
      Indicator.bloodPressure => l10n.navPressure,
      Indicator.bodyTemperature => l10n.readingTemperature,
      Indicator.glucose => l10n.navGlucose,
      Indicator.sleep => l10n.navSleep,
      Indicator.mood => l10n.navMood,
      Indicator.oxygenInBlood => l10n.navOxygen,
      Indicator.spaceRadiation => l10n.navRadiation,
      Indicator.distanceFromEarth => l10n.navDistance,
      Indicator.nutrition => l10n.navNutrition,
      Indicator.symptom => l10n.readingSymptom,
    };

String indicatorUnit(AppLocalizations l10n, Indicator value) => switch (value) {
  Indicator.heartRate => l10n.pulseBpmUnit,
  Indicator.bloodPressure => l10n.readingPressureUnit,
  Indicator.bodyTemperature => l10n.readingTempUnit,
  Indicator.glucose => l10n.readingGlucoseUnit,
  Indicator.sleep => l10n.readingSleepUnit,
  Indicator.mood => l10n.readingScoreUnit,
  Indicator.oxygenInBlood => l10n.readingOxygenUnit,
  Indicator.spaceRadiation => l10n.readingRadiationUnit,
  Indicator.distanceFromEarth => l10n.readingDistanceUnit,
  Indicator.nutrition => l10n.readingNutritionUnit,
  Indicator.symptom => l10n.readingScoreUnit,
};

String eventLabel(AppLocalizations l10n, EventKind value) => switch (value) {
  EventKind.needHelp => l10n.eventNeedHelp,
  EventKind.feelingReport => l10n.eventFeelingReport,
  EventKind.syncope => l10n.eventSyncope,
  EventKind.visualFieldLoss => l10n.eventVisualFieldLoss,
  EventKind.suspectedClot => l10n.eventSuspectedClot,
};

String sleepQualityLabel(AppLocalizations l10n, SleepQuality value) =>
    switch (value) {
      SleepQuality.poor => l10n.readingQualityPoor,
      SleepQuality.fair => l10n.readingQualityFair,
      SleepQuality.good => l10n.readingQualityGood,
    };

String assessmentLabel(AppLocalizations l10n, EvaluationStatus value) =>
    switch (value) {
      EvaluationStatus.stable => l10n.statusStable,
      EvaluationStatus.change => l10n.statusChange,
      EvaluationStatus.alarm => l10n.statusAlarm,
      EvaluationStatus.notEvaluated => l10n.statusNotEvaluated,
    };

String escalationLabel(AppLocalizations l10n, EscalationLevel value) =>
    switch (value) {
      EscalationLevel.continueReading => l10n.historyContinueReading,
      EscalationLevel.selfCare => l10n.historySelfCare,
      EscalationLevel.flagForGround => l10n.historyFlagForGround,
      EscalationLevel.urgent => l10n.historyUrgent,
    };

String recordNumber(double value) {
  final text = value.toString();
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

String recordAmount(RecordValue value) => switch (value) {
  HeartRateValue(:final bpm) => recordNumber(bpm),
  BloodPressureValue(:final systolicMmHg, :final diastolicMmHg) =>
    '${recordNumber(systolicMmHg)}/${recordNumber(diastolicMmHg)}',
  BodyTemperatureValue(:final celsius) => recordNumber(celsius),
  GlucoseValue(:final mgDl) => recordNumber(mgDl),
  SleepValue(:final hours) => recordNumber(hours),
  MoodValue(:final score) => score.toString(),
  OxygenInBloodValue(:final percentage) => recordNumber(percentage),
  SpaceRadiationValue(:final usvH) => recordNumber(usvH),
  DistanceFromEarthValue(:final km) => recordNumber(km),
  NutritionValue(:final kcal) => recordNumber(kcal),
  SymptomValue(:final score) => score.toString(),
};

String recordLabel(AppLocalizations l10n, RecordValue value) {
  final unit = indicatorUnit(l10n, value.indicator);
  final gap = switch (value.indicator) {
    Indicator.symptom || Indicator.mood || Indicator.oxygenInBlood => '',
    _ => ' ',
  };
  return '${recordAmount(value)}$gap$unit';
}

String recordTimeLabel(AppLocalizations l10n, RecordSource source) =>
    source.isObservationTime
    ? l10n.recordHistoryObserved
    : l10n.recordHistoryMeasured;

String causeLabel(AppLocalizations l10n, EvaluationCause cause) =>
    switch (cause) {
      IndicatorCause(:final indicator) => indicatorLabel(l10n, indicator),
      EventCause(:final kind) => eventLabel(l10n, kind),
      SymptomCause(:final bodyZone) =>
        '${l10n.readingSymptom} · ${bodyZone.label(l10n)}',
    };

String utcLabel(DateTime value) {
  final utc = value.toUtc();
  final iso = utc.toIso8601String();
  final end = utc.millisecond == 0 && utc.microsecond == 0
      ? 19
      : iso.length - 1;
  return '${iso.substring(0, end).replaceFirst('T', ' ')} UTC';
}
