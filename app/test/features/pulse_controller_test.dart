import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulsys/features/pulse/pulse_controller.dart';
import 'package:pulsys/features/pulse/pulse_form_validation.dart'
    show validatePulseForm;
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_pulsys_api.dart';

void main() {
  PulseController controller(PulsysApi api) {
    var next = 0;
    final result = PulseController(
      api: api,
      keyGenerator: () => 'intent-${next++}',
    );
    addTearDown(result.dispose);
    result.updateBpm('73.5');
    return result;
  }

  test('completed intent stays locked until the content changes', () async {
    final api = FakePulsysApi();
    final pulse = controller(api);
    final key = pulse.currentIntentKey;
    await pulse.submit();
    await pulse.submit();

    expect(pulse.currentIntentKey, key);
    expect(pulse.phase, PulseFormPhase.saved);
    expect(pulse.canSubmit, isFalse);
    expect(api.confirmedActions, hasLength(1));
    expect(api.historySnapshot, hasLength(1));

    pulse.updateBpm('74');
    expect(pulse.currentIntentKey, isNot(key));
    expect(pulse.canSubmit, isTrue);
    await pulse.submit();
    expect(api.historySnapshot, hasLength(2));
  });

  test(
    'expired intent reviews the new target once and retries its approval',
    () async {
      final api = FakePulsysApi(astronautId: 'previous');
      api.enqueueConfirmError(
        const ApiError(
          code: ApiErrorCodes.actionExpired,
          field: ApiFields.key,
          message: 'Expired target',
        ),
      );
      final pulse = controller(api);
      await pulse.submit();
      final old = api.confirmedActions.single;
      expect(pulse.bpmText, '73.5');
      api.astronautId = 'current';
      await pulse.submit();

      expect(api.preparedInputs, hasLength(2));
      expect(api.confirmedActions, hasLength(1));
      expect(pulse.currentIntentKey, isNot(old.key));
      expect(
        pulse.pendingConfirmation?.target,
        const LocalPulseTarget(storeId: 'fake-store-1', astronautId: 'current'),
      );
      expect(api.historySnapshot, isEmpty);
      api.enqueueConfirmError(
        const ApiError(
          code: ApiErrorCodes.storageError,
          message: 'Response lost after approving the new target',
        ),
        saveBeforeThrowing: true,
      );
      await pulse.confirmPending();
      final approved = api.confirmedActions.last;
      final saved = api.historySnapshot.single;
      expect(approved.approved, isTrue);
      expect(pulse.phase, PulseFormPhase.error);
      expect(pulse.canEdit, isFalse);
      expect(pulse.canSubmit, isTrue);

      pulse.updateBpm('74');
      pulse.updateNote('Other reading');
      expect(pulse.bpmText, '73.5');
      expect(pulse.noteText, isEmpty);
      expect(pulse.currentIntentKey, approved.key);

      await pulse.submit();
      expect(pulse.pendingConfirmation, isNull);
      expect(pulse.phase, PulseFormPhase.saved);
      expect(api.preparedInputs, hasLength(2));
      expect(api.confirmedActions, hasLength(3));
      expect(api.confirmedActions.last, same(approved));
      expect(api.historySnapshot.single.recordId, saved.recordId);
      expect(pulse.lastReceipt?.recordId, saved.recordId);
      await pulse.cancelConfirmation();
      expect(api.cancelledActions, isEmpty);
    },
  );

  test('transient failure retries the identical prepared action', () async {
    final api = FakePulsysApi();
    api.enqueueConfirmError(
      const ApiError(
        code: ApiErrorCodes.storageError,
        message: 'Temporary failure',
      ),
    );
    final pulse = controller(api);
    await pulse.submit();
    final first = api.confirmedActions.single;
    await pulse.submit();

    expect(api.preparedInputs, hasLength(1));
    expect(identical(api.confirmedActions.last, first), isTrue);
    expect(api.historySnapshot, hasLength(1));
  });

  test('a definitive rejection allows editing a new intent', () async {
    final api = FakePulsysApi();
    api.enqueueConfirmError(
      const ApiError(
        code: ApiErrorCodes.idempotencyConflict,
        field: ApiFields.key,
        message: 'Key already used',
      ),
    );
    final pulse = controller(api);
    await pulse.submit();
    expect(pulse.generalError, PulseSubmitError.idempotencyConflict);
    expect(pulse.canEdit, isTrue);
    final rejectedKey = pulse.currentIntentKey;
    pulse.updateBpm('74');
    await pulse.submit();
    expect(api.confirmedActions.last.key, isNot(rejectedKey));
    expect(pulse.history.single.bpm, Bpm(74));
  });

  test('recovered intent reaches confirmation and cancellation', () async {
    final api = FakePulsysApi();
    final action = await api.preparePulse(
      PulseInput(key: 'recovered', bpm: Bpm(201)),
    );
    api.recovery = RecoveredPulse(action);
    final pulse = controller(api);
    await pulse.recoverAndRefresh();

    expect(pulse.phase, PulseFormPhase.confirming);
    expect(pulse.bpmText, '201');
    expect(pulse.currentIntentKey, 'recovered');
    expect(api.historySnapshot, isEmpty);
    await pulse.cancelConfirmation();
    expect(api.cancelledActions.single.key, 'recovered');
    expect(pulse.phase, PulseFormPhase.editing);
    expect(api.historySnapshot, isEmpty);
  });

  test(
    'continuing after a rejected recovery retires the old attempt',
    () async {
      final api = FakePulsysApi();
      final pulse = controller(api);
      api.enqueueConfirmError(
        const ApiError(
          code: ApiErrorCodes.storageError,
          message: 'Save outcome is unknown',
        ),
      );
      await pulse.submit();
      final earlier = api.confirmedActions.single;
      api.recovery = const PulseRecoveryBlocked.rejected(
        ApiError(
          code: ApiErrorCodes.invalidValue,
          message: 'Earlier rejection',
        ),
      );

      await pulse.recoverAndRefresh();
      expect(pulse.recoveryRejected, isTrue);
      expect(pulse.pendingConfirmation, isNull);
      expect(pulse.canSubmit, isFalse);

      api.recovery = const NoPendingPulse();
      await pulse.recoverAndRefresh();
      expect(pulse.recoveryError, isNull);
      expect(pulse.recoveryRejected, isFalse);
      expect(pulse.canEdit, isTrue);
      expect(api.confirmedActions, hasLength(1));
      expect(api.historySnapshot, isEmpty);

      await pulse.submit();
      expect(api.preparedInputs, hasLength(2));
      expect(pulse.lastReceipt?.key, isNot(earlier.key));
      expect(api.historySnapshot, hasLength(1));
    },
  );

  test(
    'history and status retry independently while receipt stays visible',
    () async {
      final api = FakePulsysApi();
      final pulse = controller(api);
      await pulse.submit();
      final receipt = pulse.lastReceipt;
      final snapshot = pulse.zoneSnapshot;
      api.enqueueHistoryError(
        const ApiError(code: 'storage_error', message: 'History failed'),
      );
      api.enqueueZoneStatusError(
        const ApiError(code: 'storage_error', message: 'Status failed'),
      );
      await pulse.refreshOverview();

      expect(pulse.historyLoadFailed, isTrue);
      expect(pulse.zonesLoadFailed, isTrue);
      expect(pulse.zoneSnapshot, same(snapshot));
      expect(pulse.lastReceipt, same(receipt));
      final statusCalls = api.zoneStatusCalls;
      await pulse.refreshHistory();
      expect(pulse.historyLoadFailed, isFalse);
      expect(pulse.zonesLoadFailed, isTrue);
      expect(api.zoneStatusCalls, statusCalls);
      final historyCalls = api.historyQueries.length;
      await pulse.refreshZones();
      expect(pulse.zonesLoadFailed, isFalse);
      expect(api.historyQueries, hasLength(historyCalls));
      expect(pulse.lastReceipt, same(receipt));
    },
  );
  test(
    'transient failure keeps the exact explicitly approved action',
    () async {
      final api = FakePulsysApi();
      api.enqueuePrepareWarnings(const <PulseWarning>[
        PulseWarning(code: PulseWarning.unusualValue, ruleId: 'fixture'),
      ]);
      final pulse = controller(api);
      await pulse.submit();
      api.enqueueConfirmError(
        const ApiError(
          code: ApiErrorCodes.storageError,
          message: 'Temporary failure after approval',
        ),
      );
      await pulse.confirmPending();
      final approved = api.confirmedActions.last;
      expect(approved.approved, isTrue);
      await pulse.submit();
      expect(api.confirmedActions.last, same(approved));
      expect(api.preparedInputs, hasLength(1));
      expect(api.historySnapshot, hasLength(1));
    },
  );
  test(
    'lost response keeps the attempt through edits and correction',
    () async {
      final api = FakePulsysApi();
      final pulse = controller(api);
      await pulse.submit();
      final original = pulse.history.single;
      pulse.startNewReading();
      pulse.updateBpm('73.5');
      api.enqueueConfirmError(
        const ApiError(
          code: ApiErrorCodes.storageError,
          message: 'Response lost after save',
        ),
        saveBeforeThrowing: true,
      );
      await pulse.submit();
      final key = pulse.currentIntentKey;
      final prepared = api.confirmedActions.last;
      final saved = api.historySnapshot.last;
      expect(pulse.canStartNewReading, isFalse);
      pulse.startNewReading();
      pulse.updateBpm('74');
      pulse.updateMeasuredAt('2026-11-18 12:34');
      pulse.updateNote('Different reading');
      pulse.startCorrection(original);
      expect(pulse.currentIntentKey, key);
      expect(pulse.bpmText, '73.5');
      expect(pulse.measuredAtText, isEmpty);
      expect(pulse.noteText, isEmpty);
      expect(pulse.replaces, isNull);
      expect(pulse.canEdit, isFalse);
      expect(pulse.canSubmit, isTrue);
      await pulse.submit();
      expect(api.confirmedActions.last, same(prepared));
      expect(pulse.lastReceipt?.recordId, saved.recordId);
      expect(pulse.canSubmit, isFalse);
      await pulse.submit();
      expect(api.historySnapshot, hasLength(2));
      expect(api.confirmedActions, hasLength(3));
      pulse.startNewReading();
      expect(pulse.currentIntentKey, isNot(key));
      expect(pulse.phase, PulseFormPhase.editing);
      expect(pulse.bpmText, isEmpty);
      expect(pulse.measuredAtText, isEmpty);
      expect(pulse.noteText, isEmpty);
      expect(pulse.replaces, isNull);
      expect(pulse.lastReceipt, isNull);
    },
  );

  test('older overview cannot overwrite the refresh after a save', () async {
    final fake = FakePulsysApi();
    final staleStatus = await fake.zoneStatus();
    final api = _DelayedOverviewApi(fake);
    final pulse = controller(api);
    final beforeSave = pulse.refreshOverview();
    await pulse.submit();
    final receipt = pulse.lastReceipt;
    expect(pulse.history.single.recordId, receipt?.recordId);
    expect(pulse.zoneSnapshot?.isStoreEmpty, isFalse);

    api.firstHistory.complete(const <PulsePoint>[]);
    api.firstStatus.complete(staleStatus);
    await beforeSave;
    expect(pulse.history.map((point) => point.recordId), [receipt?.recordId]);
    expect(pulse.zoneSnapshot?.isStoreEmpty, isFalse);
    expect(pulse.lastReceipt, same(receipt));
    expect(pulse.historyLoading, isFalse);
  });

  test('bpm-only correction preserves the instant and note', () async {
    final measuredAtUtc = DateTime.utc(2026, 11, 18, 12, 34, 56, 789);
    final api = FakePulsysApi(clock: () => measuredAtUtc);
    final pulse = controller(api);
    pulse.updateNote('Synthetic note');
    await pulse.submit();
    final original = pulse.history.single;
    pulse.startCorrection(original);
    pulse.updateBpm('74');
    await pulse.submit();
    expect(api.preparedInputs.last.measuredAtUtc, measuredAtUtc);
    expect(api.preparedInputs.last.note, 'Synthetic note');
    expect(pulse.history.single.note, 'Synthetic note');
    expect(pulse.lastReceipt?.measuredAtUtc, measuredAtUtc);
    expect(pulse.history.single.measuredAtUtc, measuredAtUtc);
    expect(pulse.history.single.replaces, original.recordId);
    expect(pulse.history.single.rootId, original.rootId);
  });

  test('editing correction time replaces the preserved instant', () async {
    final measuredAtUtc = DateTime.utc(2026, 11, 18, 12, 34, 56, 789);
    final api = FakePulsysApi(clock: () => measuredAtUtc);
    final pulse = controller(api);
    await pulse.submit();
    pulse.startCorrection(pulse.history.single);
    pulse.updateBpm('74');
    pulse.updateMeasuredAt('2026-11-18 12:35');
    await pulse.submit();
    final editedAtUtc = DateTime.utc(2026, 11, 18, 12, 35);
    expect(api.preparedInputs.last.measuredAtUtc, editedAtUtc);
    expect(pulse.lastReceipt?.measuredAtUtc, editedAtUtc);
  });

  test('invalid or cleared time never reuses the preserved instant', () async {
    var nowUtc = DateTime.utc(2026, 11, 18, 12, 34, 56, 789);
    final originalAtUtc = nowUtc;
    final api = FakePulsysApi(clock: () => nowUtc);
    final pulse = controller(api);
    await pulse.submit();
    pulse.startCorrection(pulse.history.single);
    pulse.updateBpm('74');
    pulse.updateMeasuredAt('invalid');
    await pulse.submit();
    expect(pulse.measuredAtError, TimeValidationError.invalidFormat);
    expect(api.preparedInputs, hasLength(1));
    nowUtc = DateTime.utc(2026, 11, 18, 13, 0, 1, 123);
    pulse.updateMeasuredAt('');
    await pulse.submit();
    expect(api.preparedInputs.last.measuredAtUtc, isNull);
    expect(pulse.lastReceipt?.measuredAtUtc, nowUtc);
    expect(pulse.lastReceipt?.measuredAtUtc, isNot(originalAtUtc));
  });

  test('validation preserves decimal, UTC seconds and Unicode note length', () {
    final note = '🚀' * PulseController.maxNoteLength;
    for (final bpm in <String>['73,5', '73.5']) {
      final valid = validatePulseForm(
        key: 'validation',
        bpmText: ' $bpm ',
        measuredAtText: '2024-02-29T12:34:56z',
        noteText: ' $note ',
      );
      expect(valid.input?.bpm, Bpm(73.5));
      expect(valid.input?.measuredAtUtc, DateTime.utc(2024, 2, 29, 12, 34, 56));
      expect(valid.input?.note, note);
    }

    final invalid = validatePulseForm(
      key: 'validation',
      bpmText: '7,3.5',
      measuredAtText: '2026-02-29 12:34',
      noteText: '$note🚀',
    );
    expect(invalid.input, isNull);
    expect(invalid.bpmError, BpmValidationError.invalid);
    expect(invalid.measuredAtError, TimeValidationError.invalidFormat);
    expect(invalid.noteError, NoteValidationError.tooLong);
  });
}

