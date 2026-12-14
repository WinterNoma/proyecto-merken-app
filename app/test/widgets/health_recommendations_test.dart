import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/design/theme.dart';
import 'package:pulsys/features/assistant/recommendations_screen.dart';
import 'package:pulsys/features/overview/overview_controller.dart';
import 'package:pulsys/l10n/generated/app_localizations.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_pulsys_api.dart';
import '../support/demo_overview.dart';
import '../support/overview_fixture.dart';

final _now = DateTime.utc(2026, 11, 18, 12);
final _measured = _now.subtract(const Duration(minutes: 15));
const _statusError = ApiError(
  code: ApiErrorCodes.storageError,
  message: 'Fixture status cannot be loaded.',
);

void main() {
  testWidgets('uses core reason order and only the first ID for latest pulse', (
    tester,
  ) async {
    const temperature = IndicatorCause(Indicator.bodyTemperature);
    const pulse = IndicatorCause(Indicator.heartRate);
    final api = FakePulsysApi(
      initialHistory: <PulsePoint>[
        _latestPulse(source: RecordSource.simulatedFeed),
      ],
      initialOverview: healthOverview(
        status: EvaluationStatus.change,
        escalation: EscalationLevel.flagForGround,
        worst: <EvaluationCause>[temperature, pulse],
        indicators: <HealthEvaluation>[
          _evaluation(
            pulse,
            source: 'Pulse fixture source',
            recordIds: <String>['evaluated-pulse', 'latest-pulse'],
            value: const HeartRateValue(bpm: 111),
            escalation: EscalationLevel.flagForGround,
          ),
          _evaluation(
            temperature,
            source: 'Temperature fixture source',
            recordIds: <String>['evaluated-temperature'],
            value: const BodyTemperatureValue(celsius: 37),
            escalation: EscalationLevel.selfCare,
            persistent: true,
          ),
        ],
      ),
    );
    final controller = _controller(api);
    await controller.load();
    await _mount(tester, controller);

    _expectTemperatureReason();
    final sources = _section('sources');
    expect(_contains(sources, 'Temperature fixture source'), findsNothing);
    await _open(tester, sources);
    expect(_contains(sources, 'Temperature fixture source'), findsOneWidget);
    expect(_contains(sources, 'Pulse fixture source'), findsNothing);
    expect(_contains(sources, 'evaluated-temperature'), findsOneWidget);

    final latest = _section('latest-pulse');
    expect(_contains(latest, 'latest-pulse'), findsOneWidget);
    expect(_contains(latest, '79 bpm'), findsOneWidget);
    expect(
      _contains(latest, 'Observed 2026-11-18 11:45:00 UTC'),
      findsOneWidget,
    );
    expect(_contains(latest, 'Measured'), findsNothing);
    expect(
      _contains(latest, 'Evaluation unavailable for this reading.'),
      findsOneWidget,
    );

    final pulseRow = _section('indicator-heartRate');
    await _open(tester, pulseRow);
    _expectPulseEvidence(pulseRow);

    api.setOverview(_matchingPulseOverview(pulse));
    await controller.load();
    await tester.pumpAndSettle();
    expect(
      _contains(latest, 'Evaluation unavailable for this reading.'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'keeps same-kind events by ID and preserves them on refresh error',
    (tester) async {
      const help = EventCause(EventKind.needHelp);
      final api = FakePulsysApi(
        initialOverview: healthOverview(
          status: EvaluationStatus.alarm,
          escalation: EscalationLevel.urgent,
          worst: <EvaluationCause>[help],
          alerts: <HealthEvaluation>[
            alertEvaluation(help, 'first-help'),
            alertEvaluation(help, 'second-help'),
          ],
          pending: 1,
          failed: 2,
        ),
      );
      final controller = _controller(api);
      var helpOpened = 0;
      await controller.load();
      await _mount(tester, controller, onNeedHelp: () => helpOpened++);

      final first = _section('event-first-help');
      final second = _section('event-second-help');
      final reason = _section('reason');
      expect(_contains(reason, 'Event ID · first-help'), findsOneWidget);
      expect(_contains(reason, 'Event fixture summary'), findsOneWidget);
      const receipt = 'Ground receipt is not confirmed.';
      expect(_contains(first, receipt), findsOneWidget);
      expect(_contains(second, receipt), findsOneWidget);
      expect(_contains(first, 'second-help'), findsNothing);
      expect(_contains(second, 'first-help'), findsNothing);
      expect(find.textContaining('1 pending · 2 failed'), findsOneWidget);
      expect(find.text('Contact flight surgeons.'), findsNothing);
      expect(
        find.text('Record an urgent event on this device.'),
        findsOneWidget,
      );
      expect(_contains(second, 'fixture.event.second-help'), findsNothing);

      await _open(tester, _section('action'));
      expect(helpOpened, 1);
      await _open(tester, second);
      expect(_contains(second, 'fixture.event.second-help'), findsOneWidget);
      expect(_contains(second, 'fixture-v2'), findsOneWidget);
      expect(_contains(second, 'fixture.event.first-help'), findsNothing);
      expect(_contains(second, 'Occurred'), findsOneWidget);

      api.enqueueZoneStatusError(_statusError);
      await controller.load();
      await tester.pumpAndSettle();
      expect(find.textContaining('Previous data from'), findsOneWidget);
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      expect(_section('action'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('incomplete DEMO series disclose only the selected evidence', (
    tester,
  ) async {
    final controller = _controller(demoOverviewApi());
    await controller.load();
    await _mount(tester, controller);
    final group = _section('incomplete');
    final pulse = _section('indicator-heartRate');
    final pressure = _section('indicator-bloodPressure');
    expect(_contains(_section('reason'), 'DEMO'), findsOneWidget);
    expect(
      _contains(_section('latest-pulse'), 'Insufficient history (2/3)'),
      findsOneWidget,
    );
    expect(pulse, findsNothing);
    final toggle = find
        .descendant(of: group, matching: find.byType(TextButton))
        .first;
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
    expect(
      tester.getSemantics(toggle),
      isSemantics(hasExpandedState: true, isExpanded: false),
    );
    await _open(tester, group);
    expect(
      tester.getSemantics(toggle),
      isSemantics(isButton: true, isExpanded: true),
    );
    expect(_contains(pulse, 'Insufficient history (2/3)'), findsOneWidget);
    expect(_contains(group, 'fixture.'), findsNothing);
    await _open(tester, pressure);
    for (final detail in [
      '118/76 mmHg',
      'Rule ID: fixture.bloodPressure',
      'Core version: fixture-1',
      'Evaluated record: demo-pressure-3',
    ]) {
      expect(_contains(pressure, detail), findsOneWidget);
    }
    expect(_contains(pulse, 'Evaluated record:'), findsNothing);
    expect(_contains(group, 'demo-pulse-3'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('isolates each zone source and evidence from the other zone', (
    tester,
  ) async {
    const head = SymptomCause(BodyZone.head);
    const chest = SymptomCause(BodyZone.chest);
    final api = FakePulsysApi(
      initialOverview: healthOverview(
        status: EvaluationStatus.change,
        worst: <EvaluationCause>[chest, head],
        symptoms: <HealthEvaluation>[
          _evaluation(
            head,
            source: 'Head reference',
            recordIds: <String>['head-record'],
            eventIds: <String>['head-event'],
          ),
          _evaluation(
            chest,
            source: 'Chest reference',
            recordIds: <String>['chest-record'],
            eventIds: <String>['chest-event'],
          ),
        ],
      ),
    );
    final controller = _controller(api);
    await controller.load();
    await _mount(tester, controller);
    expect(_contains(_section('principal-reason'), 'Chest'), findsOneWidget);

    final headRow = _section('zone-head');
    final chestRow = _section('zone-chest');
    await _open(tester, headRow);
    await _open(tester, chestRow);
    for (final (row, own, other) in <(Finder, String, String)>[
      (headRow, 'head', 'chest'),
      (chestRow, 'chest', 'head'),
    ]) {
      expect(_contains(row, 'Evaluated record: $own-record'), findsOneWidget);
      expect(
        _contains(row, 'Evaluation event IDs: $own-event'),
        findsOneWidget,
      );
      expect(_contains(row, '$other-record'), findsNothing);
      expect(_contains(row, '$other-event'), findsNothing);
    }
    expect(_contains(headRow, 'Head reference'), findsOneWidget);
    expect(_contains(chestRow, 'Chest reference'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('distinguishes loading, failed load, and verified missing data', (
    tester,
  ) async {
    const oxygen = IndicatorCause(Indicator.oxygenInBlood);
    final api = FakePulsysApi(
      initialOverview: healthOverview(
        status: EvaluationStatus.notEvaluated,
        worst: <EvaluationCause>[oxygen],
        indicators: <HealthEvaluation>[
          _evaluation(
            oxygen,
            status: EvaluationStatus.notEvaluated,
            reason: NotEvaluatedReason.noData,
          ),
        ],
      ),
    )..enqueueZoneStatusError(_statusError);
    final controller = _controller(api);
    await _mount(tester, controller);
    expect(find.text('Evaluation is loading.'), findsOneWidget);

    await controller.load();
    await tester.pumpAndSettle();
    expect(find.text('Evaluation could not be loaded.'), findsOneWidget);
    expect(_section('principal-reason'), findsNothing);

    await controller.load();
    await tester.pumpAndSettle();
    expect(_contains(_section('principal-reason'), 'No data'), findsOneWidget);
    expect(
      find.textContaining('Overall evaluation · Not evaluated'),
      findsOneWidget,
    );
    expect(_contains(_section('latest-pulse'), 'No data'), findsOneWidget);
    expect(_section('action'), findsNothing);
    final sources = _section('sources');
    await _open(tester, sources);
    expect(_contains(sources, 'No evidence ID is available.'), findsOneWidget);
    expect(_contains(sources, 'Evaluated record:'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an absolute glucose change describes the rule reference', (
    tester,
  ) async {
    const glucose = GlucoseValue(mgDl: 200);
    final evaluation = _readingChange(
      glucose,
      ruleId: 'glucose.attention_high',
      direction: TrendDirection.up,
    );
    final api = FakePulsysApi(initialOverview: _changeOverview(evaluation));
    final controller = _controller(api);
    await controller.load();
    await _mount(tester, controller);

    final reason = _section('reason');
    expect(_contains(reason, 'Above the rule reference'), findsOneWidget);
    expect(_contains(reason, 'Increasing'), findsNothing);
    expect(_contains(reason, 'Above your recent range'), findsNothing);

    final sources = _section('sources');
    await _open(tester, sources);
    expect(_contains(sources, '200 mg/dL'), findsOneWidget);
    expect(_contains(sources, 'Personal reference'), findsNothing);

    api.setOverview(
      _changeOverview(
        _readingChange(
          glucose,
          ruleId: 'glucose.attention_high',
          direction: TrendDirection.up,
          baseline: 165,
        ),
      ),
    );
    await controller.load();
    await tester.pumpAndSettle();
    expect(_contains(reason, 'Above the rule reference'), findsOneWidget);
    expect(_contains(sources, '165 mg/dL'), findsNothing);
    expect(_contains(sources, 'Personal reference'), findsNothing);
  });

  testWidgets('shows a used personal reference only with a supplied baseline', (
    tester,
  ) async {
    final evaluation = _readingChange(
      const GlucoseValue(mgDl: 100),
      ruleId: 'glucose.personal_change',
      direction: TrendDirection.down,
      baseline: 135,
    );
    final api = FakePulsysApi(initialOverview: _changeOverview(evaluation));
    final controller = _controller(api);
    await controller.load();
    await _mount(tester, controller);

    final reason = _section('reason');
    expect(_contains(reason, 'Below the rule reference'), findsOneWidget);
    expect(_contains(reason, 'Decreasing'), findsNothing);
    final sources = _section('sources');
    await _open(tester, sources);
    expect(
      _contains(sources, 'Personal reference · 135 mg/dL'),
      findsOneWidget,
    );

    api.setOverview(
      _changeOverview(
        _readingChange(
          const BloodPressureValue(systolicMmHg: 115, diastolicMmHg: 85),
          ruleId: 'blood_pressure.personal_change',
          direction: TrendDirection.up,
          hasHistory: true,
        ),
      ),
    );
    await controller.load();
    await tester.pumpAndSettle();
    expect(_contains(sources, '115/85 mmHg'), findsOneWidget);
    expect(_contains(sources, 'Personal reference'), findsNothing);
  });
}

OverviewController _controller(PulsysApi api) {
  final controller = OverviewController(api: api, clock: () => _now);
  addTearDown(controller.dispose);
  return controller;
}

Future<void> _mount(
  WidgetTester tester,
  OverviewController controller, {
  VoidCallback? onNeedHelp,
}) async {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: PulsysTheme.dark(reducedMotion: true),
      home: Scaffold(
        body: ListenableBuilder(
          listenable: controller,
          builder: (context, child) => RecommendationsScreen(
            controller: controller,
            onNeedHelp: onNeedHelp,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _section(String name) => find.byKey(ValueKey('recommendation-$name'));

Finder _contains(Finder parent, String label) => find.descendant(
  of: parent,
  matching: find.textContaining(label),
  matchRoot: true,
);

void _expectTemperatureReason() {
  final primary = _section('principal-reason');
  expect(_contains(primary, 'Body temperature'), findsOneWidget);
  expect(_contains(primary, 'Change'), findsOneWidget);
  expect(_contains(primary, 'Persistent'), findsOneWidget);
  final reason = _section('reason');
  expect(_contains(reason, 'Escalation · Self-care'), findsOneWidget);
  expect(_contains(reason, 'Escalation · Flag for Ground'), findsOneWidget);
  expect(_contains(reason, 'Ground receipt is not confirmed.'), findsOneWidget);
  expect(_contains(reason, 'Demo rule, not medical advice.'), findsOneWidget);
  expect(_section('action'), findsNothing);
}

void _expectPulseEvidence(Finder row) {
  expect(_contains(row, 'Evaluated record: evaluated-pulse'), findsOneWidget);
  expect(_contains(row, 'Earlier record IDs · latest-pulse'), findsOneWidget);
  expect(_contains(row, '111 bpm'), findsOneWidget);
  expect(_contains(row, '79 bpm'), findsNothing);
  expect(
    _contains(row, 'Reading time: 2026-11-18 11:45:00 UTC'),
    findsOneWidget,
  );
}

Future<void> _open(WidgetTester tester, Finder row) async {
  final heading = find.descendant(of: row, matching: find.byType(Text)).first;
  await tester.ensureVisible(heading);
  await tester.pumpAndSettle();
  await tester.tap(heading);
  await tester.pumpAndSettle();
}

PulsePoint _latestPulse({RecordSource source = RecordSource.form}) =>
    PulsePoint(
      recordId: 'latest-pulse',
      rootId: 'latest-pulse',
      bpm: Bpm(79),
      source: source,
      measuredAtUtc: _measured,
      loggedAtUtc: _measured,
      isDemo: false,
    );

HealthOverview _matchingPulseOverview(IndicatorCause pulse) => healthOverview(
  status: EvaluationStatus.change,
  worst: <EvaluationCause>[pulse],
  indicators: <HealthEvaluation>[
    _evaluation(
      pulse,
      recordIds: <String>['latest-pulse', 'evaluated-pulse'],
      value: const HeartRateValue(bpm: 79),
    ),
  ],
);

HealthOverview _changeOverview(HealthEvaluation evaluation) => healthOverview(
  status: evaluation.status,
  escalation: evaluation.escalation,
  worst: <EvaluationCause>[evaluation.cause],
  indicators: <HealthEvaluation>[evaluation],
);

HealthEvaluation _readingChange(
  RecordValue value, {
  required String ruleId,
  required TrendDirection direction,
  double? baseline,
  bool hasHistory = false,
}) => HealthEvaluation(
  cause: IndicatorCause(value.indicator),
  status: EvaluationStatus.change,
  direction: direction,
  persistent: false,
  escalation: EscalationLevel.selfCare,
  evaluatedAtUtc: _now,
  latestMeasuredAtUtc: _measured,
  ruleId: ruleId,
  ruleVersion: 'fixture-v1',
  sourceKind: SourceKind.demoHeuristic,
  coreVersion: 'fixture-core',
  summary: switch (direction) {
    TrendDirection.up => 'Above your recent range',
    TrendDirection.down => 'Below your recent range',
  },
  inputRecordIds: <String>[
    'evaluated-reading',
    if (hasHistory || baseline != null) ...<String>[
      'first-prior',
      'second-prior',
      'third-prior',
    ],
  ],
  inputEventIds: const <String>[],
  latestValue: value,
  historyCount: hasHistory || baseline != null ? 3 : 0,
  historyNeeded: 3,
  baseline: baseline,
);

HealthEvaluation _evaluation(
  EvaluationCause cause, {
  EvaluationStatus status = EvaluationStatus.change,
  NotEvaluatedReason? reason,
  bool persistent = false,
  EscalationLevel escalation = EscalationLevel.continueReading,
  String? source,
  List<String> recordIds = const <String>[],
  List<String> eventIds = const <String>[],
  RecordValue? value,
}) => HealthEvaluation(
  cause: cause,
  status: status,
  reason: reason,
  persistent: persistent,
  escalation: escalation,
  evaluatedAtUtc: _now,
  latestMeasuredAtUtc: recordIds.isEmpty ? null : _measured,
  ruleId: 'fixture.measurement',
  ruleVersion: 'fixture-v1',
  sourceKind: SourceKind.demoHeuristic,
  sourceRef: source,
  coreVersion: 'fixture-core',
  summary: 'Evaluation fixture summary',
  inputRecordIds: recordIds,
  inputEventIds: eventIds,
  latestValue: value,
  historyCount: 0,
  historyNeeded: 3,
);
