import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/design/theme.dart';
import 'package:pulsys/features/pulse/pulse_controller.dart';
import 'package:pulsys/features/pulse/pulse_screen.dart';
import 'package:pulsys/l10n/generated/app_localizations.dart';
import 'package:pulsys/main.dart' show PulsysStartupFailure;
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_pulsys_api.dart';
import '../support/pulse_input.dart';

Widget _screen(PulseController controller) => MaterialApp(
  theme: PulsysTheme.dark(reducedMotion: true),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: PulseScreen(controller: controller),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _useCompactViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

PulseEvaluation _changedPulse(TrendDirection direction) => PulseEvaluation(
  status: EvaluationStatus.change,
  direction: direction,
  persistent: false,
  escalation: EscalationLevel.continueReading,
  evaluatedAtUtc: DateTime.utc(2026, 11, 18, 12),
  ruleId: 'fixture.pulse',
  ruleVersion: 'fixture-v1',
  sourceKind: SourceKind.demoHeuristic,
  inputRecordIds: const <String>[],
  historyCount: 3,
  historyNeeded: 3,
);

Future<(FakePulsysApi, PulseController)> _openObservedPulse(
  WidgetTester tester,
  DateTime observedAt,
) async {
  final original = PulsePoint(
    recordId: 'observed-pulse',
    rootId: 'observed-pulse',
    bpm: Bpm(72),
    source: RecordSource.simulatedFeed,
    measuredAtUtc: observedAt,
    loggedAtUtc: observedAt,
    isDemo: true,
  );
  final api = FakePulsysApi(
    initialHistory: [original],
    demoTarget: const DemoTarget(
      generation: 'fixture',
      astronautId: 'AVERY-004',
    ),
  );
  final controller = PulseController(api: api);
  addTearDown(controller.dispose);
  await controller.recoverAndRefresh();
  await tester.pumpWidget(_screen(controller));
  await tester.pumpAndSettle();
  return (api, controller);
}

Future<PulsePoint> _correctWithObservationTime(
  WidgetTester tester,
  FakePulsysApi api,
  PulseController controller,
  DateTime observedAt,
) async {
  await enterPulseBpm(tester, bpm: '74');
  await tester.pumpAndSettle();
  api.enqueuePrepareWarnings([
    const PulseWarning(code: PulseWarning.oldMeasurement, ruleId: 'fixture'),
  ]);
  final save = find.byKey(const ValueKey('pulse-save-button'));
  final savesAs = tester
      .widget<Text>(find.descendant(of: save, matching: find.byType(Text)))
      .data;
  await _tap(tester, save);
  final demoDestination = find
      .descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Save for AVERY-004 (DEMO)'),
      )
      .evaluate()
      .length;
  expect(find.text('Demo data will be removed'), findsNothing);
  expect(
    find.text('74 bpm · Observed 2026-11-18 10:25:12.397 UTC'),
    findsOneWidget,
  );
  expect(
    find.text('The reading time is more than seven days old.'),
    findsOneWidget,
  );
  api.enqueueZoneStatusError(
    const ApiError(code: ApiErrorCodes.storageError, message: 'Status'),
  );
  await _tap(tester, find.text('Confirm and save'));
  expect(controller.zonesLoadFailed, isTrue);
  final banner = find.byKey(const ValueKey('pulse-saved-banner'));
  final demoReceipt = find
      .descendant(of: banner, matching: find.text('DEMO'))
      .evaluate()
      .length;
  expect(
    (save: savesAs, demoDestination: demoDestination, demoReceipt: demoReceipt),
    (save: 'Save DEMO correction', demoDestination: 1, demoReceipt: 1),
  );
  expect(
    find.descendant(
      of: banner,
      matching: find.text('Saved on this device only.'),
    ),
    findsOneWidget,
  );
  expect(controller.lastReceipt?.isDemo, isTrue);
  expect(controller.lastReceipt?.outboxState, PulseOutboxState.localOnly);
  final corrected = controller.history.single;
  expect(api.preparedInputs.single.measuredAtUtc, observedAt);
  expect(corrected.source, RecordSource.simulatedFeedCorrection);
  expect(corrected.measuredAtUtc, observedAt);
  expect(
    find.text('74 bpm · Observed 2026-11-18 10:25:12.397 UTC'),
    findsOneWidget,
  );
  expect(
    find.text('Correction · simulated feed observation time'),
    findsOneWidget,
  );
  return corrected;
}

