import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pulsys/features/pulse/pulse_screen.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_pulsys_api.dart';
import '../support/pulse_app.dart';

Future<void> _scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

void _useLargeTextViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Finder _editableText(Finder field) =>
    find.descendant(of: field, matching: find.byType(EditableText));

void _expectVisibleFieldError(
  WidgetTester tester,
  Finder field,
  String message,
) {
  expect(
    tester.widget<EditableText>(_editableText(field)).focusNode.hasFocus,
    isTrue,
  );
  final error = find.text(message);
  expect(error, findsOneWidget);
  expect(
    error.hitTestable(),
    findsOneWidget,
    reason: 'Field ${tester.getRect(field)} and error ${tester.getRect(error)}',
  );
}

void main() {
  const bpmFieldKey = ValueKey<String>('pulse-bpm-field');
  const timeFieldKey = ValueKey<String>('pulse-time-field');
  const noteFieldKey = ValueKey<String>('pulse-note-field');
  const saveButtonKey = ValueKey<String>('pulse-save-button');

  testWidgets('saves a normal pulse and refreshes history', (
    WidgetTester tester,
  ) async {
    final previous = DateTime.utc(2026, 11, 18, 14, 30, 12, 397);
    final api = FakePulsysApi(
      clock: () => DateTime.utc(2026, 11, 18, 14, 30, 12, 789),
      initialHistory: [
        PulsePoint(
          recordId: 'previous',
          rootId: 'previous',
          bpm: Bpm(71),
          source: RecordSource.form,
          measuredAtUtc: previous,
          loggedAtUtc: previous,
          isDemo: false,
        ),
      ],
    );

    await tester.pumpWidget(pulseTestApp(api));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(bpmFieldKey), '72');
    await tester.enterText(find.byKey(noteFieldKey), 'Resting');
    await _scrollAndTap(tester, find.byKey(saveButtonKey));
    await tester.pumpAndSettle();

    expect(api.preparedInputs, hasLength(1));
    expect(api.preparedInputs.single.bpm, Bpm(72));
    expect(api.preparedInputs.single.note, 'Resting');
    expect(api.confirmedActions, hasLength(1));
    expect(api.confirmedActions.single.key, api.preparedInputs.single.key);

    expect(find.text('Saved locally'), findsOneWidget);
    expect(
      find.text('Synchronization pending. Ground receipt is not confirmed.'),
      findsOneWidget,
    );
    expect(find.text('72 bpm'), findsOneWidget);
    expect(find.text('2026-11-18 14:30:12.397 UTC'), findsOneWidget);
    expect(find.text('2026-11-18 14:30:12.789 UTC'), findsOneWidget);
  });

  testWidgets(
    'warning requires confirmation and does not save until confirmed',
    (WidgetTester tester) async {
      final api = FakePulsysApi();
      api.enqueuePrepareWarnings(const <PulseWarning>[
        PulseWarning(
          code: PulseWarning.unusualValue,
          ruleId: 'plaus.heart_rate',
        ),
      ]);

      await tester.pumpWidget(pulseTestApp(api));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(bpmFieldKey), '201');
      await _scrollAndTap(tester, find.byKey(saveButtonKey));
      await tester.pumpAndSettle();

      expect(find.text('Confirm pulse reading?'), findsOneWidget);
      expect(
        find.text('This pulse value is outside the typical range.'),
        findsOneWidget,
      );
      expect(api.historySnapshot, isEmpty);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm pulse reading?'), findsNothing);
      expect(api.historySnapshot, isEmpty);
      expect(find.text('Saved locally'), findsNothing);

      api.enqueuePrepareWarnings(const <PulseWarning>[
        PulseWarning(
          code: PulseWarning.unusualValue,
          ruleId: 'plaus.heart_rate',
        ),
      ]);

      await _scrollAndTap(tester, find.byKey(saveButtonKey));
      await tester.pumpAndSettle();
      expect(find.text('Confirm pulse reading?'), findsOneWidget);

      await tester.tap(find.text('Confirm and save'));
      await tester.pumpAndSettle();

      expect(api.historySnapshot, hasLength(1));
      expect(api.historySnapshot.single.bpm, Bpm(201));
      expect(api.confirmedActions, hasLength(3));
      expect(api.confirmedActions[1].key, api.confirmedActions[2].key);
      expect(api.confirmedActions[1].approved, isFalse);
      expect(api.confirmedActions[2].approved, isTrue);
      expect(find.text('Saved locally'), findsOneWidget);
    },
  );

  testWidgets('retries with the same key without creating duplicates', (
    WidgetTester tester,
  ) async {
    final api = FakePulsysApi();
    api.enqueueConfirmError(
      const ApiError(
        code: ApiErrorCodes.storageError,
        message: 'Simulated lost response after save',
      ),
      saveBeforeThrowing: true,
    );

    await tester.pumpWidget(pulseTestApp(api));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(bpmFieldKey), '68');
    await _scrollAndTap(tester, find.byKey(saveButtonKey));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('pulse-general-error')),
      findsOneWidget,
    );
    expect(find.text('Saved locally'), findsNothing);
    expect(api.historySnapshot, hasLength(1));

    await _scrollAndTap(tester, find.byKey(saveButtonKey));
    await tester.pumpAndSettle();

    expect(api.confirmedActions, hasLength(2));
    expect(api.confirmedActions[0].key, api.confirmedActions[1].key);
    expect(api.historySnapshot, hasLength(1));
    expect(find.text('Saved locally'), findsOneWidget);
  });

  testWidgets('save focuses the first invalid field and reveals its error', (
    WidgetTester tester,
  ) async {
    _useLargeTextViewport(tester, const Size(320, 568));
    final api = FakePulsysApi();
    final bpm = find.byKey(bpmFieldKey);
    final time = find.byKey(timeFieldKey);
    final save = find.byKey(saveButtonKey);

    await tester.pumpWidget(pulseTestApp(api));
    await tester.pumpAndSettle();
    await tester.ensureVisible(time);
    await tester.enterText(time, 'not-a-date');
    await tester.pumpAndSettle();
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    expect(bpm.hitTestable(), findsNothing);

    await _scrollAndTap(tester, save);
    await tester.pumpAndSettle();
    _expectVisibleFieldError(tester, bpm, 'Enter a pulse in bpm.');
    expect(api.preparedInputs, isEmpty);

    await tester.enterText(bpm, '75');
    await tester.pumpAndSettle();
    await _scrollAndTap(tester, save);
    await tester.pumpAndSettle();
    _expectVisibleFieldError(
      tester,
      time,
      'Enter a valid UTC time (YYYY-MM-DD HH:MM).',
    );
    expect(api.preparedInputs, isEmpty);

    await tester.enterText(time, '');
    await tester.pumpAndSettle();
    api.enqueuePrepareError(
      const ApiError(
        code: ApiErrorCodes.invalidValue,
        field: ApiFields.bpm,
        message: 'Value must be finite and greater than zero',
      ),
    );

    await _scrollAndTap(tester, save);
    await tester.pumpAndSettle();
    _expectVisibleFieldError(tester, bpm, 'Enter a positive number in bpm.');
    expect(api.historySnapshot, isEmpty);
    await tester.enterText(bpm, '76');
    await tester.pumpAndSettle();
    await _scrollAndTap(tester, save);
    await tester.pumpAndSettle();
    expect(api.historySnapshot.single.bpm, Bpm(76));
    expect(find.text('Enter a positive number in bpm.'), findsNothing);
  });

  testWidgets('a long note scrolls in its field and saves after correction', (
    WidgetTester tester,
  ) async {
    _useLargeTextViewport(tester, const Size(320, 568));
    final api = FakePulsysApi();
    final note = find.byKey(noteFieldKey);
    final save = find.byKey(saveButtonKey);
    final editor = _editableText(note);
    final accepted = List.filled(100, 'Resting').join('\n');
    final rejected = List.filled(300, 'Resting').join('\n');

    await tester.pumpWidget(pulseTestApp(api));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(bpmFieldKey), '75');
    await tester.pumpAndSettle();
    await tester.ensureVisible(note);
    await tester.enterText(note, rejected);
    await tester.pumpAndSettle();

    expect(tester.getSize(editor).height, lessThan(200));
    final editorScroll = tester.state<ScrollableState>(
      find.descendant(of: editor, matching: find.byType(Scrollable)),
    );
    expect(editorScroll.position.maxScrollExtent, greaterThan(0));
    await _scrollAndTap(tester, save);
    await tester.pumpAndSettle();
    _expectVisibleFieldError(
      tester,
      note,
      'Note must contain at most 2,000 characters.',
    );
    expect(tester.widget<EditableText>(editor).controller.text, rejected);
    expect(api.preparedInputs, isEmpty);

    await tester.enterText(note, accepted);
    await tester.pumpAndSettle();
    await _scrollAndTap(tester, save);
    await tester.pumpAndSettle();
    expect(api.preparedInputs.single.note, accepted);
    expect(api.historySnapshot.single.note, accepted);
  });

  testWidgets('blocks duplicate submissions while saving', (
    WidgetTester tester,
  ) async {
    final gate = Completer<void>();
    final api = FakePulsysApi()..confirmGate = gate;

    await tester.pumpWidget(pulseTestApp(api));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(bpmFieldKey), '70');
    await _scrollAndTap(tester, find.byKey(saveButtonKey));
    await tester.pump();

    expect(find.text('Saving…'), findsOneWidget);

    await tester.tap(find.byKey(saveButtonKey));
    await tester.pump();

    expect(api.confirmedActions, hasLength(1));

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text('Saved locally'), findsOneWidget);
  });

  testWidgets('retrying an approved replacement recovers its real history', (
    tester,
  ) async {
    final at = DateTime.utc(2026, 11, 18, 12);
    final api =
        FakePulsysApi(
            clock: () => at,
            demoTarget: const DemoTarget(generation: 'sample'),
            initialHistory: [
              PulsePoint(
                recordId: 'demo',
                rootId: 'demo',
                bpm: Bpm(69),
                source: RecordSource.simulationArchive,
                measuredAtUtc: at,
                loggedAtUtc: at,
                isDemo: true,
              ),
            ],
          )
          ..recovery = const PulseRecoveryBlocked(
            ApiError(code: ApiErrorCodes.busy, message: 'Try again'),
          );
    final pending = await api.preparePulse(
      PulseInput(key: 'approved', bpm: Bpm(78)),
    );
    await tester.pumpWidget(pulseTestApp(api));
    await tester.pumpAndSettle();
    expect(find.text('69 bpm'), findsOneWidget);
    expect(api.historyQueries, hasLength(1));
    expect(api.zoneStatusCalls, 1);

    final result = await api.confirmPulse(pending.approve()) as Saved;
    api.recovery = RecoveredReceipt(result.receipt);
    await _scrollAndTap(tester, find.text('Retry recovery'));
    await tester.pumpAndSettle();

    expect(find.text('Saved locally'), findsOneWidget);
    expect(find.text('69 bpm'), findsNothing);
    expect(find.text('DEMO'), findsNothing);
    expect(find.text('78 bpm'), findsOneWidget);
    expect(find.text('Correct reading'), findsOneWidget);
    expect(api.historyQueries, hasLength(2));
    expect(api.zoneStatusCalls, 2);
    expect(api.confirmedActions, hasLength(1));
  });

  const recoveryCases = [
    (
      PulseRecoveryBlocked(
        ApiError(
          code: ApiErrorCodes.unsupportedActionVersion,
          field: 'action.version',
          message: 'Future version',
        ),
      ),
      'A pending reading requires a newer app version. It has been kept on this device.',
      'Retry recovery',
    ),
    (
      PulseRecoveryBlocked(
        ApiError(code: ApiErrorCodes.pendingAction, message: 'Journal pending'),
      ),
      'Review the previous entry before saving another reading.',
      'Retry recovery',
    ),
    (
      PulseRecoveryBlocked.rejected(
        ApiError(code: ApiErrorCodes.invalidValue, message: 'Rejected'),
      ),
      'The local store rejected the earlier pulse reading. No reading was added.',
      'Continue to form',
    ),
  ];
  for (final (recovery, notice, action) in recoveryCases) {
    testWidgets(
      'shows recovery feedback for ${recovery.error.code} and rechecks on action',
      (tester) async {
        final api = FakePulsysApi()..recovery = recovery;
        await tester.pumpWidget(pulseTestApp(api));
        await tester.pumpAndSettle();
        final controller = tester
            .widget<PulseScreen>(find.byType(PulseScreen))
            .controller;
        final save = find.byKey(saveButtonKey);
        expect(find.text(notice), findsOneWidget);
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        expect(api.confirmedActions, isEmpty);

        if (!recovery.rejected) {
          await _scrollAndTap(tester, find.text(action));
          await tester.pumpAndSettle();
          expect(controller.recoveryError?.code, recovery.error.code);
        }

        api.recovery = const NoPendingPulse();
        await _scrollAndTap(tester, find.text(action));
        await tester.pumpAndSettle();
        expect(find.text(notice), findsNothing);
        expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
        expect(api.confirmedActions, isEmpty);
      },
    );
  }

  testWidgets('exposes accessible semantic labels for fields and action', (
    WidgetTester tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      final api = FakePulsysApi();
      await tester.pumpWidget(pulseTestApp(api));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Pulse (bpm)'), findsOneWidget);
      expect(tester.getSemantics(find.byKey(bpmFieldKey)).hint, 'e.g. 72');
      expect(
        find.bySemanticsLabel('Measurement time (UTC, optional)'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Note (optional)'), findsOneWidget);
      await tester.ensureVisible(find.byKey(saveButtonKey));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Save reading'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  for (final size in const [
    Size(320, 568),
    Size(360, 800),
    Size(411, 891),
    Size(430, 932),
  ]) {
    testWidgets('renders form and dialog at 2x on ${size.width} dp', (
      WidgetTester tester,
    ) async {
      _useLargeTextViewport(tester, size);

      final api = FakePulsysApi(
        initialHistory: <PulsePoint>[
          PulsePoint(
            recordId: 'rec-0',
            rootId: 'rec-0',
            bpm: Bpm(66),
            source: RecordSource.form,
            measuredAtUtc: DateTime.utc(2026, 11, 18, 10, 0),
            loggedAtUtc: DateTime.utc(2026, 11, 18, 10, 1),
            isDemo: false,
          ),
        ],
      );
      api.enqueuePrepareWarnings(const <PulseWarning>[
        PulseWarning(
          code: PulseWarning.unusualValue,
          ruleId: 'plaus.heart_rate',
        ),
      ]);

      await tester.pumpWidget(pulseTestApp(api));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byKey(bpmFieldKey), '205');
      await tester.pumpAndSettle();
      final save = find.byKey(saveButtonKey);
      expect(tester.getSize(save).height, greaterThanOrEqualTo(48));
      await _scrollAndTap(tester, save);
      await tester.pumpAndSettle();

      expect(find.text('Confirm pulse reading?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final localScope = find.text(
        'This reading will be saved locally on this device.',
      );
      await tester.ensureVisible(localScope);
      await tester.pumpAndSettle();
      expect(localScope.hitTestable(), findsOneWidget);
      expect(find.text('Save for Local profile'), findsOneWidget);
      expect(find.textContaining('205 bpm · Measured'), findsOneWidget);
      expect(api.historySnapshot, hasLength(1));

      await _scrollAndTap(tester, find.text('Confirm and save'));
      await tester.pumpAndSettle();

      expect(find.text('Saved locally'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
