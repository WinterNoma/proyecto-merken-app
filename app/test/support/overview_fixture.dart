import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_pulsys_api.dart';

DateTime overviewClock() => DateTime.utc(2026, 11, 18, 12);

PulsePoint overviewPulsePoint(String recordId, double bpm, DateTime instant) =>
    PulsePoint(
      recordId: recordId,
      rootId: recordId,
      bpm: Bpm(bpm),
      source: RecordSource.form,
      measuredAtUtc: instant,
      loggedAtUtc: instant,
      isDemo: false,
    );

FakePulsysApi overviewWithPulseSeries({
  required int count,
  required Duration latency,
}) => FakePulsysApi(
  clock: overviewClock,
  initialHistory: List.generate(
    count,
    (index) => overviewPulsePoint(
      'pulse-$index',
      70,
      overviewClock().subtract(Duration(minutes: index + 1)),
    ),
  ),
  latency: latency,
);

FakePulsysApi overviewApi({
  EvaluationStatus pulseStatus = EvaluationStatus.stable,
  EvaluationStatus zoneStatus = EvaluationStatus.notEvaluated,
  EscalationLevel escalation = EscalationLevel.continueReading,
  bool persistent = false,
  DateTime Function()? clock,
}) {
  final effectiveClock = clock ?? overviewClock;
  final now = effectiveClock();
  return FakePulsysApi(
    clock: effectiveClock,
    initialHistory: <PulsePoint>[
      PulsePoint(
        recordId: 'overview-reading',
        rootId: 'overview-reading',
        bpm: Bpm(72),
        source: RecordSource.form,
        measuredAtUtc: now.subtract(const Duration(minutes: 15)),
        loggedAtUtc: now.subtract(const Duration(minutes: 14)),
        isDemo: false,
      ),
    ],
    initialPulseEvaluation: PulseEvaluation(
      status: pulseStatus,
      persistent: persistent,
      escalation: escalation,
      evaluatedAtUtc: now,
      ruleId: 'fixture.pulse',
      ruleVersion: 'fixture-v1',
      sourceKind: SourceKind.demoHeuristic,
      inputRecordIds: const <String>['overview-reading'],
      historyCount: 1,
      historyNeeded: 1,
    ),
    initialZones: <ZoneState>[
      for (final zone in BodyZone.values)
        ZoneState(
          zoneId: zone,
          status: zone == BodyZone.chest
              ? zoneStatus
              : EvaluationStatus.notEvaluated,
          symptoms: const <SymptomEvaluation>[],
        ),
    ],
  );
}

HealthOverview healthOverview({
  required EvaluationStatus status,
  EscalationLevel escalation = EscalationLevel.continueReading,
  required List<EvaluationCause> worst,
  List<HealthEvaluation> indicators = const <HealthEvaluation>[],
  List<HealthEvaluation> symptoms = const <HealthEvaluation>[],
  List<HealthEvaluation> alerts = const <HealthEvaluation>[],
  List<ContextReading> context = const [],
  int pending = 0,
  int failed = 0,
}) => HealthOverview(
  evaluatedAtUtc: overviewClock(),
  status: status,
  escalation: escalation,
  worst: worst,
  pending: pending,
  failed: failed,
  profile: const LocalProfile(
    isDemo: false,
    coreVersion: 'fixture-core',
    rulesVersion: 'fixture-rules',
  ),
  isDemo: false,
  canLoadDemo: false,
  indicators: indicators,
  context: context,
  symptoms: symptoms,
  alerts: alerts,
);

HealthEvaluation alertEvaluation(EventCause cause, String id) =>
    HealthEvaluation(
      cause: cause,
      status: EvaluationStatus.alarm,
      persistent: false,
      escalation: EscalationLevel.urgent,
      evaluatedAtUtc: overviewClock(),
      eventOccurredAtUtc: overviewClock().subtract(const Duration(minutes: 15)),
      ruleId: 'fixture.event.$id',
      ruleVersion: 'fixture-v2',
      sourceKind: SourceKind.approvedProtocol,
      sourceRef: 'Fixture protocol',
      coreVersion: 'fixture-core',
      summary: 'Event fixture summary',
      inputRecordIds: const <String>[],
      inputEventIds: <String>[id],
      historyCount: 0,
      historyNeeded: 0,
    );
