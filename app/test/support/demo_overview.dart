import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_journal_api.dart';
import '../fakes/fake_pulsys_api.dart';
import 'overview_fixture.dart';

const _pulseId = 'demo-pulse-3';
const _sampleSource = SourceKind.demoHeuristic;
const _unassessed = EvaluationStatus.notEvaluated;
const _escalation = EscalationLevel.continueReading;

FakePulsysApi demoOverviewApi({
  BloodPressureValue pressure = const BloodPressureValue(
    systolicMmHg: 118,
    diastolicMmHg: 76,
  ),
  HealthEvaluation? alert,
}) {
  final time = overviewClock().subtract(const Duration(minutes: 4));
  return FakePulsysApi(
    clock: overviewClock,
    demoTarget: const DemoTarget(generation: 'synthetic-1'),
    initialOverview: _overview(time, pressure, alert),
    journal: FakeJournalApi(
      clock: overviewClock,
      records: _pressureHistory(time, pressure),
    ),
    initialHistory: _pulseHistory(time),
    initialPulseEvaluation: PulseEvaluation(
      status: _unassessed,
      reason: NotEvaluatedReason.tooFewData,
      persistent: false,
      escalation: _escalation,
      evaluatedAtUtc: overviewClock(),
      latestMeasuredAtUtc: time,
      ruleId: 'fixture.pulse',
      ruleVersion: 'fixture-1',
      sourceKind: _sampleSource,
      inputRecordIds: [_pulseId],
      historyCount: 2,
      historyNeeded: 3,
    ),
    initialZones: [
      for (final zone in BodyZone.values)
        ZoneState(zoneId: zone, status: _unassessed, symptoms: const []),
    ],
  );
}

HealthOverview _overview(
  DateTime time,
  BloodPressureValue pressure,
  HealthEvaluation? alert,
) => HealthOverview(
  evaluatedAtUtc: overviewClock(),
  status: alert?.status ?? _unassessed,
  escalation: alert?.escalation ?? _escalation,
  worst: [?alert?.cause],
  pending: 0,
  failed: 0,
  profile: LocalProfile(
    identity: CrewIdentity(
      displayName: 'Demo crew',
      astronautId: 'demo-crew',
      missionName: 'Simulation',
    ),
    isDemo: true,
    coreVersion: 'fixture-1',
    rulesVersion: 'fixture-1',
  ),
  isDemo: true,
  canLoadDemo: true,
  indicators: [
    _assessment(time, const HeartRateValue(bpm: 72), _pulseId),
    _assessment(time, pressure, 'demo-pressure-3'),
    _assessment(
      time,
      const BodyTemperatureValue(celsius: 36.6),
      'demo-temperature',
    ),
    _assessment(time, const GlucoseValue(mgDl: 94), 'demo-glucose'),
    _assessment(time, const OxygenInBloodValue(percentage: 98), 'demo-oxygen'),
    _assessment(time, const MoodValue(score: 8), 'demo-mood'),
    _assessment(
      time,
      SleepValue(
        hours: 7.5,
        windowStartUtc: time.subtract(const Duration(hours: 8)),
        windowEndUtc: time,
      ),
      'demo-sleep',
    ),
  ],
  context: [
    for (final value in const <RecordValue>[
      NutritionValue(kcal: 1820),
      SpaceRadiationValue(usvH: 12.4),
      DistanceFromEarthValue(km: 418),
    ])
      ContextReading(
        indicator: value.indicator,
        latestValue: value,
        latestMeasuredAtUtc: time,
        inputRecordIds: ['demo-${value.indicator.name}'],
      ),
  ],
  symptoms: const [],
  alerts: [?alert],
);

HealthEvaluation _assessment(DateTime time, RecordValue reading, String id) =>
    HealthEvaluation(
      cause: IndicatorCause(reading.indicator),
      status: _unassessed,
      reason: NotEvaluatedReason.tooFewData,
      persistent: false,
      escalation: _escalation,
      evaluatedAtUtc: overviewClock(),
      latestMeasuredAtUtc: time,
      ruleId: 'fixture.${reading.indicator.name}',
      ruleVersion: 'fixture-1',
      sourceKind: _sampleSource,
      coreVersion: 'fixture-1',
      summary: 'Synthetic display fixture',
      inputRecordIds: [id],
      inputEventIds: const [],
      latestValue: reading,
      historyCount: switch (reading.indicator) {
        Indicator.heartRate || Indicator.bloodPressure => 2,
        _ => 0,
      },
      historyNeeded: 3,
    );

List<PulsePoint> _pulseHistory(DateTime time) => [
  for (final (index, bpm) in const [68.0, 74.0, 72.0].indexed)
    PulsePoint(
      recordId: 'demo-pulse-${index + 1}',
      rootId: 'demo-pulse-${index + 1}',
      bpm: Bpm(bpm),
      source: RecordSource.form,
      measuredAtUtc: time.subtract(Duration(hours: 2 - index)),
      loggedAtUtc: time.subtract(Duration(hours: 2 - index)),
      isDemo: true,
    ),
];

List<RecordPoint> _pressureHistory(DateTime time, BloodPressureValue latest) =>
    [
      for (final (index, reading) in [
        const BloodPressureValue(systolicMmHg: 120, diastolicMmHg: 75),
        const BloodPressureValue(systolicMmHg: 116, diastolicMmHg: 72),
        latest,
      ].indexed)
        RecordPoint(
          recordId: 'demo-pressure-${index + 1}',
          rootId: 'demo-pressure-${index + 1}',
          value: reading,
          source: RecordSource.form,
          measuredAtUtc: time.subtract(Duration(hours: 2 - index)),
          loggedAtUtc: time.subtract(Duration(hours: 2 - index)),
          isDemo: true,
          effective: true,
          futureTimestamp: false,
        ),
    ];
