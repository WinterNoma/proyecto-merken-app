import 'package:flutter/foundation.dart';

import 'pulse_types.dart';

enum EvaluationStatus { notEvaluated, stable, change, alarm }

enum NotEvaluatedReason { noData, tooFewData, stale, notApplicable }

enum TrendDirection { up, down }

enum EscalationLevel { continueReading, selfCare, flagForGround, urgent }

enum SourceKind { published, approvedProtocol, demoHeuristic }

enum BodyZone {
  head,
  neck,
  chest,
  abdomen,
  back,
  leftArm,
  rightArm,
  leftHand,
  rightHand,
  leftLeg,
  rightLeg,
  leftFoot,
  rightFoot,
  other,
}

@immutable
final class SymptomEvaluation {
  SymptomEvaluation({
    required this.status,
    this.reason,
    required DateTime evaluatedAtUtc,
    required this.ruleId,
    required this.ruleVersion,
    required this.sourceKind,
    this.sourceRef,
    required List<String> inputRecordIds,
    required List<String> inputEventIds,
  }) : evaluatedAtUtc = evaluatedAtUtc.toUtc(),
       inputRecordIds = List<String>.unmodifiable(inputRecordIds),
       inputEventIds = List<String>.unmodifiable(inputEventIds);

  final EvaluationStatus status;
  final NotEvaluatedReason? reason;
  final DateTime evaluatedAtUtc;
  final String ruleId;
  final String ruleVersion;
  final SourceKind sourceKind;
  final String? sourceRef;
  final List<String> inputRecordIds;
  final List<String> inputEventIds;
}

@immutable
final class ZoneState {
  ZoneState({
    required this.zoneId,
    required this.status,
    required List<SymptomEvaluation> symptoms,
  }) : symptoms = List<SymptomEvaluation>.unmodifiable(symptoms);

  final BodyZone zoneId;
  final EvaluationStatus status;
  final List<SymptomEvaluation> symptoms;
}

@immutable
final class PulseEvaluation {
  PulseEvaluation({
    required this.status,
    this.reason,
    this.direction,
    required this.persistent,
    required this.escalation,
    required DateTime evaluatedAtUtc,
    DateTime? latestMeasuredAtUtc,
    required this.ruleId,
    required this.ruleVersion,
    required this.sourceKind,
    this.sourceRef,
    required List<String> inputRecordIds,
    required this.historyCount,
    required this.historyNeeded,
    this.baselineBpm,
  }) : evaluatedAtUtc = evaluatedAtUtc.toUtc(),
       latestMeasuredAtUtc = latestMeasuredAtUtc?.toUtc(),
       inputRecordIds = List<String>.unmodifiable(inputRecordIds);

  final EvaluationStatus status;
  final NotEvaluatedReason? reason;
  final TrendDirection? direction;
  final bool persistent;
  final EscalationLevel escalation;
  final DateTime evaluatedAtUtc;
  final DateTime? latestMeasuredAtUtc;
  final String ruleId;
  final String ruleVersion;
  final SourceKind sourceKind;
  final String? sourceRef;
  final List<String> inputRecordIds;
  final int historyCount;
  final int historyNeeded;
  final Bpm? baselineBpm;

  // Rust orders the evaluated record before the antecedents in this evidence.
  String? get evaluatedRecordId => inputRecordIds.firstOrNull;
}

@immutable
final class ZoneSnapshot {
  ZoneSnapshot({
    required DateTime evaluatedAtUtc,
    required this.isDemo,
    required this.isStoreEmpty,
    required List<ZoneState> zones,
    required this.pulse,
  }) : evaluatedAtUtc = evaluatedAtUtc.toUtc(),
       zones = List<ZoneState>.unmodifiable(zones);

  final DateTime evaluatedAtUtc;
  final bool isDemo;
  final bool isStoreEmpty;
  final List<ZoneState> zones;
  final PulseEvaluation pulse;
}
