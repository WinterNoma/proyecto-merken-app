import '../generated/api.dart' as ffi;
import '../pulsys_api.dart';
import 'rust_values.dart';

ZoneSnapshot zoneSnapshotFromRust(ffi.ZoneSnapshot snapshot) => ZoneSnapshot(
  evaluatedAtUtc: utcFromMilliseconds(snapshot.evaluatedAtMs),
  isDemo: snapshot.isDemo,
  isStoreEmpty: snapshot.isStoreEmpty,
  zones: snapshot.zones.map(_zone).toList(),
  pulse: _evaluation(snapshot.pulse),
);

ZoneState _zone(ffi.ZoneState value) => ZoneState(
  zoneId: _bodyZone(value.zoneId),
  status: _status(value.status),
  symptoms: value.symptoms.map(_symptom).toList(),
);

SymptomEvaluation _symptom(ffi.SymptomEvaluation value) => SymptomEvaluation(
  status: _status(value.status),
  reason: mapOptional(value.reason, _reason),
  evaluatedAtUtc: utcFromMilliseconds(value.evaluatedAtMs),
  ruleId: value.ruleId,
  ruleVersion: value.ruleVersion,
  sourceKind: _sourceKind(value.sourceKind),
  sourceRef: value.sourceRef,
  inputRecordIds: value.inputRecordIds,
  inputEventIds: value.inputEventIds,
);

PulseEvaluation _evaluation(ffi.PulseEvaluation value) => PulseEvaluation(
  status: _status(value.status),
  reason: mapOptional(value.reason, _reason),
  direction: mapOptional(value.direction, _direction),
  persistent: value.persistent,
  escalation: _escalation(value.escalation),
  evaluatedAtUtc: utcFromMilliseconds(value.evaluatedAtMs),
  latestMeasuredAtUtc: mapOptional(
    value.latestMeasuredAtMs,
    utcFromMilliseconds,
  ),
  ruleId: value.ruleId,
  ruleVersion: value.ruleVersion,
  sourceKind: _sourceKind(value.sourceKind),
  sourceRef: value.sourceRef,
  inputRecordIds: value.inputRecordIds,
  historyCount: value.historyCount,
  historyNeeded: value.historyNeeded,
  baselineBpm: mapOptional(value.baselineBpm, Bpm.tryFrom),
);

BodyZone _bodyZone(ffi.BodyZone value) => switch (value) {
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

EvaluationStatus _status(ffi.EvaluationStatus value) => switch (value) {
  ffi.EvaluationStatus.notEvaluated => EvaluationStatus.notEvaluated,
  ffi.EvaluationStatus.stable => EvaluationStatus.stable,
  ffi.EvaluationStatus.change => EvaluationStatus.change,
  ffi.EvaluationStatus.alarm => EvaluationStatus.alarm,
};

NotEvaluatedReason _reason(ffi.NotEvaluatedReason value) => switch (value) {
  ffi.NotEvaluatedReason.noData => NotEvaluatedReason.noData,
  ffi.NotEvaluatedReason.tooFewData => NotEvaluatedReason.tooFewData,
  ffi.NotEvaluatedReason.stale => NotEvaluatedReason.stale,
  ffi.NotEvaluatedReason.notApplicable => NotEvaluatedReason.notApplicable,
};

TrendDirection _direction(ffi.TrendDirection value) => switch (value) {
  ffi.TrendDirection.up => TrendDirection.up,
  ffi.TrendDirection.down => TrendDirection.down,
};

EscalationLevel _escalation(ffi.EscalationLevel value) => switch (value) {
  ffi.EscalationLevel.continueReading => EscalationLevel.continueReading,
  ffi.EscalationLevel.selfCare => EscalationLevel.selfCare,
  ffi.EscalationLevel.flagForGround => EscalationLevel.flagForGround,
  ffi.EscalationLevel.urgent => EscalationLevel.urgent,
};

SourceKind _sourceKind(ffi.SourceKind value) => switch (value) {
  ffi.SourceKind.published => SourceKind.published,
  ffi.SourceKind.approvedProtocol => SourceKind.approvedProtocol,
  ffi.SourceKind.demoHeuristic => SourceKind.demoHeuristic,
};
