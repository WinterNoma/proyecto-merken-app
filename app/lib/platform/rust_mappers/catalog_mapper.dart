import '../generated/api.dart' as ffi;
import '../generated/api/journal.dart' as wire;
import '../pulsys_api.dart';

BodyZone bodyZoneFromRust(ffi.BodyZone value) => switch (value) {
  ffi.BodyZone.head => BodyZone.head,
  ffi.BodyZone.neck => BodyZone.neck,
  ffi.BodyZone.chest => BodyZone.chest,
  ffi.BodyZone.abdomen => BodyZone.abdomen,
  ffi.BodyZone.back => BodyZone.back,
  ffi.BodyZone.leftArm => BodyZone.leftArm,
  ffi.BodyZone.rightArm => BodyZone.rightArm,
  ffi.BodyZone.leftHand => BodyZone.leftHand,
  ffi.BodyZone.rightHand => BodyZone.rightHand,
  ffi.BodyZone.leftLeg => BodyZone.leftLeg,
  ffi.BodyZone.rightLeg => BodyZone.rightLeg,
  ffi.BodyZone.leftFoot => BodyZone.leftFoot,
  ffi.BodyZone.rightFoot => BodyZone.rightFoot,
  ffi.BodyZone.other => BodyZone.other,
};

EvaluationStatus statusFromRust(ffi.EvaluationStatus value) => switch (value) {
  ffi.EvaluationStatus.notEvaluated => EvaluationStatus.notEvaluated,
  ffi.EvaluationStatus.stable => EvaluationStatus.stable,
  ffi.EvaluationStatus.change => EvaluationStatus.change,
  ffi.EvaluationStatus.alarm => EvaluationStatus.alarm,
};

NotEvaluatedReason reasonFromRust(ffi.NotEvaluatedReason value) =>
    switch (value) {
      ffi.NotEvaluatedReason.noData => NotEvaluatedReason.noData,
      ffi.NotEvaluatedReason.tooFewData => NotEvaluatedReason.tooFewData,
      ffi.NotEvaluatedReason.stale => NotEvaluatedReason.stale,
      ffi.NotEvaluatedReason.notApplicable => NotEvaluatedReason.notApplicable,
    };

TrendDirection directionFromRust(ffi.TrendDirection value) => switch (value) {
  ffi.TrendDirection.up => TrendDirection.up,
  ffi.TrendDirection.down => TrendDirection.down,
};

EscalationLevel escalationFromRust(ffi.EscalationLevel value) =>
    switch (value) {
      ffi.EscalationLevel.continueReading => EscalationLevel.continueReading,
      ffi.EscalationLevel.selfCare => EscalationLevel.selfCare,
      ffi.EscalationLevel.flagForGround => EscalationLevel.flagForGround,
      ffi.EscalationLevel.urgent => EscalationLevel.urgent,
    };

SourceKind sourceKindFromRust(ffi.SourceKind value) => switch (value) {
  ffi.SourceKind.published => SourceKind.published,
  ffi.SourceKind.approvedProtocol => SourceKind.approvedProtocol,
  ffi.SourceKind.demoHeuristic => SourceKind.demoHeuristic,
};

ffi.BodyZone bodyZoneToRust(BodyZone value) => switch (value) {
  BodyZone.head => ffi.BodyZone.head,
  BodyZone.neck => ffi.BodyZone.neck,
  BodyZone.chest => ffi.BodyZone.chest,
  BodyZone.abdomen => ffi.BodyZone.abdomen,
  BodyZone.back => ffi.BodyZone.back,
  BodyZone.leftArm => ffi.BodyZone.leftArm,
  BodyZone.rightArm => ffi.BodyZone.rightArm,
  BodyZone.leftHand => ffi.BodyZone.leftHand,
  BodyZone.rightHand => ffi.BodyZone.rightHand,
  BodyZone.leftLeg => ffi.BodyZone.leftLeg,
  BodyZone.rightLeg => ffi.BodyZone.rightLeg,
  BodyZone.leftFoot => ffi.BodyZone.leftFoot,
  BodyZone.rightFoot => ffi.BodyZone.rightFoot,
  BodyZone.other => ffi.BodyZone.other,
};

