import 'package:flutter/foundation.dart';

import 'catalog.dart';
import 'record_types.dart';

@immutable
final class CrewIdentity {
  CrewIdentity({
    this.astronautId,
    this.displayName,
    this.missionId,
    this.missionName,
    DateTime? missionEpochUtc,
    this.profileVersion,
  }) : missionEpochUtc = missionEpochUtc?.toUtc();

  final String? astronautId;
  final String? displayName;
  final String? missionId;
  final String? missionName;
  final DateTime? missionEpochUtc;
  final int? profileVersion;
}

@immutable
final class LocalProfile {
  const LocalProfile({
    this.identity,
    required this.isDemo,
    required this.coreVersion,
    required this.rulesVersion,
  });

  final CrewIdentity? identity;
  final bool isDemo;
  final String coreVersion;
  final String rulesVersion;
}

@immutable
sealed class EvaluationCause {
  const EvaluationCause();
}

final class IndicatorCause extends EvaluationCause {
  const IndicatorCause(this.indicator);
  final Indicator indicator;
}

final class SymptomCause extends EvaluationCause {
  const SymptomCause(this.bodyZone);
  final BodyZone bodyZone;
}

final class EventCause extends EvaluationCause {
  const EventCause(this.kind);
  final EventKind kind;
}

@immutable
final class HealthEvaluation {
  HealthEvaluation({
    required this.cause,
    required this.status,
    this.reason,
    this.direction,
    required this.persistent,
    required this.escalation,
    required DateTime evaluatedAtUtc,
    DateTime? latestMeasuredAtUtc,
    DateTime? eventOccurredAtUtc,
    required this.ruleId,
    required this.ruleVersion,
    required this.sourceKind,
    this.sourceRef,
    required this.coreVersion,
    required this.summary,
    required List<String> inputRecordIds,
    required List<String> inputEventIds,
    this.latestValue,
    required this.historyCount,
    required this.historyNeeded,
    this.baseline,
  }) : evaluatedAtUtc = evaluatedAtUtc.toUtc(),
       latestMeasuredAtUtc = latestMeasuredAtUtc?.toUtc(),
       eventOccurredAtUtc = eventOccurredAtUtc?.toUtc(),
       inputRecordIds = List<String>.unmodifiable(inputRecordIds),
       inputEventIds = List<String>.unmodifiable(inputEventIds);

  final EvaluationCause cause;
  final EvaluationStatus status;
  final NotEvaluatedReason? reason;
  final TrendDirection? direction;
  final bool persistent;
  final EscalationLevel escalation;
  final DateTime evaluatedAtUtc;
  final DateTime? latestMeasuredAtUtc;
  final DateTime? eventOccurredAtUtc;
  final String ruleId;
  final String ruleVersion;
  final SourceKind sourceKind;
  final String? sourceRef;
  final String coreVersion;
  final String summary;
  final List<String> inputRecordIds;
  final List<String> inputEventIds;
  final RecordValue? latestValue;
  final int historyCount;
  final int historyNeeded;
  final double? baseline;

  String? get evaluatedRecordId => inputRecordIds.firstOrNull;
}

@immutable
final class ContextReading {
  ContextReading({
    required this.indicator,
    this.latestValue,
    DateTime? latestMeasuredAtUtc,
    required List<String> inputRecordIds,
  }) : latestMeasuredAtUtc = latestMeasuredAtUtc?.toUtc(),
       inputRecordIds = List<String>.unmodifiable(inputRecordIds);

  final Indicator indicator;
  final RecordValue? latestValue;
  final DateTime? latestMeasuredAtUtc;
  final List<String> inputRecordIds;
}

@immutable
final class HealthOverview {
  HealthOverview({
    required DateTime evaluatedAtUtc,
    this.met,
    required this.status,
    required this.escalation,
    required List<EvaluationCause> worst,
    required this.pending,
    required this.failed,
    DateTime? lastPushAtUtc,
    DateTime? lastPullAtUtc,
    required this.profile,
    required this.isDemo,
    required this.canLoadDemo,
    required List<HealthEvaluation> indicators,
    required List<ContextReading> context,
    required List<HealthEvaluation> symptoms,
    required List<HealthEvaluation> alerts,
  }) : evaluatedAtUtc = evaluatedAtUtc.toUtc(),
       worst = List<EvaluationCause>.unmodifiable(worst),
       lastPushAtUtc = lastPushAtUtc?.toUtc(),
       lastPullAtUtc = lastPullAtUtc?.toUtc(),
       indicators = List<HealthEvaluation>.unmodifiable(indicators),
       context = List<ContextReading>.unmodifiable(context),
       symptoms = List<HealthEvaluation>.unmodifiable(symptoms),
       alerts = List<HealthEvaluation>.unmodifiable(alerts);

  final DateTime evaluatedAtUtc;
  final String? met;
  final EvaluationStatus status;
  final EscalationLevel escalation;
  final List<EvaluationCause> worst;
  final int pending;
  final int failed;
  final DateTime? lastPushAtUtc;
  final DateTime? lastPullAtUtc;
  final LocalProfile profile;
  final bool isDemo;
  final bool canLoadDemo;
  final List<HealthEvaluation> indicators;
  final List<ContextReading> context;
  final List<HealthEvaluation> symptoms;
  final List<HealthEvaluation> alerts;

  HealthEvaluation? evaluationFor(Indicator indicator) {
    for (final evaluation in indicators) {
      final cause = evaluation.cause;
      if (cause is IndicatorCause && cause.indicator == indicator) {
        return evaluation;
      }
    }
    return null;
  }

  ContextReading? contextFor(Indicator indicator) =>
      context.where((value) => value.indicator == indicator).firstOrNull;
}
