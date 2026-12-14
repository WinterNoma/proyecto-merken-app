import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulsys/platform/generated/api.dart' as ffi;
import 'package:pulsys/platform/pulsys_api.dart';
import 'package:pulsys/platform/rust_adapter.dart';

import '../fakes/fake_crew_api.dart';
import '../fakes/fake_rust_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storageFailure = ffi.ApiError(
    code: ApiErrorCodes.storageError,
    message: 'Storage operation interrupted.',
  );
  late Directory directory;
  late File pending;
  late RustStoreFixture store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('pulsys-journal-');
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

  RecordInput mood({String key = 'intent'}) =>
      RecordInput(key: key, value: const MoodValue(score: 5));

  test(
    'only a report issued in this session can reach the document picker',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('com.pulsys.app/reports');
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return 'saved';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final first = await open();
      final exported = await first.journal.exportJson();
      await first.close();
      final journal = (await open()).journal;
      final current = await journal.exportJson();
      expect(exported.path, current.path);
      expect(exported.bytes, current.bytes);
      await expectLater(
        journal.saveExportCopy(exported),
        throwsA(
          isA<ApiError>().having(
            (error) => error.code,
            'code',
            ApiErrorCodes.actionExpired,
          ),
        ),
      );
      expect(calls, isEmpty);
      expect(await journal.saveExportCopy(current), ExportCopyResult.saved);
      expect(calls.single.method, 'saveExportCopy');
      expect(calls.single.arguments, {
        'path': current.path,
        'bytes': current.bytes,
      });
    },
  );

  test(
    'an event review survives reopening without sending the event',
    () async {
      final first = await open();
      final action = await first.journal.prepareEvent(
        EventInput(key: 'event', kind: EventKind.needHelp, message: 'Fixture'),
      );
      final review =
          await first.journal.confirmAction(action) as ReviewRequired;
      expect(review.action, same(action));
      expect(store.journal.confirmed, isEmpty);
      expect(await pending.exists(), isTrue);
      await first.close();

      final reopened = await open();
      final journal = reopened.journal;
      final recovered = await journal.recoverAction() as RecoveredReview;
      expect(recovered.action.key, action.key);
      final content = recovered.action.content as EventContent;
      expect(content.kind, EventKind.needHelp);
      expect(content.message, 'Fixture');
      expect(store.journal.confirmed, isEmpty);

      final bytes = await pending.readAsBytes();
      await expectLater(
        journal.confirmAction(action, approved: true),
        _throwsCode(ApiErrorCodes.actionExpired),
      );
      expect(await pending.readAsBytes(), orderedEquals(bytes));
      final saved = await journal.confirmAction(
        recovered.action,
        approved: true,
      ) as ActionSaved;
      expect(saved.receipt.key, action.key);
      expect(
        store.journal.confirmed.single.confirmation,
        ffi.PulseConfirmation.approved,
      );
      expect(await pending.exists(), isFalse);
      expect(await journal.recoverAction(), isA<NoPendingAction>());
    },
  );

  test(
    'discarding an event review invalidates all of its presentations',
    () async {
      final journal = (await open()).journal;
      final action = await journal.prepareEvent(
        EventInput(key: 'event', kind: EventKind.needHelp),
      );
      final first = await journal.confirmAction(action) as ReviewRequired;
      final second = await journal.recoverAction() as RecoveredReview;
      expect(first.action, isNot(same(second.action)));
      await journal.cancelPendingAction(first.action);
      await expectLater(
        journal.confirmAction(second.action, approved: true),
        _throwsCode(ApiErrorCodes.actionExpired),
      );
      expect(await pending.exists(), isFalse);
      expect(store.journal.confirmed, isEmpty);

      final edited = await journal.prepareRecord(mood(key: 'edited'));
      expect(await journal.confirmAction(edited), isA<ActionSaved>());
      expect(store.journal.receipts.keys.single, edited.key);
    },
  );

  test(
    'chained reviews retain the latest warnings and reject a stale decision',
    () async {
      final journal = (await open()).journal;
      final original = await journal.prepareRecord(mood());
      store.journal.nextWarning = PulseWarning.oldMeasurement;
      final first = await journal.confirmAction(original) as ReviewRequired;
      expect(first.action.warnings.single.code, PulseWarning.oldMeasurement);
      store.journal.nextWarning = PulseWarning.unusualValue;
      final second = await journal.confirmAction(
        first.action,
        approved: true,
      ) as ReviewRequired;
      expect(second.action.warnings.single.code, PulseWarning.unusualValue);

      final bytes = await pending.readAsBytes();
      await expectLater(
        journal.confirmAction(first.action, approved: true),
        _throwsCode(ApiErrorCodes.actionExpired),
      );
      await expectLater(
        journal.cancelPendingAction(first.action),
        _throwsCode(ApiErrorCodes.actionExpired),
      );
      expect(await pending.readAsBytes(), orderedEquals(bytes));
      final recovered = await journal.recoverAction() as RecoveredReview;
      expect(recovered.action.warnings.single.code, PulseWarning.unusualValue);
      expect(store.journal.receipts, isEmpty);
      expect(store.journal.confirmed, hasLength(2));

      await journal.cancelPendingAction(recovered.action);
      expect(await pending.exists(), isFalse);
      expect(await journal.recoverAction(), isA<NoPendingAction>());
      await expectLater(
        journal.confirmAction(first.action, approved: true),
        _throwsCode(ApiErrorCodes.actionExpired),
      );
      expect(store.journal.receipts, isEmpty);
    },
  );

  test(
    'a failed authorized submission retries the same durable approval',
    () async {
      final journal = (await open()).journal;
      final action = await journal.prepareEvent(
        EventInput(key: 'event', kind: EventKind.needHelp),
      );
      final review = await journal.confirmAction(action) as ReviewRequired;
      final reviewed = await store.journal.decodePreparedAction(
        await pending.readAsBytes(),
      );
      store.journal.confirmError = storageFailure;
      await expectLater(
        journal.confirmAction(review.action, approved: true),
        _throwsCode(ApiErrorCodes.storageError),
      );
      final bytes = await pending.readAsBytes();
      final authorized = await store.journal.decodePreparedAction(bytes);
      expect(authorized.confirmation, ffi.PulseConfirmation.approved);
      expect(
        authorized.reviewFingerprint,
        orderedEquals(reviewed.reviewFingerprint),
      );
      expect(store.journal.receipts, isEmpty);

      await expectLater(
        journal.cancelPendingAction(action),
        _throwsCode(ApiErrorCodes.storageError),
      );
      expect(await pending.readAsBytes(), orderedEquals(bytes));
      final outcome = await journal.confirmAction(action) as ActionSaved;
      expect(outcome.receipt.key, action.key);
      expect(store.journal.confirmed, hasLength(2));
      expect(store.journal.confirmed, everyElement(same(authorized)));
      expect(store.journal.receipts, hasLength(1));
      expect(await pending.exists(), isFalse);
      expect(await journal.recoverAction(), isA<NoPendingAction>());
    },
  );

  for (final reopen in [false, true]) {
    test(
      'a lost committed receipt is delivered once (reopen: $reopen)',
      () async {
        final crew = FakeCrewApi(
          astronauts: const [
            ArchiveMember(astronautId: 'sample', name: 'DEMO'),
          ],
        );
        final first = await open(session: FakeRustSession(store, crew: crew));
        final preview = await first.crew.prepareImport(
          const ArchiveImport('sample'),
        );
        final journal = first.journal;
        final action = await journal.prepareRecord(mood());
        final other = await journal.prepareRecord(mood(key: 'other'));
        final pulse = await first.preparePulse(
          PulseInput(key: 'pulse', bpm: Bpm(74)),
        );
        store.journal.confirmResponseError = storageFailure;
        await expectLater(
          journal.confirmAction(action),
          _throwsCode(ApiErrorCodes.storageError),
        );
        final committed = store.journal.receipts.values.single;
        final bytes = await pending.readAsBytes();

        final blocked = _throwsCode(ApiErrorCodes.pendingAction);
        await expectLater(journal.confirmAction(other), blocked);
        await expectLater(first.confirmPulse(pulse), blocked);
        expect(
          (await first.recoverPulse() as PulseRecoveryBlocked).error.code,
          ApiErrorCodes.pendingAction,
        );
        await expectLater(journal.loadScenario(DemoScenario.routine), blocked);
        await expectLater(journal.clearDemo(), blocked);
        await expectLater(first.crew.confirmImport(preview), blocked);
        expect(crew.confirmed, isEmpty);
        expect(await pending.readAsBytes(), orderedEquals(bytes));
        expect(store.journal.confirmed, hasLength(1));

        if (reopen) {
          await first.close();
        }
        final resolving = reopen ? (await open()).journal : journal;
        final recovered = await resolving.recoverAction() as RecoveredAction;
        expect(recovered.receipt.key, committed.key);
        expect(recovered.receipt.entityId, committed.entityId);
        expect(store.journal.confirmed.map((action) => action.key), [
          'intent',
          'intent',
        ]);
        expect(store.journal.receipts.values.single, same(committed));
        expect(await pending.exists(), isFalse);
        expect(await resolving.recoverAction(), isA<NoPendingAction>());
      },
    );
  }

  test(
    'v2 submission excludes v1 and waits before closing their session',
    () async {
      final session = FakeRustSession(store);
      final adapter = await open(session: session);
      final pulse = await adapter.preparePulse(
        PulseInput(key: 'pulse', bpm: Bpm(72)),
      );
      final journal = adapter.journal;
      final action = await journal.prepareRecord(mood());
      final entered = Completer<void>();
      final release = Completer<void>();
      addTearDown(() {
        if (!release.isCompleted) {
          release.complete();
        }
      });
      store.journal.beforeConfirm = () {
        entered.complete();
        return release.future;
      };
      final saving = journal.confirmAction(action);
      await entered.future;
      await expectLater(
        adapter.confirmPulse(pulse),
        _throwsCode(ApiErrorCodes.busy),
      );
      await expectLater(journal.clearDemo(), _throwsCode(ApiErrorCodes.busy));
      final closing = adapter.close();
      final closedEarly = session.closed;
      await expectLater(
        journal.recoverAction(),
        _throwsCode(ApiErrorCodes.closed),
      );
      release.complete();

      expect(await saving, isA<ActionSaved>());
      await closing;
      expect(closedEarly, isFalse);
      expect(session.closed, isTrue);
      expect(await pending.exists(), isFalse);
      expect(store.confirmed, isEmpty);
    },
  );

  test('a v2 destination rejected during reopening is reported once', () async {
    final first = await open();
    final action = await first.journal.prepareRecord(mood());
    store.journal.confirmError = storageFailure;
    await expectLater(
      first.journal.confirmAction(action),
      _throwsCode(ApiErrorCodes.storageError),
    );
    await first.close();
    store.journal.confirmError = const ffi.ApiError(
      code: ApiErrorCodes.actionExpired,
      field: ApiFields.key,
      message: 'The destination changed.',
    );
    final reopened = await open();
    expect(await pending.exists(), isFalse);
    final recovery = await reopened.journal.recoverAction();
    expect(recovery, isA<RecoveryBlocked>());
    final rejected = recovery as RecoveryBlocked;
    expect(rejected.rejected, isTrue);
    final error = rejected.error;
    expect(error.code, ApiErrorCodes.actionExpired);
    expect(error.field, ApiFields.key);
    expect(error.isDefinitiveRejection, isTrue);
    expect(await reopened.journal.recoverAction(), isA<NoPendingAction>());
    expect(store.journal.receipts, isEmpty);
  });

  test(
    'a replaced DEMO invalidates an unconsumed restored correction',
    () async {
      final first = await open();
      store.journal.savingDemoCorrection = true;
      final action = await first.journal.prepareRecord(
        RecordInput(
          key: 'correction',
          value: const MoodValue(score: 7),
          replaces: 'demo-row',
        ),
      );
      store.journal.confirmResponseError = storageFailure;
      await expectLater(
        first.journal.confirmAction(action),
        _throwsCode(ApiErrorCodes.storageError),
      );
      await first.close();
      final reopened = await open();
      expect(await pending.exists(), isFalse);
      expect(store.journal.receipts.values.single.isDemo, isTrue);
      store.journal.receipts.clear();
      expect(await reopened.journal.recoverAction(), isA<NoPendingAction>());
    },
  );

  test('a definitive journal rejection clears the pending file', () async {
    final journal = (await open()).journal;
    final action = await journal.prepareRecord(mood());
    store.journal.confirmError = const ffi.ApiError(
      code: ApiErrorCodes.notFound,
      message: 'Fixture rejected before committing.',
    );
    await expectLater(
      journal.confirmAction(action),
      _throwsCode(ApiErrorCodes.notFound),
    );
    expect(await pending.exists(), isFalse);
    expect(await journal.recoverAction(), isA<NoPendingAction>());
    expect(store.journal.receipts, isEmpty);
    await journal.loadScenario(DemoScenario.routine);
    await journal.clearDemo();
    expect(store.journal.loadedDemos, [DemoScenario.routine]);
    expect(store.journal.demoClears, 1);
  });
}

Matcher _throwsCode(String code) =>
    throwsA(isA<ApiError>().having((error) => error.code, 'code', code));