final class _DelayedOverviewApi implements PulsysApi {
  _DelayedOverviewApi(this.delegate);

  final FakePulsysApi delegate;

  @override
  CrewApi get crew => delegate.crew;

  @override
  JournalApi get journal => delegate.journal;
  final firstHistory = Completer<List<PulsePoint>>();
  final firstStatus = Completer<ZoneSnapshot>();
  bool _delayHistory = true;
  bool _delayStatus = true;

  @override
  Future<List<PulsePoint>> effectivePulseHistory([HistoryQuery? query]) {
    if (_delayHistory) {
      _delayHistory = false;
      return firstHistory.future;
    }
    return delegate.effectivePulseHistory(query);
  }

  @override
  Future<ZoneSnapshot> zoneStatus() {
    if (_delayStatus) {
      _delayStatus = false;
      return firstStatus.future;
    }
    return delegate.zoneStatus();
  }

  @override
  Future<PulseRecovery> recoverPulse() => delegate.recoverPulse();

  @override
  Future<void> cancelPendingPulse(PreparedPulse action) =>
      delegate.cancelPendingPulse(action);

  @override
  Future<PreparedPulse> preparePulse(PulseInput input) =>
      delegate.preparePulse(input);

  @override
  Future<SaveOutcome> confirmPulse(PreparedPulse action) =>
      delegate.confirmPulse(action);

  @override
  Future<void> close() => delegate.close();
}
