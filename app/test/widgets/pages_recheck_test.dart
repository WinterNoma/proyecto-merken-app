import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/app.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_pulsys_api.dart';
import '../support/overview_fixture.dart';

void main() {
  testWidgets('retry and a second visit cannot expose a replaced pulse', (
    tester,
  ) async {
    const latency = Duration(seconds: 3);
    final api = await _replaceWithFailedStatus(tester, latency);
    final card = find.byKey(const ValueKey('overview-pulse-card'));
    final retry = find.widgetWithText(
      OutlinedButton,
      'Status could not be refreshed. Retry',
    );
    final readings = api.zoneStatusCalls;

    void expectCovered() {
      expect(find.semantics.byLabel(RegExp('70 bpm')), findsNothing);
      expect(card.hitTestable(), findsNothing);
      expect(
        find.text('Loading current status…').hitTestable(),
        findsOneWidget,
      );
    }

    await tester.tap(retry);
    await tester.pump();
    expectCovered();
    expect(api.zoneStatusCalls, readings);

    await tester.tap(find.byKey(const ValueKey('nav-help')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expectCovered();
    expect(api.zoneStatusCalls, readings + 1);

    await tester.pump(latency);
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(_inside(card, '78 bpm'), findsOneWidget);
    expect(card.hitTestable(), findsOneWidget);
    expect(api.confirmedActions, hasLength(1));
    expect(await api.journal.listEvents(), isEmpty);
  });

  for (final evaluatedLatest in <bool>[false, true]) {
    testWidgets(
      'multiple evidence IDs distinguish latest pulse as ${evaluatedLatest ? 'evaluated' : 'antecedent'} with both queries successful',
      (tester) async {
        final instant = overviewClock();
        final evaluation = _alarmEvaluation(
          instant,
          evaluatedLatest: evaluatedLatest,
        );
        final api = FakePulsysApi(
          clock: overviewClock,
          initialHistory: <PulsePoint>[
            overviewPulsePoint('A', 72, instant),
            overviewPulsePoint('B', 85, instant),
          ],
          initialPulseEvaluation: evaluation,
          initialZones: const <ZoneState>[],
        );
        await tester.pumpWidget(PulsysApp(api: api, clock: overviewClock));
        await tester.pumpAndSettle();
        final card = find.byKey(const ValueKey('overview-pulse-card'));
        expect(_inside(card, '85 bpm'), findsOneWidget);
        expect(evaluation.inputRecordIds, contains('B'));
        expect(evaluation.evaluatedRecordId, evaluatedLatest ? 'B' : 'A');
        expect(
          _inside(card, 'Alarm'),
          evaluatedLatest ? findsOneWidget : findsNothing,
        );
        expect(
          _inside(card, 'No evaluation'),
          evaluatedLatest ? findsNothing : findsOneWidget,
        );
        expect(find.text('Status could not be refreshed. Retry'), findsNothing);
        expect(
          tester.getSemantics(card).getSemanticsData().label,
          evaluatedLatest
              ? isNot(contains('Evaluation unavailable for this reading.'))
              : contains('Evaluation unavailable for this reading.'),
        );
        expect(api.historyQueries.single.limit, 1);
        expect(api.zoneStatusCalls, 1);
        await _page(tester, 'recommendations');
        final used = find.byKey(const ValueKey('recommendation-measurements'));
        expect(
          _inside(used, 'Evaluated record: ${evaluatedLatest ? 'B' : 'A'}'),
          findsOneWidget,
        );
        expect(
          _inside(used, '85 bpm'),
          evaluatedLatest ? findsOneWidget : findsNothing,
        );
        if (!evaluatedLatest) {
          final latest = find.byKey(
            const ValueKey('recommendation-latest-pulse'),
          );
          expect(_inside(latest, '85 bpm'), findsOneWidget);
          expect(
            _inside(latest, 'Evaluation unavailable for this reading.'),
            findsOneWidget,
          );
        }
      },
    );
  }

  testWidgets('rule comparison can point above reference while samples fall', (
    tester,
  ) async {
    final instant = overviewClock();
    final api = FakePulsysApi(
      clock: overviewClock,
      initialHistory: [
        overviewPulsePoint(
          'earlier',
          115,
          instant.subtract(const Duration(hours: 1)),
        ),
        overviewPulsePoint('latest', 105, instant),
      ],
      initialPulseEvaluation: PulseEvaluation(
        status: EvaluationStatus.change,
        direction: TrendDirection.up,
        persistent: false,
        escalation: EscalationLevel.selfCare,
        evaluatedAtUtc: instant,
        latestMeasuredAtUtc: instant,
        ruleId: 'fixture.reference',
        ruleVersion: 'fixture-1',
        sourceKind: SourceKind.demoHeuristic,
        inputRecordIds: const ['latest', 'earlier'],
        historyCount: 1,
        historyNeeded: 1,
      ),
    );
    await tester.pumpWidget(PulsysApp(api: api, clock: overviewClock));
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('overview-pulse-card'));
    expect(_inside(card, '105 bpm'), findsOneWidget);
    expect(
      _inside(card, 'Change detected · Above the rule reference'),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.byIcon(Icons.trending_up)),
      findsNothing,
    );
  });

  testWidgets(
    'several alarming zones have one brief reason before the action and their own symptom evidence',
    (tester) async {
      final api = _multiZoneAlarmApi();
      await tester.pumpWidget(PulsysApp(api: api, clock: overviewClock));
      await tester.pumpAndSettle();
      await _page(tester, 'recommendations');
      _expectPrincipalAlarmReason(tester);
      _expectPerZoneEvidence();
    },
  );
}