wire.Indicator indicatorToRust(Indicator value) => switch (value) {
  Indicator.heartRate => wire.Indicator.heartRate,
  Indicator.bloodPressure => wire.Indicator.bloodPressure,
  Indicator.bodyTemperature => wire.Indicator.bodyTemperature,
  Indicator.glucose => wire.Indicator.glucose,
  Indicator.sleep => wire.Indicator.sleep,
  Indicator.mood => wire.Indicator.mood,
  Indicator.oxygenInBlood => wire.Indicator.oxygenInBlood,
  Indicator.spaceRadiation => wire.Indicator.spaceRadiation,
  Indicator.distanceFromEarth => wire.Indicator.distanceFromEarth,
  Indicator.nutrition => wire.Indicator.nutrition,
  Indicator.symptom => wire.Indicator.symptom,
};

Indicator indicatorFromRust(wire.Indicator value) => switch (value) {
  wire.Indicator.heartRate => Indicator.heartRate,
  wire.Indicator.bloodPressure => Indicator.bloodPressure,
  wire.Indicator.bodyTemperature => Indicator.bodyTemperature,
  wire.Indicator.glucose => Indicator.glucose,
  wire.Indicator.sleep => Indicator.sleep,
  wire.Indicator.mood => Indicator.mood,
  wire.Indicator.oxygenInBlood => Indicator.oxygenInBlood,
  wire.Indicator.spaceRadiation => Indicator.spaceRadiation,
  wire.Indicator.distanceFromEarth => Indicator.distanceFromEarth,
  wire.Indicator.nutrition => Indicator.nutrition,
  wire.Indicator.symptom => Indicator.symptom,
};

wire.SleepQuality sleepQualityToRust(SleepQuality value) => switch (value) {
  SleepQuality.poor => wire.SleepQuality.poor,
  SleepQuality.fair => wire.SleepQuality.fair,
  SleepQuality.good => wire.SleepQuality.good,
};

SleepQuality sleepQualityFromRust(wire.SleepQuality value) => switch (value) {
  wire.SleepQuality.poor => SleepQuality.poor,
  wire.SleepQuality.fair => SleepQuality.fair,
  wire.SleepQuality.good => SleepQuality.good,
};

wire.EventKind eventKindToRust(EventKind value) => switch (value) {
  EventKind.needHelp => wire.EventKind.needHelp,
  EventKind.syncope => wire.EventKind.syncope,
  EventKind.visualFieldLoss => wire.EventKind.visualFieldLoss,
  EventKind.suspectedClot => wire.EventKind.suspectedClot,
  EventKind.feelingReport => wire.EventKind.feelingReport,
};

EventKind eventKindFromRust(wire.EventKind value) => switch (value) {
  wire.EventKind.needHelp => EventKind.needHelp,
  wire.EventKind.syncope => EventKind.syncope,
  wire.EventKind.visualFieldLoss => EventKind.visualFieldLoss,
  wire.EventKind.suspectedClot => EventKind.suspectedClot,
  wire.EventKind.feelingReport => EventKind.feelingReport,
};

Certainty certaintyFromRust(wire.Certainty value) => switch (value) {
  wire.Certainty.symptom => Certainty.symptom,
  wire.Certainty.suspicion => Certainty.suspicion,
};

EventPriority eventPriorityFromRust(wire.EventPriority value) =>
    switch (value) {
      wire.EventPriority.urgent => EventPriority.urgent,
      wire.EventPriority.normal => EventPriority.normal,
    };

EventState eventStateFromRust(wire.EventState value) => switch (value) {
  wire.EventState.localOnly => EventState.localOnly,
  wire.EventState.pending => EventState.pending,
  wire.EventState.failed => EventState.failed,
  wire.EventState.unknown => EventState.unknown,
};

wire.DemoScenario scenarioToRust(DemoScenario value) => switch (value) {
  DemoScenario.routine => wire.DemoScenario.routine,
  DemoScenario.persistentChange => wire.DemoScenario.persistentChange,
  DemoScenario.alarmEvent => wire.DemoScenario.alarmEvent,
};
