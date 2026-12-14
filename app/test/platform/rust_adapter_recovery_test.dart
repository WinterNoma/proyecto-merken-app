import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulsys/features/pulse/pulse_controller.dart';
import 'package:pulsys/platform/generated/api.dart' as ffi;
import 'package:pulsys/platform/pulsys_api.dart';
import 'package:pulsys/platform/rust_adapter.dart';

import '../fakes/fake_crew_api.dart';
import '../fakes/fake_rust_session.dart';

void main() {
  const interrupted = ffi.ApiError(
    code: ApiErrorCodes.storageError,
    message: 'Interrupted',
  );
  const lostReply = ffi.ApiError(
    code: ApiErrorCodes.storageError,
    message: 'The reply was lost after saving.',
  );
  final storageError = throwsA(
    isA<ApiError>().having(
      (error) => error.code,
      'code',
      ApiErrorCodes.storageError,
    ),
  );
  late Directory directory;
  late File pending;
  late RustStoreFixture store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('pulsys-recovery-');
    pending = File('${directory.path}${Platform.pathSeparator}pulse-pending');
    store = RustStoreFixture();
  });
  tearDown(() => directory.delete(recursive: true));

  Future<RustAdapter> open({FakeRustSession? session}) async {
    final adapter = await RustAdapter.connect(
      session: session ?? FakeRustSession(store),
      privateDirectory: directory,
    );
    addTearDown(adapter.close);
    return adapter;
  }

  Future<PreparedPulse> interrupt(RustAdapter adapter) async {
    final action = await adapter.preparePulse(
      PulseInput(
        key: 'intent',
        bpm: Bpm(73.5),
        measuredAtUtc: DateTime.fromMillisecondsSinceEpoch(
          1800000000000,
          isUtc: true,
        ),
      ),
    );
    store.confirmError = interrupted;
    await expectLater(adapter.confirmPulse(action), storageError);
    expect(await pending.exists(), isTrue);
    return action;
  }

  ffi.PreparedPulse renewed({
    List<ffi.PulseWarning> warnings = const <ffi.PulseWarning>[],
  }) => ffi.PreparedPulse(
    key: 'intent',
    bpm: 73.5,
    measuredAtMs: 1800000000000,
    context: const ffi.PulseContext(
      target: ffi.PulseTarget.local(storeId: 'store'),
    ),
    warnings: warnings,
    confirmation: ffi.PulseConfirmation.required_,
  );

  for (final cancel in [true, false]) {
    test(
      'an older pulse review cannot ${cancel ? 'cancel' : 'approve'} its replacement',
      () async {
        final adapter = await open();
        store.prepareWarnings = const [
          ffi.PulseWarning(code: PulseWarning.unusualValue, ruleId: 'fixture'),
        ];
        final action = await adapter.preparePulse(
          PulseInput(key: 'intent', bpm: Bpm(73.5)),
        );
        final first = await adapter.confirmPulse(action) as NeedsConfirmation;
        store.nextConfirmation = renewed(
          warnings: const [
            ffi.PulseWarning(
              code: PulseWarning.oldMeasurement,
              ruleId: 'fixture',
            ),
          ],
        );
        final second = await adapter.confirmPulse(
          first.prepared.approve(),
        ) as NeedsConfirmation;
        expect(
          second.prepared.warnings.single.code,
          PulseWarning.oldMeasurement,
        );
        final bytes = await pending.readAsBytes();
        final nativeCalls = store.confirmed.length;

        final stale = cancel
            ? adapter.cancelPendingPulse(first.prepared)
            : adapter.confirmPulse(first.prepared.approve());
        await expectLater(
          stale,
          throwsA(
            isA<ApiError>().having(
              (error) => error.code,
              'code',
              ApiErrorCodes.actionExpired,
            ),
          ),
        );
        expect(await pending.readAsBytes(), orderedEquals(bytes));
        expect(store.confirmed, hasLength(nativeCalls));
        expect(store.receipts, isEmpty);

        final saved =
            await adapter.confirmPulse(second.prepared.approve()) as Saved;
        expect(saved.receipt.key, action.key);
        expect(store.receipts.values.single.recordId, saved.receipt.recordId);
        expect(await pending.exists(), isFalse);
      },
    );
  }

  test(
    'a warning on reprepare does not hide an existing pulse receipt',
    () async {
      final input = PulseInput(
        key: 'intent',
        bpm: Bpm(73.5),
        measuredAtUtc: DateTime.fromMillisecondsSinceEpoch(
          1800000000000,
          isUtc: true,
        ),
      );
      final first = await open();
      final action = await first.preparePulse(input);
      final saved = await first.confirmPulse(action) as Saved;
      await first.close();

      store.prepareWarnings = const [
        ffi.PulseWarning(code: PulseWarning.oldMeasurement, ruleId: 'fixture'),
      ];
      final reopened = await open();
      final warning = await reopened.preparePulse(input);
      expect(warning.requiresConfirmation, isTrue);
      final outcome = await reopened.confirmPulse(warning);
      expect(outcome, isA<Saved>());
      final replayed = (outcome as Saved).receipt;
      expect(replayed.key, saved.receipt.key);
      expect(replayed.recordId, saved.receipt.recordId);
      expect(
        store.confirmed.last.confirmation,
        ffi.PulseConfirmation.required_,
      );
      expect(store.receipts.values.single.recordId, saved.receipt.recordId);
      expect(await pending.exists(), isFalse);
    },
  );

  test(
    'the first pulse review survives reopening and reserves the pending file',
    () async {
      final first = await open();
      store.prepareWarnings = const [
        ffi.PulseWarning(code: PulseWarning.unusualValue, ruleId: 'fixture'),
      ];
      final action = await first.preparePulse(
        PulseInput(key: 'intent', bpm: Bpm(74)),
      );
      expect(action.requiresConfirmation, isTrue);
      expect(await first.confirmPulse(action), isA<NeedsConfirmation>());
      expect(store.receipts, isEmpty);
      await first.close();

      final crew = FakeCrewApi();
      final reopened = await open(session: FakeRustSession(store, crew: crew));
      final recovery = await reopened.recoverPulse();
      expect(recovery, isA<RecoveredPulse>());
      final review = (recovery as RecoveredPulse).prepared;
      expect(review.key, action.key);
      expect(review.warnings.single.code, PulseWarning.unusualValue);
      final blocked = throwsA(
        isA<ApiError>().having(
          (error) => error.code,
          'code',
          ApiErrorCodes.pendingPulse,
        ),
      );
      final bytes = await pending.readAsBytes();
      await expectLater(
        reopened.journal.prepareRecord(
          RecordInput(key: 'other', value: const MoodValue(score: 5)),
        ),
        blocked,
      );
      await expectLater(
        reopened.journal.loadScenario(DemoScenario.routine),
        blocked,
      );
      await expectLater(reopened.journal.clearDemo(), blocked);
      await expectLater(
        reopened.crew.prepareImport(const ArchiveImport('sample')),
        blocked,
      );
      expect(crew.prepared, isEmpty);
      expect(await pending.readAsBytes(), orderedEquals(bytes));
      expect(store.receipts, isEmpty);

      final saved = await reopened.confirmPulse(review.approve()) as Saved;
      expect(saved.receipt.key, action.key);
      final approvals = store.confirmed.where(
        (attempt) => attempt.confirmation == ffi.PulseConfirmation.approved,
      );
      expect(approvals.single.key, action.key);
      expect(store.receipts.values.single.recordId, saved.receipt.recordId);
      expect(await pending.exists(), isFalse);
    },
  );

  test(
    'reopening preserves changed warnings until the controller approves',
    () async {
      final first = await open();
      await interrupt(first);
      await first.close();
      store.nextConfirmation = renewed(
        warnings: const <ffi.PulseWarning>[
          ffi.PulseWarning(code: 'old_measurement', ruleId: 'fixture'),
        ],
      );
      final reopened = await open();
      final recovered = await reopened.recoverPulse();
      expect(recovered, isA<RecoveredPulse>());
      final action = (recovered as RecoveredPulse).prepared;
      expect(action.key, 'intent');
      expect(action.requiresConfirmation, isTrue);
      expect(action.warnings.single.code, 'old_measurement');
      expect(store.receipts, isEmpty);
      final bytes = await pending.readAsBytes();
      final onDisk = await FakeRustSession(store).decodePreparedPulse(bytes);
      expect(onDisk.confirmation, ffi.PulseConfirmation.required_);

      await reopened.close();
      final restoredAgain = await open();
      final controller = PulseController(api: restoredAgain);
      addTearDown(controller.dispose);
      await controller.recoverAndRefresh();
      expect(controller.phase, PulseFormPhase.confirming);
      expect(controller.currentIntentKey, 'intent');
      expect(store.receipts, isEmpty);
      await controller.confirmPending();
      expect(controller.phase, PulseFormPhase.saved);
      expect(store.receipts, hasLength(1));
      expect(await pending.exists(), isFalse);
      await controller.submit();
      expect(store.receipts, hasLength(1));
    },
  );

  test(
    'cancelling a recovered confirmation removes only its pending action',
    () async {
      final first = await open();
      await interrupt(first);
      await first.close();
      store.nextConfirmation = renewed();
      final reopened = await open();
      final action = (await reopened.recoverPulse() as RecoveredPulse).prepared;
      expect(action.requiresConfirmation, isTrue);
      final anotherPresentation =
          (await reopened.recoverPulse() as RecoveredPulse).prepared;
      final copy = PreparedPulse(
        key: 'wrong-key',
        bpm: action.bpm,
        measuredAtUtc: action.measuredAtUtc,
        note: action.note,
        replaces: action.replaces,
        target: action.target,
        warnings: action.warnings,
        demoToReplace: action.demoToReplace,
        confirmation: action.confirmation,
      );
      final bytes = await pending.readAsBytes();
      await expectLater(
        reopened.cancelPendingPulse(copy),
        throwsA(
          isA<ApiError>().having(
            (error) => error.code,
            'code',
            ApiErrorCodes.actionExpired,
          ),
        ),
      );
      expect(await pending.readAsBytes(), orderedEquals(bytes));

      await reopened.cancelPendingPulse(action);
      expect(await pending.exists(), isFalse);
      expect(store.receipts, isEmpty);
      expect(await reopened.recoverPulse(), isA<NoPendingPulse>());
      await expectLater(
        reopened.confirmPulse(anotherPresentation.approve()),
        throwsA(
          isA<ApiError>().having(
            (error) => error.code,
            'code',
            ApiErrorCodes.actionExpired,
          ),
        ),
      );
      expect(await pending.exists(), isFalse);
      expect(store.receipts, isEmpty);

      final edited = await reopened.preparePulse(
        PulseInput(key: 'edited', bpm: Bpm(75)),
      );
      final saved = await reopened.confirmPulse(edited) as Saved;
      expect(saved.receipt.key, edited.key);
      expect(store.receipts.keys.single, edited.key);
    },
  );

  test(
    'another key surfaces the existing confirmation and keeps its file',
    () async {
      final first = await open();
      await interrupt(first);
      await first.close();
      store.nextConfirmation = renewed();
      final reopened = await open();
      final bytes = await pending.readAsBytes();
      final other = await reopened.preparePulse(
        PulseInput(key: 'other', bpm: Bpm(74)),
      );
      final outcome = await reopened.confirmPulse(other);
      expect(outcome, isA<NeedsConfirmation>());
      expect((outcome as NeedsConfirmation).prepared.key, 'intent');
      expect(await pending.readAsBytes(), orderedEquals(bytes));
      expect(store.receipts, isEmpty);
    },
  );

  test(
    'reentering with the same adapter recovers a receipt after commit',
    () async {
      final adapter = await open();
      var invalidations = 0;
      final first = PulseController(
        api: adapter,
        keyGenerator: () => 'intent',
        onHistoryChange: () => invalidations++,
      );
      addTearDown(first.dispose);
      await first.recoverAndRefresh();
      expect(invalidations, 0);
      first.updateBpm('73.5');
      store.confirmResponseError = lostReply;
      await first.submit();
      expect(first.phase, PulseFormPhase.error);
      expect(first.canLeaveForm, isTrue);
      expect(await pending.exists(), isTrue);
      final committed = store.receipts.values.single;
      expect(invalidations, 1);

      final reopened = PulseController(
        api: adapter,
        keyGenerator: () => 'other',
        onHistoryChange: () => invalidations++,
      );
      addTearDown(reopened.dispose);
      await reopened.recoverAndRefresh();
      expect(reopened.phase, PulseFormPhase.saved);
      expect(reopened.pendingConfirmation, isNull);
      expect(reopened.currentIntentKey, committed.key);
      expect(reopened.lastReceipt?.recordId, committed.recordId);
      expect(invalidations, 2);
      await reopened.recoverAndRefresh();
      expect(reopened.lastReceipt?.recordId, committed.recordId);
      expect(invalidations, 2);
      await reopened.submit();
      expect(store.confirmed.map((action) => action.key), ['intent', 'intent']);
      expect(store.receipts.values.single, committed);
      expect(await pending.exists(), isFalse);
    },
  );

  test(
    'an action with an unknown outcome cannot be cancelled or replaced',
    () async {
      final adapter = await open();
      final action = await adapter.preparePulse(
        PulseInput(key: 'intent', bpm: Bpm(74)),
      );
      store.confirmResponseError = lostReply;
      await expectLater(adapter.confirmPulse(action), storageError);
      final bytes = await pending.readAsBytes();

      await expectLater(adapter.cancelPendingPulse(action), storageError);
      final other = await adapter.preparePulse(
        PulseInput(key: 'other', bpm: Bpm(75)),
      );
      await expectLater(adapter.confirmPulse(other), storageError);
      expect(await pending.readAsBytes(), orderedEquals(bytes));
      expect(store.confirmed.single.key, action.key);
      expect(store.receipts.values.single.key, action.key);
    },
  );

  test('a v1 destination rejected during reopening is reported once', () async {
    final first = await open();
    await interrupt(first);
    await first.close();
    store.confirmError = const ffi.ApiError(
      code: ApiErrorCodes.actionExpired,
      field: ApiFields.key,
      message: 'The destination changed.',
    );
    final reopened = await open();
    expect(await pending.exists(), isFalse);
    final recovery = await reopened.recoverPulse();
    expect(recovery, isA<PulseRecoveryBlocked>());
    final rejected = recovery as PulseRecoveryBlocked;
    expect(rejected.rejected, isTrue);
    final error = rejected.error;
    expect(error.code, ApiErrorCodes.actionExpired);
    expect(error.field, ApiFields.key);
    expect(error.isDefinitiveRejection, isTrue);
    expect(await reopened.recoverPulse(), isA<NoPendingPulse>());
    expect(store.receipts, isEmpty);
  });

  test('close waits for a recovery already using the native session', () async {
    final first = await open();
    await interrupt(first);
    await first.close();
    store.confirmError = interrupted;
    final session = FakeRustSession(store);
    final adapter = await open(session: session);

    final entered = Completer<void>();
    final release = Completer<void>();
    addTearDown(() {
      if (!release.isCompleted) {
        release.complete();
      }
    });
    store.beforeConfirm = () {
      entered.complete();
      return release.future;
    };
    final recovering = adapter.recoverPulse();
    await entered.future;
    final closing = adapter.close();
    final closedEarly = session.closed;
    release.complete();

    expect(await recovering, isA<RecoveredReceipt>());
    await closing;
    expect(closedEarly, isFalse);
    expect(session.closed, isTrue);
    expect(await pending.exists(), isFalse);
  });

  test('close waits for cancellation of a pending review', () async {
    final first = await open();
    await interrupt(first);
    await first.close();
    store.nextConfirmation = renewed();
    final session = FakeRustSession(store);
    final adapter = await open(session: session);
    final recovery = await adapter.recoverPulse() as RecoveredPulse;

    final cancelling = adapter.cancelPendingPulse(recovery.prepared);
    final closing = adapter.close();
    final closedEarly = session.closed;
    await cancelling;
    await closing;
    expect(closedEarly, isFalse);
    expect(session.closed, isTrue);
    expect(await pending.exists(), isFalse);
  });

  test(
    'journal storage and DEMO cannot replace an unresolved v1 pulse',
    () async {
      final adapter = await open();
      final action = await interrupt(adapter);
      final bytes = await pending.readAsBytes();
      final expected = throwsA(
        isA<ApiError>().having(
          (error) => error.code,
          'code',
          ApiErrorCodes.pendingPulse,
        ),
      );

      final journal = adapter.journal;
      await expectLater(
        journal.prepareRecord(
          RecordInput(key: 'other', value: const MoodValue(score: 5)),
        ),
        expected,
      );
      await expectLater(journal.loadScenario(DemoScenario.routine), expected);
      await expectLater(journal.clearDemo(), expected);
      expect(
        (await journal.recoverAction() as RecoveryBlocked).error.code,
        ApiErrorCodes.pendingPulse,
      );
      expect(await pending.readAsBytes(), orderedEquals(bytes));
      expect(store.confirmed.single.key, action.key);
    },
  );

  test('an invalid payload stays blocked without being rejected', () async {
    final bytes = Uint8List.fromList([255]);
    await pending.writeAsBytes(bytes, flush: true);
    final adapter = await open();
    final pulse = await adapter.recoverPulse() as PulseRecoveryBlocked;
    final manual = await adapter.journal.recoverAction() as RecoveryBlocked;
    expect(pulse.error.code, ApiErrorCodes.invalidValue);
    expect(manual.error.code, ApiErrorCodes.invalidValue);
    expect(pulse.rejected, isFalse);
    expect(manual.rejected, isFalse);
    expect(await pending.readAsBytes(), orderedEquals(bytes));
  });

  test(
    'future durable version survives opening, retrying and attempted saving',
    () async {
      final bytes = Uint8List.fromList(
        utf8.encode('{"version":"3","action":{}}'),
      );
      await pending.writeAsBytes(bytes, flush: true);
      store.journal.detectError = const ffi.ApiError(
        code: ApiErrorCodes.unsupportedActionVersion,
        field: 'action.version',
        message: 'Future version',
      );
      final adapter = await open();
      expect(
        (await adapter.journal.recoverAction() as RecoveryBlocked).error.code,
        ApiErrorCodes.unsupportedActionVersion,
      );
      for (var attempt = 0; attempt < 2; attempt++) {
        final recovery = await adapter.recoverPulse();
        expect(recovery, isA<PulseRecoveryBlocked>());
        expect(
          (recovery as PulseRecoveryBlocked).error.code,
          ApiErrorCodes.unsupportedActionVersion,
        );
        expect(await pending.readAsBytes(), orderedEquals(bytes));
      }
      final other = await adapter.preparePulse(
        PulseInput(key: 'other', bpm: Bpm(74)),
      );
      await expectLater(
        adapter.confirmPulse(other),
        throwsA(
          isA<ApiError>().having(
            (error) => error.code,
            'code',
            ApiErrorCodes.unsupportedActionVersion,
          ),
        ),
      );
      expect(await pending.readAsBytes(), orderedEquals(bytes));
      expect(store.receipts, isEmpty);
    },
  );
}