Future<FakePulsysApi> _replaceWithFailedStatus(
  WidgetTester tester,
  Duration latency,
) async {
  final at = overviewClock().subtract(const Duration(minutes: 1));
  final api =
      FakePulsysApi(
        clock: overviewClock,
        latency: latency,
        initialHistory: [overviewPulsePoint('existing', 70, at)],
      )..enqueueZoneStatusError(
        const ApiError(code: ApiErrorCodes.busy, message: 'fixture'),
      );
  await tester.pumpWidget(PulsysApp(api: api, clock: overviewClock));
  await tester.pump(latency);
  await tester.pumpAndSettle();
  final card = find.byKey(const ValueKey('overview-pulse-card'));
  expect(_inside(card, '70 bpm'), findsOneWidget);
  await tester.tap(card);
  await tester.pumpAndSettle();
  await tester.pump(latency);
  await tester.pumpAndSettle();

  final correct = find.byKey(const ValueKey('pulse-correct-existing'));
  await tester.ensureVisible(correct);
  await tester.tap(correct);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('pulse-bpm-field')), '78');
  FocusManager.instance.primaryFocus?.unfocus();
  final save = find.byKey(const ValueKey('pulse-save-button'));
  await tester.ensureVisible(save);
  await tester.tap(save);
  for (var step = 0; step < 3; step++) {
    await tester.pump(latency);
  }
  await tester.pumpAndSettle();
  expect(api.confirmedActions.single.replaces, 'existing');
  await tester.pageBack();
  await tester.pumpAndSettle();
  return api;
}

PulseEvaluation _alarmEvaluation(
  DateTime instant, {
  required bool evaluatedLatest,
}) => PulseEvaluation(
  status: EvaluationStatus.alarm,
  persistent: false,
  escalation: EscalationLevel.urgent,
  evaluatedAtUtc: instant,
  latestMeasuredAtUtc: instant,
  ruleId: 'fixture.pulse',
  ruleVersion: 'fixture-v1',
  sourceKind: SourceKind.demoHeuristic,
  inputRecordIds: evaluatedLatest ? <String>['B', 'A'] : <String>['A', 'B'],
  historyCount: 1,
  historyNeeded: 3,
);

