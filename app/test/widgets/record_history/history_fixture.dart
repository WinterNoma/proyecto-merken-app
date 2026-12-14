import 'package:pulsys/platform/pulsys_api.dart';

final historyNow = DateTime.utc(2026, 12, 10, 12);

RecordPoint historyPoint(
  String id, {
  String? rootId,
  String? replaces,
  String? supersededBy,
  String? note,
  RecordValue value = const MoodValue(score: 5),
  DateTime? measuredAt,
  RecordSource source = RecordSource.form,
  bool effective = true,
  bool future = false,
  bool isDemo = false,
}) => RecordPoint(
  recordId: id,
  rootId: rootId ?? id,
  replaces: replaces,
  supersededBy: supersededBy,
  value: value,
  note: note,
  source: source,
  measuredAtUtc: measuredAt ?? historyNow.subtract(const Duration(minutes: 1)),
  loggedAtUtc: historyNow,
  effective: effective,
  futureTimestamp: future,
  isDemo: isDemo,
);

HealthOverview moodOverview(List<String> records) => HealthOverview(
  evaluatedAtUtc: historyNow,
  status: EvaluationStatus.change,
  escalation: EscalationLevel.continueReading,
  worst: const <EvaluationCause>[],
  pending: 0,
  failed: 0,
  profile: const LocalProfile(
    isDemo: false,
    coreVersion: 'fixture',
    rulesVersion: 'fixture',
  ),
  isDemo: false,
  canLoadDemo: false,
  indicators: <HealthEvaluation>[
    HealthEvaluation(
      cause: const IndicatorCause(Indicator.mood),
      status: EvaluationStatus.change,
      persistent: false,
      escalation: EscalationLevel.continueReading,
      evaluatedAtUtc: historyNow,
      ruleId: 'fixture',
      ruleVersion: 'fixture',
      sourceKind: SourceKind.demoHeuristic,
      coreVersion: 'fixture',
      summary: 'Fixture evaluation',
      inputRecordIds: records,
      inputEventIds: const <String>[],
      historyCount: 2,
      historyNeeded: 2,
    ),
  ],
  context: const <ContextReading>[],
  symptoms: const <HealthEvaluation>[],
  alerts: const <HealthEvaluation>[],
);

List<RecordPoint> versionedPulseHistory() {
  const pulse = HeartRateValue(bpm: 72);
  return <RecordPoint>[
    historyPoint(
      'original',
      effective: false,
      supersededBy: 'winner',
      value: pulse,
    ),
    historyPoint(
      'winner',
      rootId: 'original',
      replaces: 'original',
      isDemo: true,
      value: pulse,
    ),
    historyPoint(
      'future',
      effective: false,
      future: true,
      measuredAt: historyNow.add(const Duration(seconds: 1)),
      value: pulse,
      source: RecordSource.simulatedFeed,
      isDemo: true,
    ),
  ];
}
