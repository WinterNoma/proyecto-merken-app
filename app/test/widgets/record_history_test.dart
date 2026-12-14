import 'dart:async';

import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/design/theme.dart';
import 'package:pulsys/features/history/record_history_screen.dart';
import 'package:pulsys/features/records/record_screen.dart';
import 'package:pulsys/l10n/generated/app_localizations.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_journal_api.dart';
import '../fakes/fake_pulsys_api.dart';
import '../support/golden_fonts.dart';
import 'record_history/controlled_record_journal.dart';
import 'record_history/history_fixture.dart';
import 'record_history/plot_expectations.dart';

const _tableKey = ValueKey<String>('record-history-table');
const _zoneKey = ValueKey<String>('record-history-zone');

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('plots two pressure series and keeps all 2,000 rows available', (
    tester,
  ) async {
    _setViewport(tester, const Size(800, 1100));
    final semantics = tester.ensureSemantics();
    final points = List<RecordPoint>.generate(
      2000,
      (index) => historyPoint(
        'pressure-$index',
        isDemo: true,
        measuredAt: historyNow.subtract(Duration(minutes: (2000 - index) * 15)),
        value: BloodPressureValue(
          systolicMmHg: index == 491 ? 169 : 120,
          diastolicMmHg: index == 1549 ? 63 : 80,
        ),
      ),
    );
    final journal = FakeJournalApi(records: points);
    await _mount(tester, journal, indicator: Indicator.bloodPressure);

    expect(journal.recordQueries.single.limit, 2000);
    final plot = find.byKey(recordHistoryPlotKey);
    expect(plot, paintsExactlyCountTimes(#drawCircle, 30));
    expect(plot, paintsExactlyCountTimes(#drawRect, 30));
    expect(plot, paintsExactlyCountTimes(#drawPath, 0));
    final trend = recordHistoryTrend(tester);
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
    expectPressureExtrema(plot, trend);
    expect(
      find.text('Plotting 30 of 2,000 effective readings.'),
      findsOneWidget,
    );
    final table = find.byKey(_tableKey);
    final rows = find.descendant(of: table, matching: find.byType(SliverList));
    expect(tester.widget<SliverList>(rows).delegate.estimatedChildCount, 2000);
    await revealRecordHistory(tester, _row('pressure-1998'));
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
    final sixHours = find.widgetWithText(ChoiceChip, '6 h');
    await revealRecordHistory(tester, sixHours, scrollDelta: -200);
    await tester.tap(sixHours);
    await tester.pumpAndSettle();
    await revealRecordHistory(tester, plot);
    expect(recordHistoryTrend(tester).sourceCount, 24);
    expect(plot, paintsExactlyCountTimes(#drawPath, 2));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets(
    'filters by inclusive UTC bounds, then samples the returned range',
    (tester) async {
      _setViewport(tester, const Size(360, 800));
      final points = <RecordPoint>[
        historyPoint(
          'six',
          measuredAt: historyNow.subtract(const Duration(hours: 6)),
        ),
        historyPoint(
          'day',
          measuredAt: historyNow.subtract(const Duration(hours: 24)),
        ),
        historyPoint(
          'week',
          measuredAt: historyNow.subtract(const Duration(days: 7)),
        ),
        historyPoint(
          'older',
          measuredAt: historyNow.subtract(const Duration(days: 8)),
        ),
        historyPoint('now', measuredAt: historyNow),
        historyPoint('isolated-demo', measuredAt: historyNow, isDemo: true),
        historyPoint(
          'future-clock',
          measuredAt: historyNow.add(const Duration(seconds: 1)),
        ),
      ];
      final journal = FakeJournalApi(records: points);
      await _mount(tester, journal);
      expect(recordHistoryTrend(tester).sourceCount, 5);
      expect(recordHistoryTrend(tester).hasDemoReadings, isFalse);
      expect(find.text('Includes demo readings.'), findsNothing);
      expect(journal.recordQueries.single.toUtc, isNull);
      expectCompactRanges(tester);

      final ranges = <(String, Duration, int)>[
        ('6 h', const Duration(hours: 6), 2),
        ('24 h', const Duration(hours: 24), 3),
        ('7 days', const Duration(days: 7), 4),
      ];
      for (final (label, duration, count) in ranges) {
        await tester.tap(find.widgetWithText(ChoiceChip, label));
        await tester.pumpAndSettle();
        expect(
          journal.recordQueries.last.fromUtc,
          historyNow.subtract(duration),
        );
        expect(journal.recordQueries.last.toUtc, historyNow);
        expect(recordHistoryTrend(tester).sourceCount, count);
        expect(
          recordHistoryTrend(tester).startUtc,
          historyNow.subtract(duration),
        );
      }
      await tester.tap(find.widgetWithText(ChoiceChip, 'All time'));
      await tester.pumpAndSettle();
      expect(recordHistoryTrend(tester).sourceCount, 5);
    },
  );

  testWidgets('uses the latest effective reading when versions are shown', (
    tester,
  ) async {
    _setViewport(tester, const Size(800, 1100));
    final original = historyPoint('original');
    final journal = FakeJournalApi(
      records: <RecordPoint>[original],
      clock: () => historyNow,
    );
    await _mount(tester, journal);
    expect(recordHistoryTrend(tester).points.single.values.primary, 5);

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
    await revealRecordHistory(tester, updated);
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
    expect(recordHistoryTrend(tester).points.single.values.primary, 7);
    expect(
      journal.recordQueries.map((query) => query.includeSuperseded),
      <bool>[false, true],
    );
  });

  testWidgets('2,000 recent versions do not displace effective plot points', (
    tester,
  ) async {
    _setViewport(tester, const Size(800, 1100));
    final older = historyPoint(
      'older-effective',
      measuredAt: historyNow.subtract(const Duration(hours: 4)),
      value: const MoodValue(score: 2),
    );
    final journal = FakeJournalApi(
      records: <RecordPoint>[
        older,
        for (var index = 0; index < 2000; index++)
          historyPoint(
            'version-$index',
            rootId: 'version-0',
            replaces: index == 0 ? null : 'version-${index - 1}',
            supersededBy: 'latest-effective',
            effective: false,
            measuredAt: historyNow.subtract(Duration(seconds: 4000 - index)),
          ),
        historyPoint(
          'latest-effective',
          rootId: 'version-0',
          replaces: 'version-1999',
          value: const MoodValue(score: 8),
        ),
      ],
    );
    await _mount(tester, journal);
    expect(recordHistoryTrend(tester).sourceCount, 2);

    final toggle = find.widgetWithText(
      CheckboxListTile,
      'Include superseded versions',
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(recordHistoryTrend(tester).sourceCount, 2);
    expect(recordHistoryTrend(tester).minimum, 2);
    expect(recordHistoryTrend(tester).maximum, 8);
    expect(recordHistoryTrend(tester).startUtc, older.measuredAtUtc);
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
    expect(recordHistoryTrend(tester).sourceCount, 2);
    expect(recordHistoryTrend(tester).startUtc, older.measuredAtUtc);
    final rangeQueries = journal.recordQueries.skip(3).toList();
    expect(rangeQueries.map((query) => query.includeSuperseded), <bool>[
      true,
      false,
    ]);
    expect(rangeQueries.map((query) => query.toUtc), everyElement(historyNow));
    expect(
      rangeQueries.map((query) => query.fromUtc),
      everyElement(historyNow.subtract(const Duration(hours: 6))),
    );
  });

  testWidgets(
    'shows labelled versions in a 320 dp table and keeps them off the plot',
    (tester) async {
      _setViewport(tester, const Size(320, 568), textScale: 2);
      final semantics = tester.ensureSemantics();
      final journal = FakeJournalApi(records: versionedPulseHistory());
      await _mount(tester, journal, indicator: Indicator.heartRate);
      expect(journal.recordQueries.single.includeSuperseded, isFalse);
      await revealRecordHistory(tester, find.byKey(recordHistoryPlotKey));
      expect(recordHistoryTrend(tester).sourceCount, 1);
      final toggle = find.widgetWithText(
        CheckboxListTile,
        'Include superseded versions',
      );
      await revealRecordHistory(tester, toggle, scrollDelta: -200);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(journal.recordQueries.last.includeSuperseded, isTrue);
      await revealRecordHistory(tester, find.byKey(recordHistoryPlotKey));
      expect(recordHistoryTrend(tester).sourceCount, 1);

      await _expectFutureObservation(tester);
      await _open(tester, 'future');
      await revealRecordHistory(tester, find.text('Observed'));
      expect(find.text('Observed'), findsOneWidget);
      expect(find.text('Measured'), findsNothing);
      expect(find.text('Correct reading'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await revealRecordHistory(tester, _row('original'));
      expect(
        find.descendant(of: _row('original'), matching: find.text('Measured')),
        findsOneWidget,
      );
      expect(find.text('Superseded'), findsOneWidget);
      expect(
        find.descendant(of: _row('original'), matching: find.text('DEMO')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets('requires a single symptom zone before drawing its readings', (
    tester,
  ) async {
    final journal = FakeJournalApi(
      records: <RecordPoint>[
        historyPoint(
          'head',
          value: const SymptomValue(bodyZone: BodyZone.head, score: 4),
        ),
        historyPoint(
          'chest',
          value: const SymptomValue(bodyZone: BodyZone.chest, score: 8),
        ),
      ],
    );
    await _mount(tester, journal, indicator: Indicator.symptom);
    expect(journal.recordQueries.single.bodyZone, isNull);
    expect(find.byKey(recordHistoryPlotKey), findsNothing);
    expect(find.text('Choose a body zone to view its trend.'), findsOneWidget);
    expect(find.byKey(_tableKey), findsOneWidget);

    await tester.tap(find.byKey(_zoneKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Head').hitTestable().first);
    await tester.pumpAndSettle();
    expect(journal.recordQueries.last.bodyZone, BodyZone.head);
    expect(recordHistoryTrend(tester).points.single.values.primary, 4);
    expect(_row('chest'), findsNothing);
  });

  testWidgets('retries a failed list and ignores results for an older filter', (
    tester,
  ) async {
    final journal = ControlledRecordJournal(
      records: <RecordPoint>[
        historyPoint('recent', measuredAt: historyNow),
        historyPoint(
          'older',
          measuredAt: historyNow.subtract(const Duration(days: 2)),
        ),
      ],
    )..failNext = true;
    await _mount(tester, journal);
    expect(find.text('Records could not be loaded.'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
    await tester.pumpAndSettle();
    expect(recordHistoryTrend(tester).sourceCount, 2);

    final gate = Completer<void>();
    journal.holdNext = gate;
    await tester.tap(find.widgetWithText(ChoiceChip, '7 days'));
    await tester.pump();
    await tester.tap(find.widgetWithText(ChoiceChip, '6 h'));
    await tester.pumpAndSettle();
    expect(recordHistoryTrend(tester).sourceCount, 1);
    gate.complete();
    await tester.pumpAndSettle();
    expect(recordHistoryTrend(tester).sourceCount, 1);
  });

  testWidgets(
    'matches corrections by root and evaluation by the evaluated ID',
    (tester) async {
      _setViewport(tester, const Size(800, 1150));
      final points = <RecordPoint>[
        historyPoint(
          'old',
          effective: false,
          supersededBy: 'new',
          note: 'Initial note',
        ),
        historyPoint(
          'new',
          rootId: 'old',
          replaces: 'old',
          note: 'Revised note',
        ),
        historyPoint('different-root'),
      ];
      final journal = ControlledRecordJournal(records: points);
      await _mount(
        tester,
        journal,
        overview: moodOverview(<String>['new', 'different-root']),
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
      await revealRecordHistory(tester, retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      final version = find.byKey(
        const PageStorageKey<String>('record-history-version-old'),
      );
      await revealRecordHistory(tester, version);
      await tester.tap(version);
      await tester.pumpAndSettle();
      await revealRecordHistory(tester, find.text('Initial note'));
      expect(find.text('Initial note'), findsOneWidget);
      expect(find.text('Superseded by'), findsOneWidget);
      expect(find.byType(ExpansionTile), findsOneWidget);
    },
  );

  testWidgets(
    'opens the shared record form for add and correction, then reloads',
    (tester) async {
      _setViewport(tester, const Size(800, 1100));
      final journal = ControlledRecordJournal(
        records: List.generate(
          30,
          (index) => historyPoint(
            index == 19 ? 'existing' : 'row-$index',
            measuredAt: historyNow.subtract(Duration(minutes: index + 1)),
          ),
        ),
        clock: () => historyNow,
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

      await revealRecordHistory(tester, _row('existing'));
      final neighbor = _row('row-20');
      final anchor = tester.getTopLeft(neighbor);
      await _correctMood(tester, recordId: 'existing', score: '7');
      expect(journal.preparedRecords.single.replaces, 'existing');
      final held = Completer<void>();
      journal.holdNext = held;
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(journal.holdNext, isNull);
      expect(neighbor.hitTestable(), findsNothing);
      held.complete();
      await tester.pumpAndSettle();
      expect(_row('existing'), findsNothing);
      expect(tester.getTopLeft(neighbor), anchor);
      expect(_row('fake-record-1').hitTestable(), findsOneWidget);
      expect(find.text('7/10'), findsOneWidget);
    },
  );
}

Finder _row(String id) =>
    find.byKey(ValueKey<String>('record-history-reading-$id'));

Future<void> _correctMood(
  WidgetTester tester, {
  required String recordId,
  required String score,
}) async {
  await _open(tester, recordId);
  await tester.tap(find.text('Correct reading'));
  await tester.pumpAndSettle();
  expect(
    tester.widget<RecordScreen>(find.byType(RecordScreen)).correction?.recordId,
    recordId,
  );
  await tester.enterText(find.byType(TextFormField).first, score);
  final submit = find.widgetWithText(FilledButton, 'Correct reading');
  await revealRecordHistory(tester, submit);
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, String id) async {
  final row = _row(id);
  await revealRecordHistory(tester, row);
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
        clock: () => historyNow,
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

Future<void> _expectFutureObservation(WidgetTester tester) async {
  await revealRecordHistory(tester, _row('future'));
  expect(find.text('Future observation'), findsOneWidget);
  expect(
    find.descendant(of: _row('future'), matching: find.text('Observed')),
    findsOneWidget,
  );
  expect(
    find.descendant(of: _row('future'), matching: find.text('DEMO')),
    findsOneWidget,
  );
  expect(tester.getSemantics(find.byKey(_tableKey)).role, SemanticsRole.table);
  expect(tester.getSemantics(_row('future')).role, SemanticsRole.row);
  final times = find.descendant(
    of: _row('future'),
    matching: find.textContaining(' UTC'),
  );
  expect(times, findsNWidgets(2));
}