void main() {
  testWidgets('shows consecutive confirmations even after warnings disappear', (
    tester,
  ) async {
    final api = FakePulsysApi();
    final now = DateTime.utc(2026, 11, 18, 12);
    PreparedPulse action(List<PulseWarning> warnings) => PreparedPulse(
      key: 'intent',
      bpm: Bpm(0.04),
      measuredAtUtc: now,
      target: const LocalPulseTarget(storeId: 'fake-store-1'),
      warnings: warnings,
      confirmation: PulseConfirmation.requiredReview,
    );
    api.enqueueConfirmation(
      action(const <PulseWarning>[
        PulseWarning(code: PulseWarning.unusualValue, ruleId: 'fixture'),
      ]),
    );
    api.enqueueConfirmation(action(const <PulseWarning>[]));
    final controller = PulseController(api: api, keyGenerator: () => 'intent');
    addTearDown(controller.dispose);
    await controller.recoverAndRefresh();
    await tester.pumpWidget(_screen(controller));
    await tester.enterText(
      find.byKey(const ValueKey<String>('pulse-bpm-field')),
      '0.04',
    );
    await _tap(tester, find.byKey(const ValueKey<String>('pulse-save-button')));
    expect(find.text('Confirm pulse reading?'), findsOneWidget);
    expect(find.textContaining('0.04 bpm · Measured'), findsOneWidget);
    expect(api.historySnapshot, isEmpty);

    await _tap(tester, find.text('Confirm and save'));
    expect(find.text('Confirm pulse reading?'), findsOneWidget);
    expect(
      find.text('This pulse value is outside the typical range.'),
      findsNothing,
    );
    expect(controller.pendingConfirmation?.requiresConfirmation, isTrue);
    expect(api.historySnapshot, isEmpty);
    await _tap(tester, find.text('Confirm and save'));
    expect(find.text('Confirm pulse reading?'), findsNothing);
    expect(api.historySnapshot, hasLength(1));
    expect(find.textContaining('0.04 bpm · Measured'), findsOneWidget);
    expect(api.confirmedActions.map((a) => a.key).toSet(), <String>{'intent'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('cached status and history show failure with separate retries', (
    tester,
  ) async {
    final api = FakePulsysApi()
      ..setPulseEvaluation(_changedPulse(TrendDirection.up));
    final controller = PulseController(api: api);
    addTearDown(controller.dispose);
    await controller.recoverAndRefresh();
    controller.updateBpm('72');
    await controller.submit();
    api.enqueueHistoryError(
      const ApiError(code: 'storage_error', message: 'History'),
    );
    api.enqueueZoneStatusError(
      const ApiError(code: 'storage_error', message: 'Status'),
    );
    await controller.refreshOverview();
    await tester.pumpWidget(_screen(controller));
    await tester.pumpAndSettle();

    expect(find.text('Last available pulse status'), findsOneWidget);
    expect(find.text('Current pulse status'), findsNothing);
    expect(find.text('Last available pulse history'), findsOneWidget);
    expect(find.text('Saved locally'), findsOneWidget);
    expect(
      find.text('Change detected · Above the rule reference'),
      findsOneWidget,
    );
    expect(controller.history, hasLength(1));
    final statusCalls = api.zoneStatusCalls;
    await _tap(
      tester,
      find.descendant(
        of: find.byKey(const ValueKey<String>('pulse-history-retry')),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(api.zoneStatusCalls, statusCalls);
    expect(find.text('Last available pulse status'), findsOneWidget);
    api.setPulseEvaluation(_changedPulse(TrendDirection.down));
    await _tap(tester, find.text('Retry pulse status'));
    expect(find.text('Current pulse status'), findsOneWidget);
    expect(
      find.text('Change detected · Below the rule reference'),
      findsOneWidget,
    );
    expect(find.text('Saved locally'), findsOneWidget);
  });

  testWidgets(
    'history correction submits replaces and keeps one effective point',
    (tester) async {
      final api = FakePulsysApi();
      final controller = PulseController(api: api);
      addTearDown(controller.dispose);
      await controller.recoverAndRefresh();
      controller.updateBpm('72');
      await controller.submit();
      final original = controller.lastReceipt!;
      await tester.pumpWidget(_screen(controller));
      await tester.pumpAndSettle();
      await _tap(
        tester,
        find.byKey(ValueKey<String>('pulse-correct-${original.recordId}')),
      );
      expect(controller.replaces, original.recordId);
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('pulse-bpm-field')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('pulse-bpm-field')),
        '74',
      );
      await _tap(
        tester,
        find.byKey(const ValueKey<String>('pulse-save-button')),
      );

      expect(api.preparedInputs.last.replaces, original.recordId);
      expect(controller.history, hasLength(1));
      expect(controller.history.single.bpm, Bpm(74));
      expect(controller.lastReceipt?.rootId, original.rootId);
      expect(api.historySnapshot, hasLength(2));
      expect(find.text('Corrected'), findsOneWidget);
    },
  );

  testWidgets('keeps the observation time until a different time is entered', (
    tester,
  ) async {
    _useCompactViewport(tester);
    final observedAt = DateTime.utc(2026, 11, 18, 10, 25, 12, 397);
    final (api, controller) = await _openObservedPulse(tester, observedAt);
    const originalLabel =
        'Original observation time · 2026-11-18 10:25:12.397 UTC';
    final time = find.byKey(const ValueKey<String>('pulse-time-field'));
    final save = find.byKey(const ValueKey<String>('pulse-save-button'));
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('pulse-correct-observed-pulse')),
    );
    expect(find.text(originalLabel), findsOneWidget);
    expect(find.text('New measurement time (UTC, optional)'), findsOneWidget);
    expect(tester.widget<TextField>(time).controller!.text, isEmpty);
    final corrected = await _correctWithObservationTime(
      tester,
      api,
      controller,
      observedAt,
    );

    await _tap(
      tester,
      find.byKey(ValueKey<String>('pulse-correct-${corrected.recordId}')),
    );
    expect(find.text(originalLabel), findsOneWidget);
    await tester.ensureVisible(time);
    await tester.enterText(time, '2026-11-18 10:25:12.398');
    await tester.pumpAndSettle();
    await _tap(tester, save);
    final editedAt = DateTime.utc(2026, 11, 18, 10, 25, 12, 398);
    expect(api.preparedInputs.last.measuredAtUtc, editedAt);
    expect(controller.history.single.source, RecordSource.form);
    expect(controller.history.single.measuredAtUtc, editedAt);
    expect(
      find.text('74 bpm · Measured 2026-11-18 10:25:12.398 UTC'),
      findsOneWidget,
    );
    expect(
      find.text('Correction · simulated feed observation time'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('startup failure uses the localization catalog', (tester) async {
    await tester.pumpWidget(const PulsysStartupFailure());
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold));
    expect(
      find.text(AppLocalizations.of(context).startupStorageError),
      findsOneWidget,
    );
  });
  testWidgets('recovered reading opens a decision with its original key', (
    tester,
  ) async {
    final api = FakePulsysApi();
    final prepared = PreparedPulse(
      key: 'recovered-intent',
      bpm: Bpm(73.5),
      measuredAtUtc: DateTime.utc(2026, 11, 18, 12),
      target: const LocalPulseTarget(storeId: 'fake-store-1'),
      warnings: const <PulseWarning>[],
      confirmation: PulseConfirmation.requiredReview,
    );
    final gate = Completer<void>();
    api
      ..recovery = RecoveredPulse(prepared)
      ..zoneGate = gate;
    final controller = PulseController(api: api);
    addTearDown(controller.dispose);
    final refresh = controller.recoverAndRefresh();
    await tester.pumpWidget(_screen(controller));
    await tester.pumpAndSettle();
    expect(find.text('Confirm pulse reading?'), findsOneWidget);
    expect(find.textContaining('73.5 bpm · Measured'), findsOneWidget);
    expect(controller.currentIntentKey, 'recovered-intent');
    expect(api.historySnapshot, isEmpty);
    await _tap(tester, find.text('Cancel'));
    expect(api.cancelledActions.single.key, 'recovered-intent');
    final save = find.byKey(const ValueKey('pulse-save-button'));
    final button = tester.widget<FilledButton>(save);
    expect(button.onPressed, isNotNull);
    expect(button.focusNode!.hasFocus, isTrue);
    final position = tester.getRect(save);
    gate.complete();
    await refresh;
    await tester.pumpAndSettle();
    expect(tester.getRect(save), position);
    expect(tester.widget<FilledButton>(save).focusNode!.hasFocus, isTrue);
    expect(api.historySnapshot, isEmpty);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey<String>('pulse-bpm-field')),
          )
          .controller
          ?.text,
      '73.5',
    );
  });
  testWidgets(
    'correction refocuses a cached editor without the keyboard stub',
    (tester) async {
      _useCompactViewport(tester);
      final api = FakePulsysApi();
      const warnings = <PulseWarning>[
        PulseWarning(
          code: PulseWarning.unusualValue,
          ruleId: 'plaus.heart_rate',
        ),
      ];
      api.enqueuePrepareWarnings(warnings);
      final controller = PulseController(api: api);
      addTearDown(controller.dispose);
      await controller.recoverAndRefresh();
      await tester.pumpWidget(_screen(controller));
      await tester.pumpAndSettle();
      final bpm = find.byKey(const ValueKey<String>('pulse-bpm-field'));
      final editable = tester.state<EditableTextState>(
        find.descendant(of: bpm, matching: find.byType(EditableText)),
      );
      tester.testTextInput.unregister();
      try {
        final original = await _openCorrectionWithCachedEditor(
          tester,
          api,
          controller,
          editable,
        );
        await _expectCorrectionSurvivesRefresh(
          tester,
          controller,
          editable,
          original,
        );
        api.enqueuePrepareWarnings(warnings);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('pulse-save-button')),
        );
        expect(find.text('Confirm pulse reading?'), findsOneWidget);
        expect(controller.history.single.recordId, original.recordId);
        expect(api.historySnapshot, hasLength(1));
        await _tap(tester, find.text('Confirm and save'));
        final corrected = controller.history.single;
        expect(corrected.bpm, Bpm(202));
        expect(corrected.replaces, original.recordId);
        expect(corrected.rootId, original.rootId);
        expect(corrected.recordId, isNot(original.recordId));
        expect(api.preparedInputs.last.bpm, Bpm(202));
        expect(api.preparedInputs.last.replaces, original.recordId);
        expect(api.historySnapshot, hasLength(2));
        expect(find.text('202 bpm'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        tester.testTextInput.register();
        tester.binding.focusedEditable = null;
      }
    },
  );
  testWidgets('new reading leaves correction mode and creates a new root', (
    tester,
  ) async {
    var nowUtc = DateTime.utc(2026, 11, 18, 12, 34, 56, 789);
    final api = FakePulsysApi(clock: () => nowUtc);
    var nextKey = 0;
    final controller = PulseController(
      api: api,
      keyGenerator: () => 'intent-${nextKey++}',
    );
    addTearDown(controller.dispose);
    await controller.recoverAndRefresh();
    await tester.pumpWidget(_screen(controller));
    await tester.pumpAndSettle();
    final save = find.byKey(const ValueKey<String>('pulse-save-button'));
    final newReading = find.byKey(
      const ValueKey<String>('pulse-new-reading-button'),
    );
    expect(newReading, findsNothing);
    await enterPulseBpm(tester, bpm: '72');
    await _tap(tester, save);
    final original = controller.history.single;
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await _tap(
      tester,
      find.byKey(ValueKey<String>('pulse-correct-${original.recordId}')),
    );
    await enterPulseBpm(tester, bpm: '74');
    await _tap(tester, save);
    final corrected = controller.history.single;
    final correctionKey = controller.currentIntentKey;
    expect(corrected.replaces, original.recordId);
    expect(corrected.rootId, original.rootId);
    expect(corrected.measuredAtUtc, original.measuredAtUtc);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    final l10n = AppLocalizations.of(tester.element(newReading));
    expect(find.text(l10n.pulseNewReadingAction), findsOneWidget);
    await _tap(tester, newReading);
    expect(controller.phase, PulseFormPhase.editing);
    expect(controller.replaces, isNull);
    expect(controller.currentIntentKey, isNot(correctionKey));
    expect(controller.bpmText, isEmpty);
    expect(controller.measuredAtText, isEmpty);
    expect(controller.noteText, isEmpty);
    expect(controller.lastReceipt, isNull);
    expect(find.text(l10n.pulseCorrectionHeading), findsNothing);
    nowUtc = nowUtc.add(const Duration(minutes: 1));
    await enterPulseBpm(tester, bpm: '76');
    await _tap(tester, save);
    final receipt = controller.lastReceipt!;
    expect(api.preparedInputs.last.replaces, isNull);
    expect(api.preparedInputs.last.measuredAtUtc, isNull);
    expect(receipt.replaces, isNull);
    expect(receipt.rootId, receipt.recordId);
    expect(receipt.rootId, isNot(original.rootId));
    expect(receipt.measuredAtUtc, nowUtc);
    expect(controller.history, hasLength(2));
    expect(controller.history.map((point) => point.rootId).toSet(), <String>{
      corrected.rootId,
      receipt.rootId,
    });
    expect(
      controller.history.map((point) => point.recordId),
      contains(corrected.recordId),
    );
    expect(api.preparedInputs, hasLength(3));
    expect(api.historySnapshot, hasLength(3));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
}

Future<PulsePoint> _openCorrectionWithCachedEditor(
  WidgetTester tester,
  FakePulsysApi api,
  PulseController controller,
  EditableTextState editable,
) async {
  final save = find.byKey(const ValueKey<String>('pulse-save-button'));
  final bpm = find.byKey(const ValueKey<String>('pulse-bpm-field'));
  await enterPulseBpm(tester, bpm: '201');
  expect(controller.bpmText, '201');
  expect(tester.binding.focusedEditable, same(editable));
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  expect(editable.widget.focusNode.hasFocus, isFalse);
  expect(tester.binding.focusedEditable, same(editable));
  await _tap(tester, save);
  expect(find.text('Confirm pulse reading?'), findsOneWidget);
  expect(api.historySnapshot, isEmpty);
  await _tap(tester, find.text('Confirm and save'));
  final original = controller.history.single;
  final originalKey = controller.currentIntentKey;
  expect(controller.phase, PulseFormPhase.saved);
  expect(tester.widget<FilledButton>(save).onPressed, isNull);
  await _tap(
    tester,
    find.byKey(ValueKey<String>('pulse-correct-${original.recordId}')),
  );
  expect(controller.phase, PulseFormPhase.editing);
  expect(controller.canEdit, isTrue);
  expect(controller.canSubmit, isTrue);
  expect(controller.replaces, original.recordId);
  expect(controller.currentIntentKey, isNot(originalKey));
  expect(
    find.text('Correcting a previous reading').hitTestable(),
    findsOneWidget,
  );
  expect(tester.widget<TextField>(bpm).enabled, isTrue);
  expect(editable.widget.readOnly, isFalse);
  expect(editable.widget.focusNode.hasFocus, isFalse);
  expect(tester.binding.focusedEditable, same(editable));
  return original;
}

Future<void> _expectCorrectionSurvivesRefresh(
  WidgetTester tester,
  PulseController controller,
  EditableTextState editable,
  PulsePoint original,
) async {
  await enterPulseBpm(tester, bpm: '202');
  expect(editable.widget.focusNode.hasFocus, isTrue);
  expect(controller.bpmText, '202');
  await controller.refreshOverview();
  await tester.pumpAndSettle();
  expect(editable.widget.controller.text, '202');
  expect(controller.bpmText, '202');
  expect(controller.replaces, original.recordId);
}
