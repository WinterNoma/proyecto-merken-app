import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/app.dart';
import 'package:pulsys/features/pulse/pulse_screen.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_pulsys_api.dart';
import '../support/pulse_app.dart';

void main() {
  testWidgets('keeps the pulse route visible while confirmation is delayed', (
    tester,
  ) async {
    const delay = Duration(milliseconds: 200);
    final gate = Completer<void>();
    final api = FakePulsysApi(latency: delay)..confirmGate = gate;
    api.enqueuePrepareWarnings(const <PulseWarning>[
      PulseWarning(code: PulseWarning.unusualValue, ruleId: 'fixture.warning'),
    ]);
    await tester.pumpWidget(PulsysApp(api: api));
    await tester.pump(delay);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('overview-pulse-card')));
    await tester.pump(delay);
    await tester.pumpAndSettle();
    await tester.pump(delay);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('pulse-bpm-field')),
      '201',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    final save = find.byKey(const ValueKey<String>('pulse-save-button'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(PulseScreen), findsOneWidget);

    await tester.pump(delay);
    await tester.pump(delay);
    expect(api.confirmedActions, hasLength(1));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(PulseScreen), findsOneWidget);
    expect(
      find.byKey(const ValueKey('nav-history')).hitTestable(),
      findsNothing,
    );

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Confirm pulse reading?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(PulseScreen), findsNothing);
    expect(api.historySnapshot, isEmpty);
  });

  testWidgets('Back in the save frame waits for the single pending write', (
    tester,
  ) async {
    final gate = Completer<void>();
    final api = FakePulsysApi()..confirmGate = gate;
    await tester.pumpWidget(PulsysApp(api: api));
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('overview-pulse-card'));
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('pulse-bpm-field')), '78');
    FocusManager.instance.primaryFocus?.unfocus();
    final save = find.byKey(const ValueKey('pulse-save-button'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final stayedOnForm = find.byType(PulseScreen).evaluate().isNotEmpty;
    gate.complete();
    await tester.pumpAndSettle();
    if (stayedOnForm) {
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(api.confirmedActions, hasLength(1));
    expect(api.historySnapshot.single.bpm, Bpm(78));
    expect(
      find.descendant(
        of: card,
        matching: find.text('78 bpm', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(stayedOnForm, isTrue);
  });

  testWidgets('allows returning to Today after recovery is blocked', (
    tester,
  ) async {
    final api = FakePulsysApi()
      ..recovery = const PulseRecoveryBlocked(
        ApiError(code: ApiErrorCodes.invalidSchema, message: 'fixture'),
      );
    await tester.pumpWidget(PulsysApp(api: api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('overview-pulse-card')));
    await tester.pumpAndSettle();
    final form = tester.widget<PulseScreen>(find.byType(PulseScreen));
    expect(form.controller.canEdit, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(PulseScreen), findsNothing);
  });

  for (final evaluatedCount in <int>[0, 3]) {
    testWidgets('counts $evaluatedCount evaluated zones from Rust states', (
      tester,
    ) async {
      const evaluatedStatuses = <EvaluationStatus>[
        EvaluationStatus.stable,
        EvaluationStatus.change,
        EvaluationStatus.alarm,
      ];
      final api = evaluatedCount == 0
          ? FakePulsysApi()
          : FakePulsysApi(
              initialZones: <ZoneState>[
                for (final (index, zone) in BodyZone.values.indexed)
                  ZoneState(
                    zoneId: zone,
                    status: index < evaluatedCount
                        ? evaluatedStatuses[index]
                        : EvaluationStatus.notEvaluated,
                    symptoms: const <SymptomEvaluation>[],
                  ),
              ],
            );
      await tester.pumpWidget(pulseTestApp(api));
      await tester.pumpAndSettle();
      expect(
        find.text('Body zones evaluated: $evaluatedCount'),
        findsOneWidget,
      );
      expect(find.text('Body zones evaluated: 14'), findsNothing);
    });
  }

  for (final textScale in <double>[1, 2]) {
    testWidgets(
      'late DEMO status keeps the pulse controls in place at ${textScale}x',
      (tester) async {
        final (api, gate) = await _openPulseWithPendingStatus(
          tester,
          textScale: textScale,
        );
        await _enterDraft(tester, '78');
        final before = _controlBounds(tester);
        final offeredOrdinarySave = find
            .text('Save reading')
            .evaluate()
            .isNotEmpty;

        gate.complete();
        await tester.idle();
        await tester.pump();
        expect(_controlBounds(tester), before, reason: 'First status frame');
        await tester.pump(const Duration(milliseconds: 100));
        expect(_controlBounds(tester), before, reason: 'Intermediate frame');
        await tester.pumpAndSettle();

        expect(_evaluatedZones, findsOneWidget);
        expect(find.text('Save real data'), findsOneWidget);
        expect(_controlBounds(tester), before, reason: 'Status settled');
        _expectDraft(tester, '78');
        expect(offeredOrdinarySave, isFalse);
        expect(api.preparedInputs, isEmpty);
        expect(api.confirmedActions, isEmpty);
      },
    );
  }

  testWidgets('status failure cannot offer a save while DEMO history loads', (
    tester,
  ) async {
    final historyGate = Completer<void>();
    final zoneGate = Completer<void>();
    final api = _demoPulseApi()
      ..historyGate = historyGate
      ..zoneGate = zoneGate
      ..enqueueZoneStatusError(_statusFailure);
    await _pumpPulse(tester, api, textScale: 2);
    await _enterDraft(tester, '78');
    final beforeFailure = _formControlBounds(tester);
    _expectLoadingSave(tester);

    zoneGate.complete();
    await tester.pumpAndSettle();

    expect(find.text('Retry pulse status'), findsOneWidget);
    expect(find.text('67 bpm', findRichText: true), findsNothing);
    _expectLoadingSave(tester);
    expect(_formControlBounds(tester), beforeFailure);
    _expectDraft(tester, '78');

    historyGate.complete();
    await tester.pumpAndSettle();

    expect(find.text('67 bpm', findRichText: true), findsOneWidget);
    expect(find.text('Save real data'), findsOneWidget);
    expect(tester.widget<FilledButton>(_saveButton).onPressed, isNotNull);
    expect(_formControlBounds(tester), beforeFailure);
    _expectDraft(tester, '78');
    expect(api.preparedInputs, isEmpty);
    expect(api.confirmedActions, isEmpty);
  });

  testWidgets('status failure and retry keep the pulse draft and controls', (
    tester,
  ) async {
    final (api, initialGate) = await _openPulseWithPendingStatus(
      tester,
      textScale: 2,
    );
    api.enqueueZoneStatusError(_statusFailure);
    await _enterDraft(tester, '78');
    final beforeFailure = _controlBounds(tester);

    initialGate.complete();
    await tester.pumpAndSettle();

    final retry = find.text('Retry pulse status');
    expect(retry, findsOneWidget);
    expect(_controlBounds(tester), beforeFailure, reason: 'Status failed');
    _expectDraft(tester, '78');

    final retryGate = Completer<void>();
    api.zoneGate = retryGate;
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    final beforeRetry = _controlBounds(tester);
    final retryPosition = tester.getCenter(retry);
    await tester.tapAt(retryPosition);
    await tester.pump();
    await tester.tapAt(retryPosition);
    await tester.pump();

    expect(api.zoneStatusCalls, 2);
    expect(find.text('Loading…').hitTestable(), findsOneWidget);
    expect(_controlBounds(tester), beforeRetry, reason: 'Retry started');
    await _enterDraft(tester, '79');
    final whileRetrying = _controlBounds(tester);
    expect(_evaluatedZones, findsNothing);

    retryGate.complete();
    await tester.pumpAndSettle();

    expect(retry, findsNothing);
    expect(_evaluatedZones, findsOneWidget);
    expect(_controlBounds(tester), whileRetrying, reason: 'Retry succeeded');
    _expectDraft(tester, '79');
    expect(api.preparedInputs, isEmpty);
    expect(api.confirmedActions, isEmpty);
  });

  testWidgets('empty diary keeps Save reading enabled during status retry', (
    tester,
  ) async {
    final api = FakePulsysApi()..enqueueZoneStatusError(_statusFailure);
    await _pumpPulse(tester, api, textScale: 2);
    await _enterDraft(tester, '78');
    final retry = find.text('Retry pulse status');
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    final beforeRetry = _formControlBounds(tester);
    _expectOrdinarySave(tester);

    final retryGate = Completer<void>();
    api.zoneGate = retryGate;
    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(api.zoneStatusCalls, 2);
    expect(_evaluatedZones, findsNothing);
    _expectOrdinarySave(tester);
    expect(_formControlBounds(tester), beforeRetry);
    _expectDraft(tester, '78');

    retryGate.complete();
    await tester.pumpAndSettle();

    expect(_evaluatedZones, findsOneWidget);
    _expectOrdinarySave(tester);
    expect(_formControlBounds(tester), beforeRetry);
    _expectDraft(tester, '78');
    expect(api.preparedInputs, isEmpty);
  });
}

final _bpmField = find.byKey(const ValueKey<String>('pulse-bpm-field'));
final _saveButton = find.byKey(const ValueKey<String>('pulse-save-button'));
final _correctButton = find.widgetWithText(OutlinedButton, 'Correct reading');
final _evaluatedZones = find.text('Body zones evaluated: 0');
const _statusFailure = ApiError(code: 'storage_error', message: 'fixture');

Future<(FakePulsysApi, Completer<void>)> _openPulseWithPendingStatus(
  WidgetTester tester, {
  required double textScale,
}) async {
  final gate = Completer<void>();
  final api = _demoPulseApi()..zoneGate = gate;
  await _pumpPulse(tester, api, textScale: textScale);

  expect(api.zoneStatusCalls, 1);
  expect(_evaluatedZones, findsNothing);
  expect(find.text('67 bpm', findRichText: true), findsOneWidget);
  expect(_correctButton, findsOneWidget);
  return (api, gate);
}

Future<void> _pumpPulse(
  WidgetTester tester,
  FakePulsysApi api, {
  required double textScale,
}) async {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(pulseTestApp(api));
  await tester.pumpAndSettle();
}

FakePulsysApi _demoPulseApi() {
  final recordedAt = DateTime.utc(2026, 11, 18, 11);
  return FakePulsysApi(
    demoTarget: const DemoTarget(generation: 'fixture'),
    initialHistory: <PulsePoint>[
      PulsePoint(
        recordId: 'fixture-demo-pulse',
        rootId: 'fixture-demo-pulse',
        bpm: Bpm(67),
        source: RecordSource.form,
        measuredAtUtc: recordedAt,
        loggedAtUtc: recordedAt,
        isDemo: true,
      ),
    ],
  );
}

Future<void> _enterDraft(WidgetTester tester, String bpm) async {
  await tester.ensureVisible(_bpmField);
  await tester.pumpAndSettle();
  expect(_bpmField.hitTestable(), findsOneWidget);
  await tester.enterText(_bpmField, bpm);
  await tester.pumpAndSettle();
  _expectDraft(tester, bpm);
}

void _expectDraft(WidgetTester tester, String bpm) {
  final editor = tester.widget<EditableText>(
    find.descendant(of: _bpmField, matching: find.byType(EditableText)),
  );
  expect(editor.controller.text, bpm);
  expect(editor.focusNode.hasFocus, isTrue);
}

void _expectLoadingSave(WidgetTester tester) {
  expect(find.text('Save reading'), findsNothing);
  expect(
    find.descendant(of: _saveButton, matching: find.text('Loading…')),
    findsOneWidget,
  );
  expect(tester.widget<FilledButton>(_saveButton).onPressed, isNull);
}

void _expectOrdinarySave(WidgetTester tester) {
  expect(tester.widget<FilledButton>(_saveButton).onPressed, isNotNull);
  expect(find.text('Save reading'), findsOneWidget);
}

({Rect bpm, Rect save}) _formControlBounds(WidgetTester tester) =>
    (bpm: tester.getRect(_bpmField), save: tester.getRect(_saveButton));

({Rect bpm, Rect save, Rect correct}) _controlBounds(WidgetTester tester) {
  final (:bpm, :save) = _formControlBounds(tester);
  return (bpm: bpm, save: save, correct: tester.getRect(_correctButton));
}
