import '../generated/api/status.dart' as health;
import '../pulsys_api.dart';
import 'catalog_mapper.dart';
import 'reading_mapper.dart';
import 'rust_values.dart';

HealthOverview healthOverviewFromRust(health.HealthOverview value) =>
    HealthOverview(
      evaluatedAtUtc: utcFromMilliseconds(value.evaluatedAtMs),
      met: value.met,
      status: statusFromRust(value.status),
      escalation: escalationFromRust(value.escalation),
      worst: value.worst.map(_cause).toList(),
      pending: value.pending,
      failed: value.failed,
      lastPushAtUtc: mapOptional(value.lastPushAtMs, utcFromMilliseconds),
      lastPullAtUtc: mapOptional(value.lastPullAtMs, utcFromMilliseconds),
      profile: _profile(value.profile),
      isDemo: value.isDemo,
      canLoadDemo: value.canLoadDemo,
      indicators: value.indicators.map(_evaluation).toList(),
      context: value.context.map(_context).toList(),
      symptoms: value.symptoms.map(_evaluation).toList(),
      alerts: value.alerts.map(_evaluation).toList(),
    );

LocalProfile _profile(health.LocalProfile value) => LocalProfile(
  identity: mapOptional(value.identity, _identity),
  isDemo: value.isDemo,
  coreVersion: value.coreVersion,
  rulesVersion: value.rulesVersion,
);

CrewIdentity _identity(health.CrewIdentity value) => CrewIdentity(
  astronautId: value.astronautId,
  displayName: value.displayName,
  missionId: value.missionId,
  missionName: value.missionName,
  missionEpochUtc: mapOptional(value.missionEpochMs, utcFromMilliseconds),
  profileVersion: value.profileVersion,
);

EvaluationCause _cause(health.EvaluationCause value) => switch (value) {
  health.EvaluationCause_Indicator(:final indicator) => IndicatorCause(
    indicatorFromRust(indicator),
  ),
  health.EvaluationCause_Symptom(:final bodyZone) => SymptomCause(
    bodyZoneFromRust(bodyZone),
  ),
  health.EvaluationCause_Event(:final kind) => EventCause(
    eventKindFromRust(kind),
  ),
};

HealthEvaluation _evaluation(health.HealthEvaluation value) => HealthEvaluation(
  cause: _cause(value.cause),
  status: statusFromRust(value.status),
  reason: mapOptional(value.reason, reasonFromRust),
  direction: mapOptional(value.direction, directionFromRust),
  persistent: value.persistent,
  escalation: escalationFromRust(value.escalation),
  evaluatedAtUtc: utcFromMilliseconds(value.evaluatedAtMs),
  latestMeasuredAtUtc: mapOptional(
    value.latestMeasuredAtMs,
    utcFromMilliseconds,
  ),
  eventOccurredAtUtc: mapOptional(value.eventOccurredAtMs, utcFromMilliseconds),
  ruleId: value.ruleId,
  ruleVersion: value.ruleVersion,
  sourceKind: sourceKindFromRust(value.sourceKind),
  sourceRef: value.sourceRef,
  coreVersion: value.coreVersion,
  summary: value.summary,
  inputRecordIds: value.inputRecordIds,
  inputEventIds: value.inputEventIds,
  latestValue: mapOptional(value.latestValue, recordValueFromRust),
  historyCount: value.historyCount,
  historyNeeded: value.historyNeeded,
  baseline: value.baseline,
);

ContextReading _context(health.ContextReading value) => ContextReading(
  indicator: indicatorFromRust(value.indicator),
  latestValue: mapOptional(value.latestValue, recordValueFromRust),
  latestMeasuredAtUtc: mapOptional(
    value.latestMeasuredAtMs,
    utcFromMilliseconds,
  ),
  inputRecordIds: value.inputRecordIds,
);
