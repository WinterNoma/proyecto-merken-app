import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/app.dart';
import 'package:pulsys/platform/pulsys_api.dart';
import 'package:pulsys/platform/rust_adapter.dart';

import 'support/pulse_flow_driver.dart';
import 'support/pulse_flow_store.dart';
import 'support/pulse_ui_flow.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Saves offline and reopens the pulse without duplicating it', (
    WidgetTester tester,
  ) async {
    await HttpOverrides.runZoned(
      () => _pulseFlow(tester),
      createHttpClient: (_) => throw StateError('Pulse must work offline.'),
    );
  });

  testWidgets(
    'Form confirmation, correction and adapter reopening stay offline',
    (WidgetTester tester) async {
      await HttpOverrides.runZoned(
        () => runPulseUiFlow(tester),
        createHttpClient: (_) => throw StateError('Pulse must work offline.'),
      );
    },
  );
}

Future<void> _pulseFlow(WidgetTester tester) async {
  final store = await PulseFlowStore.create('pulse-flow-');
  final measuredAtUtc = DateTime.fromMillisecondsSinceEpoch(
    DateTime.now().millisecondsSinceEpoch,
    isUtc: true,
  );
  final input = PulseInput(
    key: '5a87e03c-1a14-4a78-b52f-56190c6223fb',
    bpm: Bpm(201),
    measuredAtUtc: measuredAtUtc,
    note: 'Synthetic pulse',
  );

  final first = await store.open();
  final receipt = await _saveConfirmedPulse(first, input);
  await first.close();

  final reopened = await store.open();
  await _expectIdempotentReplay(reopened, input, receipt);
  await _expectReadingInApp(PulseFlowDriver(tester, reopened), receipt);
}

Future<PulseReceipt> _saveConfirmedPulse(
  RustAdapter first,
  PulseInput input,
) async {
  expect((await first.zoneStatus()).isStoreEmpty, isTrue);
  await expectLater(
    first.preparePulse(PulseInput(key: 'invalid', bpm: input.bpm)),
    throwsA(
      isA<ApiError>()
          .having((error) => error.code, 'code', ApiErrorCodes.invalidValue)
          .having((error) => error.field, 'field', ApiFields.key),
    ),
  );
  final prepared = await first.preparePulse(input);
  final pending = await first.confirmPulse(prepared);
  expect(pending, isA<NeedsConfirmation>());
  expect(await first.effectivePulseHistory(), isEmpty);
  final approved = (pending as NeedsConfirmation).prepared.approve();
  final result = await first.confirmPulse(approved);
  expect(result, isA<Saved>());
  final receipt = (result as Saved).receipt;
  expect(receipt.key, input.key);
  expect(receipt.measuredAtUtc, input.measuredAtUtc);
  expect(receipt.loggedAtUtc.isUtc, isTrue);
  expect(receipt.outboxState, PulseOutboxState.pending);
  return receipt;
}

Future<void> _expectIdempotentReplay(
  RustAdapter reopened,
  PulseInput input,
  PulseReceipt receipt,
) async {
  final beforeReplay = await reopened.effectivePulseHistory();
  expect(beforeReplay, hasLength(1));
  expect(beforeReplay.single.recordId, receipt.recordId);
  expect(beforeReplay.single.measuredAtUtc, input.measuredAtUtc);
  expect(beforeReplay.single.bpm, input.bpm);

  final replay = await reopened.confirmPulse(
    await reopened.preparePulse(input),
  );
  expect(replay, isA<Saved>());
  final repeatedReceipt = (replay as Saved).receipt;
  expect(repeatedReceipt.recordId, receipt.recordId);
  expect(repeatedReceipt.rootId, receipt.rootId);
  expect(repeatedReceipt.loggedAtUtc, receipt.loggedAtUtc);
  final afterReplay = await reopened.effectivePulseHistory();
  expect(afterReplay, hasLength(1));
  expect(afterReplay.single.recordId, receipt.recordId);

  final zones = await reopened.zoneStatus();
  expect(zones.isStoreEmpty, isFalse);
  expect(zones.zones.map((ZoneState zone) => zone.zoneId), hasLength(14));
  expect(zones.evaluatedAtUtc.isUtc, isTrue);
}

Future<void> _expectReadingInApp(
  PulseFlowDriver driver,
  PulseReceipt receipt,
) async {
  final tester = driver.tester;
  await tester.pumpWidget(PulsysApp(api: driver.api));
  await driver.waitUntil(
    () =>
        driver.pageSelected('today') &&
        find.text('201 bpm', findRichText: true).evaluate().isNotEmpty,
    expected: 'the reopened 201 bpm reading on Today',
  );
  await driver.tapVisible(find.byKey(const ValueKey('nav-history')));
  final row = find.byKey(ValueKey('history-reading-${receipt.recordId}'));
  await driver.waitUntil(
    () => driver.pageSelected('history') && row.evaluate().isNotEmpty,
    expected: 'the persisted record ID in History',
  );
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  expect(
    find.descendant(of: row, matching: find.text('201 bpm')),
    findsOneWidget,
  );
}
