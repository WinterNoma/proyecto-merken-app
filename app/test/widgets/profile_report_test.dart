import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/design/theme.dart';
import 'package:pulsys/features/crew/profile_screen.dart';
import 'package:pulsys/features/events/event_history_screen.dart';
import 'package:pulsys/features/events/event_screen.dart';
import 'package:pulsys/features/reports/report_screen.dart';
import 'package:pulsys/l10n/generated/app_localizations.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_journal_api.dart';
import '../fakes/fake_pulsys_api.dart';

void main() {
  testWidgets('confirms replacement and removal before mutating DEMO data', (
    tester,
  ) async {
    final journal = _ProfileJournal();
    final api = FakePulsysApi(journal: journal, initialOverview: _overview());
    var historyChanges = 0;
    journal.onLoad = () =>
        api.setOverview(_overview(name: 'Simulated Alex', isDemo: true));
    journal.onClear = () => api.setOverview(_overview());
    await _mount(
      tester,
      ProfileScreen(api: api, onHistoryChange: () => historyChanges++),
      viewport: const Size(320, 568),
    );

    final noIdentity = find.text('No crew identity is saved on this device.');
    expect(noIdentity, findsOneWidget);
    expect(find.text('Other crew members'), findsNothing);
    expect(historyChanges, 0);
    await _tap(tester, 'Routine');
    expect(journal.loadedScenarios, [DemoScenario.routine]);
    expect(historyChanges, 1);
    expect(find.text('Simulated Alex'), findsOneWidget);
    expect(find.text('Origin: DEMO'), findsOneWidget);

    await _tap(tester, 'Persistent change');
    expect(find.text('Replace the current DEMO scenario?'), findsOneWidget);
    await _tap(tester, 'Cancel');
    expect(journal.loadedScenarios, [DemoScenario.routine]);
    expect(historyChanges, 1);

    await _tap(tester, 'Alarm event');
    await _tap(tester, 'Replace DEMO');
    expect(journal.loadedScenarios, [
      DemoScenario.routine,
      DemoScenario.alarmEvent,
    ]);
    expect(historyChanges, 2);
    expect(find.text('DEMO scenario loaded.'), findsOneWidget);
    await _tap(tester, 'Remove DEMO data');
    expect(journal.clearDemoCalls, 0);
    expect(historyChanges, 2);
    await _tap(tester, 'Remove DEMO data');
    expect(journal.clearDemoCalls, 1);
    expect(historyChanges, 3);
    expect(api.zoneStatusCalls, 4);
    expect(find.text('DEMO data removed.'), findsOneWidget);
    expect(find.text('Simulated Alex'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('distinguishes real-data rejection from an operation failure', (
    tester,
  ) async {
    final journal = _ProfileJournal();
    final api = FakePulsysApi(journal: journal, initialOverview: _overview());
    var historyChanges = 0;
    var openedCrew = 0;
    await _mount(
      tester,
      ProfileScreen(
        api: api,
        onHistoryChange: () => historyChanges++,
        onOpenCrew: () async {
          openedCrew++;
        },
      ),
    );
    await _tap(tester, 'Other crew members');
    expect(openedCrew, 1);

    journal.loadError = const ApiError(
      code: ApiErrorCodes.storageError,
      message: 'fixture',
    );
    await _tap(tester, 'Routine');
    expect(find.text('The DEMO scenario could not be loaded.'), findsOneWidget);
    expect(historyChanges, 1);

    journal.onLoad = () =>
        api.setOverview(_overview(name: 'Alex Rowe', canLoadDemo: false));
    journal.loadError = const ApiError(
      code: 'real_data_present',
      message: 'fixture',
    );
    await _tap(tester, 'Persistent change');
    expect(historyChanges, 2);
    expect(find.text('Alex Rowe'), findsOneWidget);
    expect(find.text('Origin: Local profile'), findsOneWidget);
    expect(
      find.text(
        'DEMO scenarios are unavailable while real data is stored on this device.',
      ),
      findsOneWidget,
    );
    final routine = find.widgetWithText(OutlinedButton, 'Routine');
    expect(tester.widget<OutlinedButton>(routine).onPressed, isNull);
    expect(find.text('Remove DEMO data'), findsNothing);
  });

  testWidgets('shows report evidence and exports telemetry only after opt-in', (
    tester,
  ) async {
    final journal = FakeJournalApi(clock: () => _now);
    final api = FakePulsysApi(
      journal: journal,
      initialOverview: _reportOverview(),
    );
    await _mount(
      tester,
      ProfileScreen(api: api),
      viewport: const Size(320, 568),
    );
    await _tap(tester, 'Report');
    expect(find.byType(ReportScreen), findsOneWidget);
    expect(find.text('Overall assessment: Alarm'), findsOneWidget);
    expect(find.text('Latest recorded value: 72 bpm'), findsOneWidget);
    expect(find.text('Reading time: 2026-12-13 22:15:00 UTC'), findsOneWidget);
    expect(find.text('Reading time: 2026-12-13 22:16:00 UTC'), findsOneWidget);
    expect(find.textContaining('Measured:'), findsNothing);
    expect(find.text('Occurred: 2026-12-13 22:15:00 UTC'), findsOneWidget);
    expect(
      find.textContaining('Demo rule, not medical advice.'),
      findsOneWidget,
    );
    final source = find.textContaining('flight.ref');
    expect(source, findsOneWidget);
    await tester.ensureVisible(source);
    await tester.pumpAndSettle();
    expect(source.hitTestable(), findsOneWidget);

    await _tap(tester, 'Export JSON');
    expect(journal.exportTelemetryRequests, [false]);
    expect(find.text('JSON report saved on this device.'), findsOneWidget);
    expect(
      find.bySemanticsLabel('JSON report saved on this device.'),
      findsOneWidget,
    );
    expect(
      find.text('fake-pulsys-report.json', findRichText: true),
      findsOneWidget,
    );
    expect(journal.copyRequests, isEmpty);
    journal.copyResult = ExportCopyResult.cancelled;
    await _tap(tester, 'Save a copy…');
    expect(find.textContaining('Copy cancelled.'), findsOneWidget);
    journal.copyError = const ApiError(
      code: ApiErrorCodes.storageError,
      message: 'Synthetic copy failure',
    );
    await _tap(tester, 'Save a copy…');
    expect(find.textContaining('Copy not confirmed.'), findsOneWidget);
    journal.copyError = null;
    journal.copyResult = ExportCopyResult.saved;
    await _tap(tester, 'Save a copy…');
    expect(find.text('Copy saved.'), findsOneWidget);
    expect(journal.copyRequests.toSet().single.path, 'fake-pulsys-report.json');
    await _tap(tester, 'Include telemetry');
    expect(find.text('Save a copy…'), findsNothing);
    await _tap(tester, 'Export JSON');
    expect(journal.exportTelemetryRequests, [false, true]);
    expect(find.text('Copy saved.'), findsNothing);
    await _tap(tester, 'Include telemetry');
    expect(find.text('Save a copy…'), findsNothing);
    expect(find.text('JSON report saved on this device.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'groups urgent events, distinguishes ground receipt, and opens both event forms',
    (tester) async {
      final journal = FakeJournalApi(
        events: [
          _event(
            id: 'urgent-1',
            kind: EventKind.needHelp,
            priority: EventPriority.urgent,
          ),
          _event(
            id: 'normal-1',
            kind: EventKind.feelingReport,
            priority: EventPriority.normal,
            isDemo: true,
          ),
        ],
      );
      final api = FakePulsysApi(journal: journal, initialOverview: _overview());
      await _mount(tester, ProfileScreen(api: api));
      await _tap(tester, 'Event history');
      expect(find.byType(EventHistoryScreen), findsOneWidget);
      expect(journal.eventLimits, [100]);
      expect(find.text('Urgent events').hitTestable(), findsOneWidget);
      expect(find.text('Ground receipt is not confirmed.'), findsOneWidget);
      await _scrollEventHistory(tester, 'Other events', delta: 180);
      await _scrollEventHistory(tester, 'DEMO', delta: 180);
      expect(find.text('DEMO').hitTestable(), findsOneWidget);
      await _scrollEventHistory(tester, 'Help request', delta: -180);
      await _tap(tester, 'Help request');
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Ground receipt is not confirmed.'),
        ),
        findsOneWidget,
      );
      expect(find.text('Body zone: Left foot'), findsOneWidget);
      expect(find.text('Fixture event note'), findsOneWidget);
      expect(find.text('Synchronization failed'), findsOneWidget);
      await _tap(tester, 'Close');

      await _scrollEventHistory(tester, 'Record how you feel', delta: -180);
      await _tap(tester, 'Record how you feel');
      expect(
        tester.widget<EventScreen>(find.byType(EventScreen)).kind,
        EventKind.feelingReport,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(journal.eventLimits, [100, 100]);
      await _scrollEventHistory(tester, 'Need help', delta: -180);
      await _tap(tester, 'Need help');
      expect(
        tester.widget<EventScreen>(find.byType(EventScreen)).kind,
        EventKind.needHelp,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('refreshes delayed events when an uncertain help save resolves', (
    tester,
  ) async {
    final journal = _GatedEventJournal();
    final api = FakePulsysApi(journal: journal);
    var historyChanges = 0;
    await _mount(
      tester,
      ProfileScreen(api: api, onHistoryChange: () => historyChanges++),
    );
    await _tap(tester, 'Event history');
    expect(journal.eventLimits, [100]);

    await _tap(tester, 'Need help');
    await _tap(tester, 'Review event');
    expect(historyChanges, 0);
    await _tap(tester, 'Confirm and save');
    expect(find.text('Retry save'), findsOneWidget);
    expect(historyChanges, 1);
    await _tap(tester, 'Retry save');
    const eventId = 'fake-event-1';
    expect(find.text('Local receipt ID $eventId'), findsOneWidget);
    expect(historyChanges, 2);
    await _tap(tester, 'Done');
    expect(journal.eventLimits, [100]);

    journal.releaseFirstRead.complete();
    await tester.pumpAndSettle();
    expect(journal.eventLimits, [100, 100]);
    await _scrollEventHistory(tester, 'Help request', delta: 180);
    expect(find.byKey(const ValueKey(eventId)), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(historyChanges, 2);
  });

  testWidgets('refreshes a delayed profile read on return from event history', (
    tester,
  ) async {
    const pendingPulse = ApiError(
      code: ApiErrorCodes.pendingPulse,
      message: 'Synthetic pending pulse',
    );
    final journal = _ProfileJournal()
      ..recovery = const RecoveryBlocked(pendingPulse)
      ..clearError = pendingPulse;
    final inner = FakePulsysApi(
      journal: journal,
      initialOverview: _overview(name: 'Previous crew'),
    );
    final api = _GatedProfileApi(inner);
    var historyChanges = 0;
    await _mount(
      tester,
      ProfileScreen(api: api, onHistoryChange: () => historyChanges++),
    );
    expect(inner.zoneStatusCalls, 1);

    await _tap(tester, 'Event history');
    await _tap(tester, 'Record how you feel');
    expect(find.text('Open Pulse'), findsOneWidget);
    expect(historyChanges, 0);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(journal.confirmedActions, isEmpty);

    inner.setOverview(_overview(name: 'Current crew', isDemo: true));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(inner.zoneStatusCalls, 1);

    api.releaseFirstRead.complete();
    await tester.pumpAndSettle();
    expect(inner.zoneStatusCalls, 2);
    expect(find.text('Current crew'), findsOneWidget);
    expect(historyChanges, 0);

    await _tap(tester, 'Remove DEMO data');
    await _tap(tester, 'Remove DEMO data');
    expect(find.text('DEMO data could not be removed.'), findsOneWidget);
    expect(journal.clearDemoCalls, 0);
    expect(historyChanges, 0);
  });
}

Future<void> _mount(
  WidgetTester tester,
  Widget page, {
  Size viewport = const Size(320, 880),
}) async {
  tester.view.physicalSize = viewport;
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
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _scrollEventHistory(
  WidgetTester tester,
  String label, {
  required double delta,
}) async {
  await tester.scrollUntilVisible(
    find.text(label),
    delta,
    scrollable: find.descendant(
      of: find.byType(EventHistoryScreen),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
}

final _now = DateTime.utc(2026, 12, 13, 22, 30);
final _occurredAt = DateTime.utc(2026, 12, 13, 22, 15);

HealthOverview _overview({
  String? name,
  bool isDemo = false,
  bool canLoadDemo = true,
}) => HealthOverview(
  evaluatedAtUtc: _now,
  status: EvaluationStatus.notEvaluated,
  escalation: EscalationLevel.continueReading,
  worst: const [],
  pending: 0,
  failed: 0,
  profile: LocalProfile(
    identity: name == null
        ? null
        : CrewIdentity(displayName: name, astronautId: 'fixture-crew'),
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

HealthOverview _reportOverview() => HealthOverview(
  evaluatedAtUtc: _now,
  status: EvaluationStatus.alarm,
  escalation: EscalationLevel.urgent,
  worst: const [EventCause(EventKind.needHelp)],
  pending: 0,
  failed: 0,
  profile: _overview(isDemo: true).profile,
  isDemo: true,
  canLoadDemo: true,
  indicators: [
    HealthEvaluation(
      cause: const IndicatorCause(Indicator.heartRate),
      status: EvaluationStatus.stable,
      persistent: false,
      escalation: EscalationLevel.continueReading,
      evaluatedAtUtc: _now,
      latestMeasuredAtUtc: _occurredAt,
      ruleId: 'fixture-pulse',
      ruleVersion: '1',
      sourceKind: SourceKind.published,
      sourceRef: 'flight.ref',
      coreVersion: 'core-fixture',
      summary: 'No change detected.',
      inputRecordIds: const ['fixture-record'],
      inputEventIds: const [],
      latestValue: const HeartRateValue(bpm: 72),
      historyCount: 4,
      historyNeeded: 4,
    ),
  ],
  context: [
    ContextReading(
      indicator: Indicator.distanceFromEarth,
      latestValue: const DistanceFromEarthValue(km: 420),
      latestMeasuredAtUtc: _occurredAt.add(const Duration(minutes: 1)),
      inputRecordIds: const ['fixture-distance'],
    ),
  ],
  symptoms: const [],
  alerts: [
    HealthEvaluation(
      cause: const EventCause(EventKind.needHelp),
      status: EvaluationStatus.alarm,
      persistent: true,
      escalation: EscalationLevel.urgent,
      evaluatedAtUtc: _now,
      eventOccurredAtUtc: _occurredAt,
      ruleId: 'fixture-alert',
      ruleVersion: '1',
      sourceKind: SourceKind.demoHeuristic,
      coreVersion: 'core-fixture',
      summary: 'Fixture help request.',
      inputRecordIds: const [],
      inputEventIds: const ['fixture-event'],
      historyCount: 0,
      historyNeeded: 0,
    ),
  ],
);

EventPoint _event({
  required String id,
  required EventKind kind,
  required EventPriority priority,
  bool isDemo = false,
}) => EventPoint(
  eventId: id,
  kind: kind,
  certainty: Certainty.symptom,
  priority: priority,
  message: 'Fixture event note',
  bodyZone: BodyZone.leftFoot,
  occurredAtUtc: isDemo ? _now : _occurredAt,
  loggedAtUtc: _now,
  isDemo: isDemo,
  state: isDemo ? EventState.localOnly : EventState.failed,
);

class _ProfileJournal extends FakeJournalApi {
  VoidCallback? onLoad;
  VoidCallback? onClear;
  ApiError? loadError;
  ApiError? clearError;

  @override
  Future<void> loadScenario(DemoScenario scenario) async {
    onLoad?.call();
    if (loadError case final ApiError error) throw error;
    await super.loadScenario(scenario);
  }

  @override
  Future<void> clearDemo() async {
    if (clearError case final ApiError error) throw error;
    await super.clearDemo();
    onClear?.call();
  }
}

class _GatedEventJournal extends FakeJournalApi {
  _GatedEventJournal() : super(clock: () => _now);

  final releaseFirstRead = Completer<void>();
  var _lostSaveReply = false;

  @override
  Future<ManualOutcome> confirmAction(
    PreparedAction action, {
    bool approved = false,
  }) async {
    final outcome = await super.confirmAction(action, approved: approved);
    if (approved && !_lostSaveReply) {
      _lostSaveReply = true;
      throw const ApiError(
        code: ApiErrorCodes.storageError,
        message: 'Synthetic lost save response',
      );
    }
    return outcome;
  }

  @override
  Future<List<EventPoint>> listEvents({int limit = 100}) async {
    final first = eventLimits.isEmpty;
    final captured = await super.listEvents(limit: limit);
    if (first) await releaseFirstRead.future;
    return captured;
  }
}

class _GatedProfileApi implements PulsysApi {
  _GatedProfileApi(this._inner);

  final FakePulsysApi _inner;
  final releaseFirstRead = Completer<void>();

  @override
  JournalApi get journal => _inner.journal;

  @override
  Future<ZoneSnapshot> zoneStatus() async {
    final first = _inner.zoneStatusCalls == 0;
    final captured = await _inner.zoneStatus();
    if (first) await releaseFirstRead.future;
    return captured;
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