FakePulsysApi _multiZoneAlarmApi() {
  final now = overviewClock();
  return FakePulsysApi(
    clock: overviewClock,
    initialHistory: <PulsePoint>[
      overviewPulsePoint('pulse-unrelated', 72, now),
    ],
    initialPulseEvaluation: PulseEvaluation(
      status: EvaluationStatus.stable,
      persistent: false,
      escalation: EscalationLevel.continueReading,
      evaluatedAtUtc: now,
      latestMeasuredAtUtc: now,
      ruleId: 'fixture.pulse-unrelated',
      ruleVersion: 'fixture-v1',
      sourceKind: SourceKind.demoHeuristic,
      inputRecordIds: const <String>['pulse-unrelated'],
      historyCount: 1,
      historyNeeded: 1,
    ),
    initialZones: <ZoneState>[
      for (final (zone, id) in <(BodyZone, String)>[
        (BodyZone.head, 'head'),
        (BodyZone.chest, 'chest'),
        (BodyZone.abdomen, 'abdomen'),
      ])
        ZoneState(
          zoneId: zone,
          status: EvaluationStatus.alarm,
          symptoms: <SymptomEvaluation>[
            SymptomEvaluation(
              status: EvaluationStatus.alarm,
              evaluatedAtUtc: now,
              ruleId: 'fixture.$id',
              ruleVersion: 'fixture-v1',
              sourceKind: SourceKind.demoHeuristic,
              sourceRef: 'fixture-source-$id',
              inputRecordIds: <String>['$id-current', '$id-prior'],
              inputEventIds: <String>['$id-event'],
            ),
          ],
        ),
    ],
  );
}

void _expectPrincipalAlarmReason(WidgetTester tester) {
  final reason = find.byKey(const ValueKey('recommendation-reason'));
  final principal = find.byKey(
    const ValueKey('recommendation-principal-reason'),
  );
  expect(tester.widget<Text>(principal).data, 'Head · Alarm');
  expect(_inside(reason, 'Chest · Alarm'), findsNothing);
  expect(_inside(reason, 'Abdomen · Alarm'), findsNothing);
  expect(
    find.descendant(of: reason, matching: find.byType(Text)),
    findsNWidgets(3),
  );
  final action = find.byKey(const ValueKey('recommendation-action'));
  final used = find.byKey(const ValueKey('recommendation-measurements'));
  expect(
    tester.getRect(action).top,
    greaterThanOrEqualTo(tester.getRect(reason).bottom),
  );
  expect(
    tester.getRect(action).bottom,
    lessThanOrEqualTo(tester.getRect(used).top),
  );
  final sources = find.byKey(const ValueKey('recommendation-sources'));
  expect(
    find.descendant(
      of: sources,
      matching: find.textContaining('fixture-source-head'),
    ),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: sources,
      matching: find.textContaining('fixture.pulse-unrelated'),
    ),
    findsNothing,
  );
}

void _expectPerZoneEvidence() {
  final used = find.byKey(const ValueKey('recommendation-measurements'));
  for (final id in <String>['head', 'chest', 'abdomen']) {
    final group = find.byKey(ValueKey('recommendation-zone-$id'));
    expect(find.ancestor(of: group, matching: used), findsOneWidget);
    expect(
      _inside(group, 'Evaluation record IDs: $id-current, $id-prior'),
      findsOneWidget,
    );
    expect(_inside(group, 'Evaluation event IDs: $id-event'), findsOneWidget);
    expect(
      find.descendant(
        of: group,
        matching: find.textContaining('fixture-source-$id'),
      ),
      findsOneWidget,
    );
  }
  expect(
    find.descendant(of: used, matching: find.textContaining('pulse-unrelated')),
    findsNothing,
  );
  expect(_inside(used, '72 bpm'), findsNothing);
  final latest = find.byKey(const ValueKey('recommendation-latest-pulse'));
  expect(_inside(latest, '72 bpm'), findsOneWidget);
  expect(
    _inside(latest, 'Evaluation unavailable for this reading.'),
    findsNothing,
  );
}

Finder _inside(Finder parent, String text) =>
    find.descendant(of: parent, matching: find.text(text, findRichText: true));

Future<void> _page(WidgetTester tester, String page) async {
  await tester.tap(find.byKey(ValueKey('nav-$page')));
  await tester.pumpAndSettle();
  expect(
    tester.semantics.find(find.byKey(ValueKey('nav-$page'))),
    isSemantics(isSelected: true),
  );
}
