import 'dart:async';

import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/design/theme.dart';
import 'package:pulsys/features/history/record_history_screen.dart';
import 'package:pulsys/features/history/records/record_history_plot.dart';
import 'package:pulsys/features/history/records/record_history_trend.dart';
import 'package:pulsys/features/records/record_screen.dart';
import 'package:pulsys/l10n/generated/app_localizations.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_journal_api.dart';
import '../fakes/fake_pulsys_api.dart';
import 'record_history/controlled_record_journal.dart';

final _now = DateTime.utc(2026, 12, 10, 12);
const _plotKey = ValueKey<String>('record-history-plot');
const _tableKey = ValueKey<String>('record-history-table');
const _zoneKey = ValueKey<String>('record-history-zone');

void main() {
  testWidgets('plots two pressure series and keeps all 2,000 rows available', (
    tester,
  ) async {
    _setViewport(tester, const Size(800, 1100));
    final semantics = tester.ensureSemantics();
    final points = List<RecordPoint>.generate(
      2000,
      (index) => _point(
        'pressure-$index',
        isDemo: true,
        measuredAt: _now.subtract(Duration(minutes: 2000 - index)),
        value: BloodPressureValue(
          systolicMmHg: index == 491 ? 169 : 120,
          diastolicMmHg: index == 1549 ? 63 : 80,
        ),
      ),
    );
    final journal = FakeJournalApi(records: points);
    await _mount(tester, journal, indicator: Indicator.bloodPressure);

    expect(journal.recordQueries.single.limit, 2000);
    final plot = find.byKey(_plotKey);
    expect(plot, paintsExactlyCountTimes(#drawCircle, 30));
    expect(plot, paintsExactlyCountTimes(#drawRect, 30));
    final trend = _trend(tester);
    expect(trend.hasDemoReadings, isTrue);
    final notice = find.byKey(
      const ValueKey<String>('record-history-demo-notice'),
    );
    expect(find.text('Includes demo readings.'), findsOneWidget);
    expect(tester.getSemantics(notice).label, 'Includes demo readings.');
    expect(trend.points.first.measuredAtUtc, points.first.measuredAtUtc);
    expect(trend.points.last.measuredAtUtc, points.last.measuredAtUtc);
    expect(trend.points.map((point) => point.values.primary), contains(169));
    expect(trend.points.map((point) => point.values.secondary), contains(63));
    expect(
      find.text('Plotting 30 of 2,000 effective readings.'),
      findsOneWidget,
    );
    final table = find.byKey(_tableKey);
    final rows = find.descendant(of: table, matching: find.byType(SliverList));
    expect(tester.widget<SliverList>(rows).delegate.estimatedChildCount, 2000);
    await _reveal(tester, _row('pressure-1998'));
    expect(
      trend.points.map((point) => point.measuredAtUtc),
      isNot(contains(points[1998].measuredAtUtc)),
    );
    expect(
      find.descendant(
        of: _row('pressure-1998'),
        matching: find.text('120/80 mmHg'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets(
    'filters by inclusive UTC bounds, then samples the returned range',
    (tester) async {
      final points = <RecordPoint>[
        _point('six', measuredAt: _now.subtract(const Duration(hours: 6))),
        _point('day', measuredAt: _now.subtract(const Duration(hours: 24))),
        _point('week', measuredAt: _now.subtract(const Duration(days: 7))),
        _point('older', measuredAt: _now.subtract(const Duration(days: 8))),
        _point('now', measuredAt: _now),
        _point('isolated-demo', measuredAt: _now, isDemo: true),
        _point(
          'future-clock',
          measuredAt: _now.add(const Duration(seconds: 1)),
        ),
      ];
      final journal = FakeJournalApi(records: points);
      await _mount(tester, journal);
      expect(_trend(tester).sourceCount, 5);
      expect(_trend(tester).hasDemoReadings, isFalse);
      expect(find.text('Includes demo readings.'), findsNothing);
      expect(journal.recordQueries.single.toUtc, isNull);

      final ranges = <(String, Duration, int)>[
        ('6 h', const Duration(hours: 6), 2),
        ('24 h', const Duration(hours: 24), 3),
        ('7 days', const Duration(days: 7), 4),
      ];
      for (final (label, duration, count) in ranges) {
        await tester.tap(find.widgetWithText(ChoiceChip, label));
        await tester.pumpAndSettle();
        expect(journal.recordQueries.last.fromUtc, _now.subtract(duration));
        expect(journal.recordQueries.last.toUtc, _now);
        expect(_trend(tester).sourceCount, count);
        expect(_trend(tester).startUtc, _now.subtract(duration));
      }
      await tester.tap(find.widgetWithText(ChoiceChip, 'All time'));
      await tester.pumpAndSettle();
      expect(_trend(tester).sourceCount, 5);
    },
  );

  testWidgets('uses the latest effective reading when versions are shown', (
    tester,
  ) async {
    _setViewport(tester, const Size(800, 1100));
    final original = _point('original');
    final journal = FakeJournalApi(
      records: <RecordPoint>[original],
      clock: () => _now,
    );
    await _mount(tester, journal);
    expect(_trend(tester).points.single.values.primary, 5);

    final correction = await journal.prepareRecord(
      RecordInput(
        key: 'aa1e4047-3685-44a8-8d13-15be8369e018',
        value: const MoodValue(score: 7),
        measuredAtUtc: original.measuredAtUtc,
        replaces: original.recordId,
      ),
    );
    final saved = await journal.confirmAction(correction) as ActionSaved;

    await tester.tap(
      find.widgetWithText(CheckboxListTile, 'Include superseded versions'),
    );
    await tester.pumpAndSettle();
    final updated = _row(saved.receipt.entityId);
    await _reveal(tester, updated);
    expect(
      find.descendant(of: updated, matching: find.text('7/10')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _row(original.recordId),
        matching: find.text('Superseded'),
      ),
      findsOneWidget,
    );
    expect(_trend(tester).points.single.values.primary, 7);
    expect(
      journal.recordQueries.map((query) => query.includeSuperseded),
      <bool>[false, true],
    );
  });

  testWidgets('2,000 recent versions do not displace effective plot points', (
    tester,
  ) async {
    _setViewport(tester, const Size(800, 1100));
    final older = _point(
      'older-effective',
      measuredAt: _now.subtract(const Duration(hours: 4)),
      value: const MoodValue(score: 2),
    );
    final journal = FakeJournalApi(
      records: <RecordPoint>[
        older,
        for (var index = 0; index < 2000; index++)
          _point(
            'version-$index',
            rootId: 'version-0',
            replaces: index == 0 ? null : 'version-${index - 1}',
            supersededBy: 'latest-effective',
            effective: false,
            measuredAt: _now.subtract(Duration(seconds: 4000 - index)),
          ),
        _point(
          'latest-effective',
          rootId: 'version-0',
          replaces: 'version-1999',
          value: const MoodValue(score: 8),
        ),
      ],
    );
    await _mount(tester, journal);
    expect(_trend(tester).sourceCount, 2);

    final toggle = find.widgetWithText(
      CheckboxListTile,
      'Include superseded versions',
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(_trend(tester).sourceCount, 2);
    expect(_trend(tester).minimum, 2);
    expect(_trend(tester).maximum, 8);
    expect(_trend(tester).startUtc, older.measuredAtUtc);
    expect(
      journal.recordQueries.map((query) => query.includeSuperseded),
      <bool>[false, true, false],
    );
    final rows = find.descendant(
      of: find.byKey(_tableKey),
      matching: find.byType(SliverList),
    );
    expect(tester.widget<SliverList>(rows).delegate.estimatedChildCount, 2000);

    await tester.tap(find.widgetWithText(ChoiceChip, '6 h'));
    await tester.pumpAndSettle();
    expect(_trend(tester).sourceCount, 2);
    expect(_trend(tester).startUtc, older.measuredAtUtc);
    final rangeQueries = journal.recordQueries.skip(3).toList();
    expect(rangeQueries.map((query) => query.includeSuperseded), <bool>[
      true,
      false,
    ]);
    expect(rangeQueries.map((query) => query.toUtc), everyElement(_now));
    expect(
      rangeQueries.map((query) => query.fromUtc),
      everyElement(_now.subtract(const Duration(hours: 6))),
    );
  });

  testWidgets(
    'shows labelled versions in a 320 dp table and keeps them off the plot',
    (tester) async {
      _setViewport(tester, const Size(320, 760), textScale: 2);
      final semantics = tester.ensureSemantics();
      const pulse = HeartRateValue(bpm: 72);
      final journal = FakeJournalApi(
        records: <RecordPoint>[
          _point(
            'original',
            effective: false,
            supersededBy: 'winner',
            value: pulse,
          ),
          _point(
            'winner',
            rootId: 'original',
            replaces: 'original',
            isDemo: true,
            value: pulse,
          ),
          _point(
            'future',
            effective: false,
            future: true,
            measuredAt: _now.add(const Duration(seconds: 1)),
            value: pulse,
            source: RecordSource.simulatedFeed,
            isDemo: true,
          ),
        ],
      );
      await _mount(tester, journal, indicator: Indicator.heartRate);
      expect(journal.recordQueries.single.includeSuperseded, isFalse);
      expect(_trend(tester).sourceCount, 1);
      final toggle = find.widgetWithText(
        CheckboxListTile,
        'Include superseded versions',
      );
      await _reveal(tester, toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(journal.recordQueries.last.includeSuperseded, isTrue);
      expect(_trend(tester).sourceCount, 1);

      await _reveal(tester, _row('future'));
      expect(find.text('Future observation'), findsOneWidget);
      expect(
        find.descendant(of: _row('future'), matching: find.text('Observed')),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(find.byKey(_tableKey)).role,
        SemanticsRole.table,
      );
      expect(tester.getSemantics(_row('future')).role, SemanticsRole.row);
      final times = find.descendant(
        of: _row('future'),
        matching: find.textContaining(' UTC'),
      );
      expect(times, findsNWidgets(2));
      await _open(tester, 'future');
      expect(find.text('Observed'), findsOneWidget);
      expect(find.text('Measured'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _reveal(tester, _row('original'));
      expect(
        find.descendant(of: _row('original'), matching: find.text('Measured')),
        findsOneWidget,
      );
      expect(find.text('Superseded'), findsOneWidget);
      expect(find.text('DEMO'), findsWidgets);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets('requires a single symptom zone before drawing its readings', (
    tester,
  ) async {
    final journal = FakeJournalApi(
      records: <RecordPoint>[
        _point(
          'head',
          value: const SymptomValue(bodyZone: BodyZone.head, score: 4),
        ),
        _point(
          'chest',
          value: const SymptomValue(bodyZone: BodyZone.chest, score: 8),
        ),
      ],
    );
    await _mount(tester, journal, indicator: Indicator.symptom);
    expect(journal.recordQueries.single.bodyZone, isNull);
    expect(find.byKey(_plotKey), findsNothing);
    expect(find.text('Choose a body zone to view its trend.'), findsOneWidget);
    expect(find.byKey(_tableKey), findsOneWidget);

    await tester.tap(find.byKey(_zoneKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Head').hitTestable().first);
    await tester.pumpAndSettle();
    expect(journal.recordQueries.last.bodyZone, BodyZone.head);
    expect(_trend(tester).points.single.values.primary, 4);
    expect(_row('chest'), findsNothing);
  });

  testWidgets('retries a failed list and ignores results for an older filter', (
    tester,
  ) async {
    final journal = ControlledRecordJournal(
      records: <RecordPoint>[
        _point('recent', measuredAt: _now),
        _point('older', measuredAt: _now.subtract(const Duration(days: 2))),
      ],
    )..failNext = true;
    await _mount(tester, journal);
    expect(find.text('Records could not be loaded.'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
    await tester.pumpAndSettle();
    expect(_trend(tester).sourceCount, 2);

    final gate = Completer<void>();
    journal.holdNext = gate;
    await tester.tap(find.widgetWithText(ChoiceChip, '7 days'));
    await tester.pump();
    await tester.tap(find.widgetWithText(ChoiceChip, '6 h'));
    await tester.pumpAndSettle();
    expect(_trend(tester).sourceCount, 1);
    gate.complete();
    await tester.pumpAndSettle();
    expect(_trend(tester).sourceCount, 1);
  });

  testWidgets(
    'matches corrections by root and evaluation by the evaluated ID',
    (tester) async {
      _setViewport(tester, const Size(800, 1150));
      final points = <RecordPoint>[
        _point(
          'old',
          effective: false,
          supersededBy: 'new',
          note: 'Initial note',
        ),
        _point('new', rootId: 'old', replaces: 'old', note: 'Revised note'),
        _point('different-root'),
      ];
      final journal = ControlledRecordJournal(records: points);
      await _mount(
        tester,
        journal,
        overview: _overview(<String>['new', 'different-root']),
      );

      await _open(tester, 'different-root');
      expect(find.text('Evaluation'), findsNothing);
      expect(find.text('No other versions were found.'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      journal.failNext = true;
      await _open(tester, 'new');
      expect(find.text('Evaluation'), findsOneWidget);
      expect(find.text('Revised note'), findsOneWidget);
      expect(find.text('Record versions could not be loaded.'), findsOneWidget);
      final retry = find.widgetWithText(OutlinedButton, 'Retry');
      await _reveal(tester, retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      final version = find.byKey(
        const PageStorageKey<String>('record-history-version-old'),
      );
      await _reveal(tester, version);
      await tester.tap(version);
      await tester.pumpAndSettle();
      await _reveal(tester, find.text('Initial note'));
      expect(find.text('Initial note'), findsOneWidget);
      expect(find.text('Superseded by'), findsOneWidget);
      expect(find.byType(ExpansionTile), findsOneWidget);
    },
  );

  testWidgets(
    'opens the shared record form for add and correction, then reloads',
    (tester) async {
      _setViewport(tester, const Size(800, 1100));
      final journal = FakeJournalApi(
        records: <RecordPoint>[_point('existing')],
        clock: () => _now,
      );
      await _mount(tester, journal);
      final beforeAdd = journal.recordQueries.length;
      await tester.tap(find.text('Add reading'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<RecordScreen>(find.byType(RecordScreen)).correction,
        isNull,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(journal.recordQueries.length, beforeAdd + 1);

      await _open(tester, 'existing');
      await tester.tap(find.text('Correct reading'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<RecordScreen>(find.byType(RecordScreen))
            .correction
            ?.recordId,
        'existing',
      );
      await tester.enterText(find.byType(TextFormField).first, '7');
      final submit = find.widgetWithText(FilledButton, 'Correct reading');
      await _reveal(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(journal.preparedRecords.single.replaces, 'existing');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(_row('existing'), findsNothing);
      await _reveal(tester, _row('fake-record-1'));
      expect(find.text('7/10'), findsOneWidget);
    },
  );
}

RecordHistoryTrend _trend(WidgetTester tester) =>
    (tester.widget<CustomPaint>(find.byKey(_plotKey)).painter!
            as RecordHistoryPainter)
        .trend;

Finder _row(String id) =>
    find.byKey(ValueKey<String>('record-history-reading-$id'));

Future<void> _reveal(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, String id) async {
  final row = _row(id);
  await _reveal(tester, row);
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(find.text('Record details'), findsOneWidget);
}

Future<void> _mount(
  WidgetTester tester,
  FakeJournalApi journal, {
  Indicator indicator = Indicator.mood,
  HealthOverview? overview,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: PulsysTheme.dark(reducedMotion: true),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: RecordHistoryScreen(
        api: FakePulsysApi(journal: journal, initialOverview: overview),
        indicator: indicator,
        clock: () => _now,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _setViewport(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

RecordPoint _point(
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
  measuredAtUtc: measuredAt ?? _now.subtract(const Duration(minutes: 1)),
  loggedAtUtc: _now,
  effective: effective,
  futureTimestamp: future,
  isDemo: isDemo,
);

HealthOverview _overview(List<String> records) => HealthOverview(
  evaluatedAtUtc: _now,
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
      evaluatedAtUtc: _now,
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
