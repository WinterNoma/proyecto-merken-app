import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/design/theme.dart';
import 'package:pulsys/features/events/event_screen.dart';
import 'package:pulsys/features/history/record_history_screen.dart';
import 'package:pulsys/features/records/record_screen.dart';
import 'package:pulsys/l10n/generated/app_localizations.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_journal_api.dart';
import '../fakes/fake_pulsys_api.dart';

const _submit = 'manual-submit';
const _helpNotice =
    'Pulsys saves this request on this device only. Ground delivery is unavailable.';

void main() {
  testWidgets('sleep requires its UTC window and sends the chosen quality', (
    tester,
  ) async {
    _useCompactPhone(tester);
    final journal = FakeJournalApi();
    await _open(
      tester,
      RecordScreen(
        api: FakePulsysApi(journal: journal),
        indicator: Indicator.sleep,
      ),
      textScale: 2,
    );
    final semantics = tester.ensureSemantics();
    try {
      final hours = find.descendant(
        of: _key('record-primary'),
        matching: find.byType(EditableText),
      );
      expect(tester.getSemantics(hours).label, contains('Sleep (h)'));
    } finally {
      semantics.dispose();
    }
    await _tap(tester, _submit);
    expect(journal.preparedRecords, isEmpty);
    _expectFocusedError(tester, 'record-primary', 'Enter a number.');

    await _enter(tester, 'record-primary', '7,25');
    await _tap(tester, _submit);
    expect(journal.preparedRecords, isEmpty);
    expect(find.text('Enter a valid UTC time.'), findsNWidgets(2));
    _expectFocusedError(
      tester,
      'record-sleep-start',
      'Enter a valid UTC time.',
    );

    await _enter(tester, 'record-sleep-start', '2026-03-10 22:00:15.125');
    await _enter(tester, 'record-sleep-end', '2026-03-11 06:30');
    await _tap(tester, 'record-sleep-quality');
    await tester.tap(find.text('Good').last);
    await tester.pumpAndSettle();
    final note = 'Synthetic fixed note. ' * 75;
    await _enter(tester, 'record-note', note);
    await _tap(tester, _submit);

    final sleep = journal.preparedRecords.single.value as SleepValue;
    expect(sleep.hours, 7.25);
    expect(sleep.quality, SleepQuality.good);
    expect(sleep.windowStartUtc, DateTime.utc(2026, 3, 10, 22, 0, 15, 125));
    expect(sleep.windowEndUtc, DateTime.utc(2026, 3, 11, 6, 30));
    expect(find.text('Saved locally'), findsOneWidget);
    expect(journal.preparedRecords.single.note, note);
    await _expectScrollableEntryText(tester, note);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rejects 256 as a mood score before any narrowing', (
    tester,
  ) async {
    final journal = FakeJournalApi();
    await _openRecord(tester, journal, Indicator.mood);
    await _enter(tester, 'record-primary', '256');
    await _tap(tester, _submit);
    expect(journal.preparedRecords, isEmpty);
    expect(find.text('Enter a whole number from 0 to 10.'), findsOneWidget);

    await _enter(tester, 'record-primary', '0');
    await _tap(tester, _submit);
    expect((journal.preparedRecords.single.value as MoodValue).score, 0);
  });

  testWidgets('symptom correction keeps the series, original UTC and note', (
    tester,
  ) async {
    final original = RecordPoint(
      recordId: 'symptom-fixture',
      rootId: 'symptom-fixture',
      value: const SymptomValue(
        bodyZone: BodyZone.leftFoot,
        score: 8,
        description: 'Synthetic description',
      ),
      note: '  Synthetic note  ',
      source: RecordSource.form,
      measuredAtUtc: DateTime.utc(2026, 1, 10, 12, 5, 27, 509),
      loggedAtUtc: DateTime.utc(2026, 1, 10, 12, 5, 29),
      isDemo: false,
      effective: true,
      futureTimestamp: false,
    );
    final journal = FakeJournalApi(records: [original]);
    await _open(
      tester,
      RecordScreen(
        api: FakePulsysApi(journal: journal),
        indicator: Indicator.symptom,
        initialZone: BodyZone.head,
        correction: original,
      ),
    );
    final zone = find.descendant(
      of: _key('record-zone'),
      matching: find.byType(DropdownButtonFormField<BodyZone>),
    );
    expect(
      tester.widget<DropdownButtonFormField<BodyZone>>(zone).initialValue,
      BodyZone.leftFoot,
    );
    expect(
      tester.widget<DropdownButtonFormField<BodyZone>>(zone).onChanged,
      isNull,
    );
    await _enter(tester, 'record-primary', '10');
    await _tap(tester, _submit);

    final input = journal.preparedRecords.single;
    final value = input.value as SymptomValue;
    expect(input.replaces, original.recordId);
    expect(input.measuredAtUtc, original.measuredAtUtc);
    expect(input.note, original.note);
    expect(value.bodyZone, BodyZone.leftFoot);
    expect(value.description, 'Synthetic description');
    expect(value.score, 10);
  });

  for (final newTime in [null, '2026-01-10 12:06:08.329']) {
    final keepsObservation = newTime == null;
    testWidgets(
      'temperature correction ${keepsObservation ? 'keeps the capture time' : 'uses a new measurement time'}',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1050);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        final observedAt = DateTime.utc(2026, 1, 10, 12, 5, 27, 509);
        final now = DateTime.utc(2026, 1, 10, 14);
        final original = RecordPoint(
          recordId: 'observed-temperature',
          rootId: 'observed-temperature',
          value: const BodyTemperatureValue(celsius: 36),
          source: RecordSource.simulatedFeed,
          measuredAtUtc: observedAt,
          loggedAtUtc: observedAt,
          isDemo: true,
          effective: true,
          futureTimestamp: false,
        );
        final journal = FakeJournalApi(records: [original], clock: () => now);
        await _open(
          tester,
          RecordHistoryScreen(
            api: FakePulsysApi(journal: journal),
            indicator: Indicator.bodyTemperature,
            clock: () => now,
          ),
        );
        await _tap(tester, 'record-history-reading-observed-temperature');
        await _tapText(tester, 'Correct reading');
        expect(
          find.text('Original observation time · 2026-01-10 12:05:27.509 UTC'),
          findsOneWidget,
        );
        expect(
          find.text('New measurement time (UTC, optional)'),
          findsOneWidget,
        );
        expect(
          find.text('Leave blank to keep the original observation time.'),
          findsOneWidget,
        );
        if (newTime != null) await _enter(tester, 'record-time', newTime);
        await _enter(tester, 'record-primary', '37');
        await _tap(tester, _submit);

        final expectedAt = keepsObservation
            ? observedAt
            : DateTime.utc(2026, 1, 10, 12, 6, 8, 329);
        expect(journal.preparedRecords.single.measuredAtUtc, expectedAt);
        final receiptLabel = keepsObservation
            ? 'Observed 2026-01-10 12:05:27.509 UTC'
            : 'Measured · 2026-01-10 12:06:08.329 UTC';
        expect(find.text(receiptLabel), findsOneWidget);
        expect(
          tester.getSemantics(find.text(receiptLabel)).label,
          contains(receiptLabel),
        );
        semantics.dispose();

        await _tapText(tester, 'Done');
        final row = _key('record-history-reading-fake-record-1');
        await tester.ensureVisible(row);
        expect(
          find.descendant(
            of: row,
            matching: find.text(keepsObservation ? 'Observed' : 'Measured'),
          ),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'event protects a draft and asks before replacing DEMO at 320 dp',
    (tester) async {
      _useCompactPhone(tester);
      final journal = FakeJournalApi(events: [_demoEvent()]);
      await _open(
        tester,
        EventScreen(
          api: FakePulsysApi(journal: journal),
          kind: EventKind.needHelp,
        ),
        textScale: 2,
      );
      expect(find.text(_helpNotice).hitTestable(), findsOneWidget);
      final message = 'Synthetic help message. ' * 75;
      await _enter(tester, 'event-message', message);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard this draft?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      await _tap(tester, _submit);

      expect(find.text('Review event'), findsOneWidget);
      expect(find.text(_helpNotice), findsOneWidget);
      await _expectScrollableEntryText(tester, message);
      expect(
        find.text('Saving real data will remove the demo data.'),
        findsOneWidget,
      );
      expect(journal.confirmedActions.single.approved, isFalse);
      expect((await journal.listEvents()).single.isDemo, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Review event'), findsOneWidget);
      await _tap(tester, 'manual-confirm');

      expect(find.text('Saved locally'), findsOneWidget);
      expect(
        find.text('Synchronization pending. Ground receipt is not confirmed.'),
        findsOneWidget,
      );
      final event = (await journal.listEvents()).single;
      expect(event.isDemo, isFalse);
      expect(event.message, message);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('an earlier event receipt does not consume a new reading draft', (
    tester,
  ) async {
    final journal = _ConcurrentEventJournal();
    await _openRecord(tester, journal, Indicator.glucose);
    await _enter(tester, 'record-primary', '91,25');
    await _tap(tester, _submit);

    expect(find.text('Review an earlier entry'), findsOneWidget);
    expect(find.text('Synthetic earlier event'), findsOneWidget);
    await _tap(tester, 'manual-confirm');
    expect(find.text('Receipt for an earlier entry'), findsOneWidget);
    expect(
      await journal.listRecords(RecordQuery(indicator: Indicator.glucose)),
      isEmpty,
    );
    final continueButton = find.text('Continue to form');
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();

    final editable = find.descendant(
      of: _key('record-primary'),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(editable).controller.text, '91,25');
    await _tap(tester, _submit);
    expect(find.text('Receipt for an earlier entry'), findsNothing);
    expect(find.text('Saved locally'), findsOneWidget);
    expect((journal.preparedRecords.last.value as GlucoseValue).mgDl, 91.25);
  });

  testWidgets('opens Pulse over an uncertain save and resumes the same entry', (
    tester,
  ) async {
    final journal = _PulseDuringManualRetryJournal();
    final api = FakePulsysApi(journal: journal);
    journal.hasPendingPulse = () => api.recovery is RecoveredPulse;
    await _open(tester, RecordScreen(api: api, indicator: Indicator.glucose));
    await _enter(tester, 'record-primary', '91,25');
    await _enter(tester, 'record-note', 'Synthetic draft to preserve');
    await _tap(tester, _submit);

    api.recovery = RecoveredPulse(
      PreparedPulse(
        key: 'earlier-pulse',
        bpm: Bpm(72),
        measuredAtUtc: DateTime.utc(2026),
        target: const LocalPulseTarget(storeId: 'fake-store-1'),
        warnings: const [],
        confirmation: PulseConfirmation.requiredReview,
      ),
    );
    await _tapText(tester, 'Retry save');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(RecordScreen), findsOneWidget);
    expect(find.text('Open Pulse'), findsOneWidget);
    await _tapText(tester, 'Open Pulse');
    expect(find.text('Confirm pulse reading?'), findsOneWidget);
    await _tapText(tester, 'Cancel');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await _tapText(tester, 'Retry save');

    expect(find.text('Saved locally'), findsOneWidget);
    final saved = await journal.listRecords(
      RecordQuery(indicator: Indicator.glucose),
    );
    expect(saved.single.note, 'Synthetic draft to preserve');
    expect((saved.single.value as GlucoseValue).mgDl, 91.25);
    expect(journal.preparedRecords, hasLength(1));
    expect(journal.attempts, hasLength(3));
    expect(journal.attempts.toSet(), {journal.preparedRecords.single.key});
    expect(journal.cancelledActions, isEmpty);
  });

  testWidgets('reports an earlier definitive rejection and opens the form', (
    tester,
  ) async {
    final journal = _OneShotRecoveryJournal(
      const RecoveryBlocked.rejected(
        ApiError(code: ApiErrorCodes.invalidValue, message: 'Fixture'),
      ),
    );
    await _openRecord(tester, journal, Indicator.glucose);

    expect(
      find.text('The local store rejected the earlier entry.'),
      findsOneWidget,
    );
    expect(find.text('Saved locally'), findsNothing);
    await _tapText(tester, 'Continue to form');
    await _enter(tester, 'record-primary', '97');
    await _tap(tester, _submit);

    expect(find.text('Saved locally'), findsOneWidget);
    expect(journal.preparedRecords, hasLength(1));
  });

  testWidgets('keeps a retained invalid action blocked during recovery', (
    tester,
  ) async {
    final journal = FakeJournalApi()
      ..recovery = const RecoveryBlocked(
        ApiError(code: ApiErrorCodes.invalidValue, message: 'Fixture'),
      );
    await _openRecord(tester, journal, Indicator.glucose);

    expect(find.text('Retry recovery'), findsOneWidget);
    expect(find.text('Continue to form'), findsNothing);
    expect(_key(_submit), findsNothing);
  });
}

void _useCompactPhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 568);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _expectFocusedError(WidgetTester tester, String key, String error) {
  final field = _key(key);
  final editable = find.descendant(
    of: field,
    matching: find.byType(EditableText),
  );
  final message = find.descendant(of: field, matching: find.text(error));
  expect(message.hitTestable(), findsOneWidget);
  expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
}

Future<void> _expectScrollableEntryText(
  WidgetTester tester,
  String content,
) async {
  final panels = find.ancestor(
    of: find.text(content),
    matching: find.byType(Scrollable),
  );
  expect(panels, findsNWidgets(2));
  final inner = panels.first;
  final position = tester.state<ScrollableState>(inner).position;
  expect(position.maxScrollExtent, greaterThan(0));
  await tester.ensureVisible(inner);
  await tester.drag(inner, const Offset(0, -120));
  await tester.pumpAndSettle();
  expect(position.pixels, greaterThan(0));
}

Future<void> _openRecord(
  WidgetTester tester,
  FakeJournalApi journal,
  Indicator indicator,
) => _open(
  tester,
  RecordScreen(
    api: FakePulsysApi(journal: journal),
    indicator: indicator,
  ),
);

Future<void> _open(
  WidgetTester tester,
  Widget screen, {
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: PulsysTheme.dark(reducedMotion: true),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => unawaited(
                Navigator.of(
                  context,
                ).push<void>(MaterialPageRoute<void>(builder: (_) => screen)),
              ),
              child: const Text('Open form fixture'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open form fixture'));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey<String>(key));

Future<void> _tap(WidgetTester tester, String key) async {
  final target = _key(key);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  final target = _key(key);
  await tester.ensureVisible(target);
  await tester.enterText(target, text);
  await tester.pumpAndSettle();
}

EventPoint _demoEvent() => EventPoint(
  eventId: 'event-demo-fixture',
  kind: EventKind.feelingReport,
  certainty: Certainty.symptom,
  priority: EventPriority.normal,
  occurredAtUtc: DateTime.utc(2026),
  loggedAtUtc: DateTime.utc(2026),
  isDemo: true,
  state: EventState.localOnly,
);

final class _ConcurrentEventJournal extends FakeJournalApi {
  bool _injected = false;

  @override
  Future<ManualOutcome> confirmAction(
    PreparedAction action, {
    bool approved = false,
  }) async {
    if (action.content is RecordContent && !_injected) {
      _injected = true;
      recovery = RecoveredReview(
        PreparedAction(
          key: 'earlier-event',
          atUtc: DateTime.utc(2026),
          content: const EventContent(
            kind: EventKind.feelingReport,
            message: 'Synthetic earlier event',
          ),
          target: const LocalPulseTarget(storeId: 'fake-journal'),
          warnings: const [],
          confirmation: PulseConfirmation.requiredReview,
        ),
      );
      throw const ApiError(
        code: ApiErrorCodes.pendingAction,
        message: 'Fixture',
      );
    }
    return super.confirmAction(action, approved: approved);
  }
}

final class _PulseDuringManualRetryJournal extends FakeJournalApi {
  late final bool Function() hasPendingPulse;
  final attempts = <String>[];
  static const _blocked = ApiError(
    code: ApiErrorCodes.pendingPulse,
    message: 'Fixture',
  );

  @override
  Future<ManualOutcome> confirmAction(
    PreparedAction action, {
    bool approved = false,
  }) async {
    attempts.add(action.key);
    if (attempts.length == 1) {
      throw const ApiError(
        code: ApiErrorCodes.storageError,
        message: 'Fixture',
      );
    }
    if (hasPendingPulse()) {
      throw _blocked;
    }
    return super.confirmAction(action, approved: approved);
  }

  @override
  Future<ManualRecovery> recoverAction() async => hasPendingPulse()
      ? const RecoveryBlocked(_blocked)
      : await super.recoverAction();
}

final class _OneShotRecoveryJournal extends FakeJournalApi {
  _OneShotRecoveryJournal(this._firstResult);

  final ManualRecovery _firstResult;
  bool _reported = false;

  @override
  Future<ManualRecovery> recoverAction() async {
    if (!_reported) {
      _reported = true;
      return _firstResult;
    }
    return super.recoverAction();
  }
}
