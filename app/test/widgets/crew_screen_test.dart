import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide ContextAction;
import 'package:pulsys/design/theme.dart';
import 'package:pulsys/features/crew/crew_screen.dart';
import 'package:pulsys/l10n/generated/app_localizations.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_crew_api.dart';
import '../fakes/fake_pulsys_api.dart';

void main() {
  testWidgets('opens locally, preserves the snapshot on error and reloads it', (
    tester,
  ) async {
    final crew = FakeCrewApi(cached: _snapshot(), astronauts: [_archive]);
    final api = FakePulsysApi(
      crew: crew,
      initialOverview: _overview(),
      hasOtherRecords: true,
    );
    ImportTarget? selected;
    var historyChanges = 0;
    void onHistoryChange() => historyChanges++;
    await _mount(
      tester,
      api,
      onSelected: (target) => selected = target,
      onHistoryChange: onHistoryChange,
    );

    expect(crew.cacheReads, 1);
    expect(crew.archiveReads, 1);
    expect(crew.refreshes, isEmpty);
    expect(find.text('Disconnected from Ground'), findsOneWidget);
    expect(find.text('DEMO').hitTestable(), findsOneWidget);
    expect(find.text('Simulated Ground feed'), findsOneWidget);
    expect(find.text('Synthetic simulation archive'), findsOneWidget);
    expect(
      find.text('Simulated snapshot received 2026-12-13 22:30:00 UTC'),
      findsOneWidget,
    );

    await _tap(tester, 'Feed ID 11');
    expect(find.text('Crew member: Simulated Avery'), findsOneWidget);
    expect(find.text('Simulated device link: linked'), findsOneWidget);
    expect(find.text('Simulated context: “Review medical”'), findsOneWidget);
    crew.refreshError = _failure;
    await _tap(tester, 'Refresh simulated feed');
    expect(crew.refreshes, ['fixture-1']);
    expect(
      find.textContaining('The simulated refresh failed.'),
      findsOneWidget,
    );
    expect(find.text('Crew member: Simulated Avery'), findsOneWidget);

    crew.cached = _snapshot(id: 'fixture-2');
    await _tap(tester, 'Read cached snapshot again');
    expect(crew.cacheReads, 2);
    expect(crew.refreshes, ['fixture-1']);
    expect(crew.queries.last.member.snapshotId, 'fixture-2');

    crew.refreshError = null;
    crew.cached = _snapshot(id: 'fixture-3');
    await _tap(tester, 'Refresh simulated feed');
    expect(crew.refreshes, ['fixture-1', 'fixture-2']);
    expect(crew.queries.last.member.snapshotId, 'fixture-3');
    await tester.pumpWidget(const SizedBox.shrink());
    crew.cached = _snapshot(id: 'reopened');
    await _mount(
      tester,
      api,
      initialSelection: selected,
      onHistoryChange: onHistoryChange,
    );
    expect(find.text('Crew member: Simulated Avery'), findsOneWidget);
    expect(crew.queries.last.member.snapshotId, 'reopened');
    expect(crew.prepared, isEmpty);
    expect(api.preparedInputs, isEmpty);
    expect(historyChanges, 0);
  });

  testWidgets('ignores earlier telemetry and chain responses during A-B-A', (
    tester,
  ) async {
    final reads = <Completer<List<TelemetryPoint>>>[];
    final checks = <Completer<TelemetryCheck>>[];
    final crew = FakeCrewApi(
      cached: _snapshot(),
      onListTelemetry: (_) {
        final response = Completer<List<TelemetryPoint>>();
        reads.add(response);
        return response.future;
      },
      onVerifyChain: (_) {
        final response = Completer<TelemetryCheck>();
        checks.add(response);
        return response.future;
      },
    );
    await _mount(
      tester,
      FakePulsysApi(crew: crew, initialOverview: _overview()),
    );
    await _tap(tester, 'Feed ID 11');
    await _tap(tester, 'Feed ID 12');
    await _tap(tester, 'Feed ID 11');
    expect(crew.queries.map((query) => query.member.memberId), [11, 12, 11]);
    expect(crew.queries.map((query) => query.limit), everyElement(25));
    expect(crew.checks.map((key) => key.memberId), [11, 12, 11]);

    reads[2].complete([_point(crew.queries[2].member, 303)]);
    checks[2].complete(_check(crew.checks[2], 303, firstBad: 302));
    await tester.pumpAndSettle();
    expect(find.text('Reading ID 303'), findsOneWidget);
    expect(find.text('First failed reading ID 302.'), findsOneWidget);
    expect(find.text('Checked through reading ID 303.'), findsOneWidget);
    expect(find.text('Observed 2026-12-13 22:31:00 UTC'), findsOneWidget);

    reads[0].complete([_point(crew.queries[0].member, 101)]);
    reads[1].complete([_point(crew.queries[1].member, 202)]);
    checks[0].complete(_check(crew.checks[0], 101));
    checks[1].complete(_check(crew.checks[1], 202));
    await tester.pumpAndSettle();
    expect(find.text('Reading ID 101'), findsNothing);
    expect(find.text('Reading ID 202'), findsNothing);
    expect(find.text('Checked through reading ID 101.'), findsNothing);
    expect(find.text('Checked through reading ID 202.'), findsNothing);
    expect(find.text('Reading ID 303'), findsOneWidget);
    expect(
      find.text('Local chain check found an integrity problem.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'filter limits the readings, while verification covers the series',
    (tester) async {
      final crew = FakeCrewApi(
        cached: _snapshot(),
        onListTelemetry: (query) => [
          if (query.metric == null) _point(query.member, 15),
          _point(
            query.member,
            23,
            reading: const PressureReading(
              systolicMmHg: 120,
              diastolicMmHg: 77,
            ),
          ),
        ],
        onVerifyChain: (member) => _check(member, 23),
      );
      await _mount(
        tester,
        FakePulsysApi(crew: crew, initialOverview: _overview()),
      );
      await _tap(tester, 'Feed ID 12');
      expect(find.text('Reading ID 15'), findsOneWidget);
      expect(find.text('120/77 mmHg'), findsOneWidget);
      await _tap(tester, 'Filter indicator: All indicators');
      final pressure = find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text('Blood pressure'),
      );
      await _tapFinder(tester, pressure);
      expect(crew.queries.last.member.memberId, 12);
      expect(crew.queries.last.metric, TelemetryMetric.bloodPressure);
      expect(crew.queries.last.limit, 25);
      expect(crew.checks, hasLength(1));
      expect(find.text('Reading ID 15'), findsNothing);
      expect(find.text('Reading ID 23'), findsOneWidget);
      expect(find.text('Checked through reading ID 23.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reviews, cancels and confirms an archive DEMO replacement', (
    tester,
  ) async {
    final crew = FakeCrewApi(cached: _snapshot(), astronauts: [_archive])
      ..replacesDemo = true;
    final api = FakePulsysApi(
      crew: crew,
      initialOverview: _overview(isDemo: true),
    );
    final notifiedReceipts = <ImportReceipt?>[];
    await _mount(
      tester,
      api,
      onHistoryChange: () => notifiedReceipts.add(crew.activeReceipt),
    );
    await _tap(tester, _archive.name);
    await _tap(tester, 'Review DEMO import');
    expect(
      crew.prepared.single,
      isA<ArchiveImport>().having(
        (target) => target.astronautId,
        'astronautId',
        _archive.astronautId,
      ),
    );
    expect(crew.confirmed, isEmpty);
    expect(notifiedReceipts, isEmpty);
    expect(crew.queries, isEmpty);
    expect(find.text('Source: Synthetic simulation archive'), findsOneWidget);
    expect(find.text('3 eligible, 1 excluded'), findsOneWidget);
    expect(
      find.text('Coverage: 2026-12-13 20:00:00 UTC to 2026-12-13 21:00:00 UTC'),
      findsOneWidget,
    );
    expect(
      find.text('This will replace the current DEMO diary.'),
      findsOneWidget,
    );
    await _tap(tester, 'Cancel');
    expect(find.text('DEMO import cancelled.'), findsOneWidget);
    expect(crew.confirmed, isEmpty);
    expect(notifiedReceipts, isEmpty);

    await _tap(tester, 'Review DEMO import');
    await _tap(tester, 'Replace DEMO data');
    expect(crew.confirmed, hasLength(1));
    expect(crew.activeReceipt, isNotNull);
    expect(notifiedReceipts, [crew.activeReceipt]);
    expect(
      find.text('Imported 3 DEMO readings for Archived Rowan. Excluded: 1.'),
      findsOneWidget,
    );
    expect(
      find.text('Imported from Synthetic simulation archive'),
      findsOneWidget,
    );
    expect(crew.cacheReads, 2);
    expect(crew.archiveReads, 2);
    expect(crew.refreshes, isEmpty);
    expect(api.zoneStatusCalls, 5);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'denies preview with real diary data, but can read feed telemetry',
    (tester) async {
      final crew = FakeCrewApi(cached: _snapshot());
      await _mount(
        tester,
        FakePulsysApi(
          crew: crew,
          initialOverview: _overview(canLoadDemo: false),
        ),
      );
      await _tap(tester, 'Feed ID 11');
      expect(
        find.text('The local diary currently blocks DEMO import.'),
        findsOneWidget,
      );
      final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Review DEMO import'),
      );
      expect(button.onPressed, isNull);
      expect(crew.prepared, isEmpty);
      expect(crew.queries.single.member.memberId, 11);
      expect(
        find.text('No telemetry entries were available to check.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'checks the diary again before confirming a reviewed feed import',
    (tester) async {
      final crew = FakeCrewApi(cached: _snapshot());
      final api = FakePulsysApi(crew: crew, initialOverview: _overview());
      var historyChanges = 0;
      await _mount(tester, api, onHistoryChange: () => historyChanges++);
      await _tap(tester, 'Feed ID 11');
      await _tap(tester, 'Review DEMO import');
      expect(find.text('Source: Simulated Ground feed'), findsOneWidget);
      expect(
        find.text('This will create a DEMO diary on this device.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('the 48 most recent observations'),
        findsOneWidget,
      );
      final timeNotice = find.textContaining('observed locally');
      expect(timeNotice, findsOneWidget);
      await tester.ensureVisible(timeNotice);
      await tester.pumpAndSettle();
      expect(timeNotice.hitTestable(), findsOneWidget);
      expect(
        crew.prepared.single,
        isA<FeedImport>().having(
          (target) => target.member.memberId,
          'memberId',
          11,
        ),
      );
      api.setOverview(_overview(canLoadDemo: false));
      await _tap(tester, 'Import DEMO data');
      expect(crew.confirmed, isEmpty);
      expect(historyChanges, 0);
      expect(
        find.text(
          'The local diary no longer accepts this preview. Review the import again.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('The local diary currently blocks DEMO import.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'handles import failures and permits recovery from a stale preview',
    (tester) async {
      final crew = FakeCrewApi(cached: _snapshot())..prepareError = _failure;
      await _mount(
        tester,
        FakePulsysApi(crew: crew, initialOverview: _overview()),
      );
      await _tap(tester, 'Feed ID 11');
      await _tap(tester, 'Review DEMO import');
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.text('The DEMO import preview could not be prepared.'),
        findsOneWidget,
      );

      crew.prepareError = null;
      crew.confirmError = _failure;
      await _tap(tester, 'Review DEMO import');
      await _tap(tester, 'Import DEMO data');
      expect(
        find.text(
          'No receipt for this import is active in the local DEMO diary.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Imported 3 DEMO readings'), findsNothing);
      expect(crew.receiptLookups, [null, crew.confirmed.single]);
      expect(crew.cacheReads, 1);
      crew.cached = _snapshot(id: 'fixture-2');
      await _tap(tester, 'Read cached snapshot again');
      expect(crew.cacheReads, 2);

      crew.confirmError = null;
      await _tap(tester, 'Review DEMO import');
      await _tap(tester, 'Import DEMO data');
      expect(
        crew.confirmed.last.target,
        isA<FeedImport>().having(
          (target) => target.member.snapshotId,
          'snapshotId',
          'fixture-2',
        ),
      );
      expect(find.text('Imported from Simulated Ground feed'), findsOneWidget);
    },
  );

  testWidgets('recovers a committed import without another confirmation', (
    tester,
  ) async {
    final crew = FakeCrewApi(cached: _snapshot())
      ..confirmError = _failure
      ..saveBeforeConfirmError = true;
    final api = FakePulsysApi(crew: crew, initialOverview: _overview());
    final notifiedReceipts = <ImportReceipt?>[];
    void onHistoryChange() => notifiedReceipts.add(crew.activeReceipt);
    await _mount(tester, api, onHistoryChange: onHistoryChange);
    await _tap(tester, 'Feed ID 11');
    await _tap(tester, 'Review DEMO import');
    crew.receiptError = _failure;
    await _tap(tester, 'Import DEMO data');
    final reviewed = crew.confirmed.single;
    final activeReceipt = crew.activeReceipt;
    expect(activeReceipt, isNotNull);
    expect(notifiedReceipts, [activeReceipt]);
    expect(crew.receiptLookups, [null, reviewed]);
    expect(
      find.textContaining('The import outcome is uncertain.'),
      findsOneWidget,
    );
    expect(find.textContaining('Imported 3 DEMO readings'), findsNothing);
    final review = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Review DEMO import'),
    );
    expect(review.onPressed, isNull);

    crew.receiptError = null;
    await _tap(tester, 'Check import receipt');
    expect(crew.receiptLookups, [null, reviewed, reviewed]);
    expect(crew.prepared, hasLength(1));
    expect(crew.confirmed, [reviewed]);
    expect(crew.cacheReads, 2);
    expect(find.textContaining('Imported 3 DEMO readings'), findsOneWidget);
    expect(find.text('Imported from Simulated Ground feed'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(tester, api, onHistoryChange: onHistoryChange);
    expect(crew.receiptLookups, [null, reviewed, reviewed, null]);
    expect(notifiedReceipts, [activeReceipt]);
    expect(find.text('Crew member: Simulated Avery'), findsNothing);
    expect(find.textContaining('Imported 3 DEMO readings'), findsOneWidget);
    expect(find.text('Imported from Simulated Ground feed'), findsOneWidget);
  });

  for (final (code, expectedMessage, expectedHistoryChanges) in const [
    (
      ApiErrorCodes.actionExpired,
      'The DEMO import could not be confirmed. Review the import again to retry.',
      1,
    ),
    (
      'real_data_present',
      'The local diary no longer accepts this preview. Review the import again.',
      1,
    ),
    (
      ApiErrorCodes.pendingPulse,
      'Resolve the pending pulse entry in your diary before importing DEMO data.',
      0,
    ),
    (
      ApiErrorCodes.pendingAction,
      'Resolve the pending diary action before importing DEMO data.',
      0,
    ),
  ]) {
    testWidgets('reports $code without showing an older import as success', (
      tester,
    ) async {
      final crew = FakeCrewApi(cached: _snapshot())
        ..replacesDemo = true
        ..confirmError = ApiError(code: code, message: 'fixture')
        ..activeReceipt = const ImportReceipt(
          origin: CrewOrigin.simulationArchive,
          name: 'Archived Rowan',
          imported: 9,
          excluded: 0,
        );
      var historyChanges = 0;
      await _mount(
        tester,
        FakePulsysApi(crew: crew, initialOverview: _overview(isDemo: true)),
        onHistoryChange: () => historyChanges++,
      );
      expect(
        find.text('Imported from Synthetic simulation archive'),
        findsOneWidget,
      );
      await _tap(tester, 'Feed ID 11');
      await _tap(tester, 'Review DEMO import');
      await _tap(tester, 'Replace DEMO data');
      expect(historyChanges, expectedHistoryChanges);
      expect(find.text(expectedMessage), findsOneWidget);
      expect(find.textContaining('Imported 9 DEMO readings'), findsNothing);
      expect(find.text('Check import receipt'), findsNothing);
      expect(crew.receiptLookups, [null]);
      expect(crew.activeReceipt?.name, 'Archived Rowan');
    });
  }
}

const _failure = ApiError(code: ApiErrorCodes.storageError, message: 'fixture');
const _archive = ArchiveMember(
  astronautId: 'f46f72a2-79df-4607-af12-c4f339346b92',
  name: 'Archived Rowan',
);
final _now = DateTime.utc(2026, 12, 13, 22, 30);

GroundSnapshot _snapshot({String id = 'fixture-1'}) => GroundSnapshot(
  snapshotId: id,
  receivedAtUtc: _now,
  members: [
    for (final memberId in [11, 12])
      CrewMember(
        key: CrewKey(snapshotId: id, memberId: memberId),
        name: 'Simulated Avery',
        linked: memberId == 11,
        assessment: memberId == 11 ? ContextAction.reviewMedical : null,
        readings: const [],
        excluded: 0,
      ),
  ],
  stored: 2,
  skipped: 1,
);

TelemetryPoint _point(
  CrewKey member,
  int readingId, {
  TelemetryReading reading = const ScalarReading(
    metric: TelemetryMetric.heartRate,
    value: 72,
    unit: 'bpm',
  ),
}) => TelemetryPoint(
  member: member,
  readingId: readingId,
  reading: reading,
  observedAtUtc: _now.add(const Duration(minutes: 1)),
  batchId: 'simulated-batch',
  previousHash: 'fixture-previous',
  rowHash: 'fixture-row',
);

TelemetryCheck _check(CrewKey member, int through, {int? firstBad}) =>
    TelemetryCheck(
      member: member,
      ok: firstBad == null,
      checked: 2,
      seriesChecked: 2,
      throughReadingId: through,
      firstBadReadingId: firstBad,
    );

HealthOverview _overview({bool isDemo = false, bool canLoadDemo = true}) =>
    HealthOverview(
      evaluatedAtUtc: _now,
      status: EvaluationStatus.notEvaluated,
      escalation: EscalationLevel.continueReading,
      worst: const [],
      pending: 0,
      failed: 0,
      profile: LocalProfile(
        identity: null,
        isDemo: isDemo,
        coreVersion: 'core-fixture',
        rulesVersion: 'rules-fixture',
      ),
      isDemo: isDemo,
      canLoadDemo: canLoadDemo,
      indicators: const [],
      context: const [],
      symptoms: const [],
      alerts: const [],
    );

Future<void> _mount(
  WidgetTester tester,
  FakePulsysApi api, {
  ImportTarget? initialSelection,
  ValueChanged<ImportTarget>? onSelected,
  VoidCallback? onHistoryChange,
}) async {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: PulsysTheme.dark(reducedMotion: true),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CrewScreen(
        api: api,
        initialSelection: initialSelection,
        onSelected: onSelected,
        onHistoryChange: onHistoryChange,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) =>
    _tapFinder(tester, find.text(label));

Future<void> _tapFinder(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}
