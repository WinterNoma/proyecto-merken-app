import 'dart:io';

import 'crew_adapter.dart';
import 'device/pending_pulse_file.dart';
import 'device/rust_session.dart';
import 'generated/api.dart' as ffi;
import 'journal/native_call.dart';
import 'journal/pending_actions.dart';
import 'journal/session_operations.dart';
import 'journal_adapter.dart';
import 'pulsys_api.dart';
import 'rust_mappers/evaluation_mapper.dart';
import 'rust_mappers/pulse_mapper.dart';

final class RustAdapter implements PulsysApi {
  RustAdapter._(this._session, Directory privateDirectory) {
    final journalSession = _session.journal;
    _pending = PendingActions(
      PendingPulseFile(privateDirectory),
      _session,
      journalSession,
    );
    _journal = JournalAdapter(journalSession, _pending, _operations);
  }

  static const _expired = ApiError(
    code: ApiErrorCodes.actionExpired,
    field: ApiFields.key,
    message: 'The pulse must be prepared again.',
  );
  static const _unresolved = ApiError(
    code: ApiErrorCodes.storageError,
    message: 'Recover the previous pulse before discarding or replacing it.',
  );

  final RustSession _session;
  final _operations = SessionOperations();
  late final PendingActions _pending;
  late final JournalAdapter _journal;
  // PreparedPulse.approve() keeps the same target instance.
  final _preparedByTarget = Expando<PendingPulse>();
  PulseReceipt? _lastReceipt;
  ApiError? _startupRejection;

  @override
  late final CrewApi crew = CrewAdapter(_session.crew, _pending, _operations);

  @override
  JournalApi get journal => _journal;

  static Future<RustAdapter> open({
    required Directory privateDirectory,
    required String appVersion,
  }) async {
    final session = await callRust(
      () => NativeRustSession.open(
        privateDirectory: privateDirectory,
        appVersion: appVersion,
      ),
    );
    return connect(session: session, privateDirectory: privateDirectory);
  }

  static Future<RustAdapter> connect({
    required RustSession session,
    required Directory privateDirectory,
  }) async {
    final adapter = RustAdapter._(session, privateDirectory);
    switch (await adapter._pending.read()) {
      case PendingPulse():
        final restored = await adapter.recoverPulse();
        if (restored case PulseRecoveryBlocked(:final error, rejected: true)) {
          adapter._startupRejection = error;
        }
      case PendingJournalAction():
        await adapter._journal.restore();
      case null:
        break;
    }
    return adapter;
  }

  @override
  Future<PulseRecovery> recoverPulse() => _operations.runExclusive(() async {
    PendingAction? pending;
    try {
      pending = await _pending.forRecovery();
      switch (pending) {
        case PendingJournalAction():
          return PulseRecoveryBlocked(pending.preventsOtherAction);
        case PendingPulse(needsApproval: true):
          return RecoveredPulse(_prepared(pending));
        case PendingPulse():
          final outcome = await _submit(pending);
          return switch (outcome) {
            NeedsConfirmation(:final prepared) => RecoveredPulse(prepared),
            Saved(:final receipt) => RecoveredReceipt(receipt),
          };
        case null:
          final rejection = _startupRejection;
          _startupRejection = null;
          if (rejection != null) {
            return PulseRecoveryBlocked.rejected(rejection);
          }
          if (_lastReceipt case PulseReceipt(isDemo: true, :final key)) {
            if (!await _pending.hasDemoReceipt(key)) _lastReceipt = null;
          }
          return switch (_lastReceipt) {
            final receipt? => RecoveredReceipt.cached(receipt),
            null => const NoPendingPulse(),
          };
      }
    } on ApiError catch (error) {
      if (pending is PendingPulse &&
          error.isDefinitiveRejection &&
          _pending.current == null) {
        return PulseRecoveryBlocked.rejected(error);
      }
      return PulseRecoveryBlocked(error);
    }
  });

  @override
  Future<void> cancelPendingPulse(PreparedPulse action) =>
      _operations.runExclusive(() => _cancelPendingPulse(action));

  Future<void> _cancelPendingPulse(PreparedPulse action) async {
    final pending = _pending.current;
    if (pending == null) {
      return;
    }
    if (pending is! PendingPulse) {
      throw pending.preventsOtherAction;
    }
    final original = _preparedByTarget[action.target];
    if (original == null ||
        !identical(original.permission, pending.permission) ||
        !matchesPulsePresentation(action, original.action) ||
        !isSamePulseIntent(original.action, pending.action)) {
      throw _expired;
    }
    if (!pending.needsApproval) {
      throw _unresolved;
    }
    if (!identical(original, pending)) {
      throw _expired;
    }
    await _pending.discard(pending);
    _lastReceipt = null;
  }

  @override
  Future<PreparedPulse> preparePulse(PulseInput input) =>
      _operations.run(() async {
        final action = await _session.preparePulse(pulseInputToRust(input));
        return _prepared(PendingPulse(action));
      });

  @override
  Future<SaveOutcome> confirmPulse(PreparedPulse action) =>
      _operations.runExclusive(() => _confirmPulse(action));

  Future<SaveOutcome> _confirmPulse(PreparedPulse action) async {
    final original = _preparedByTarget[action.target];
    if (original == null ||
        original.permission.isRevoked ||
        !matchesPulsePresentation(action, original.action)) {
      throw _expired;
    }
    final pending = _pending.current;
    if (pending is PendingJournalAction) {
      throw pending.preventsOtherAction;
    }
    return pending is PendingPulse
        ? _confirmWithPending(original, pending, presentation: action)
        : _confirmPrepared(original, presentation: action);
  }

  Future<SaveOutcome> _confirmWithPending(
    PendingPulse original,
    PendingPulse pending, {
    required PreparedPulse presentation,
  }) async {
    if (pending.key != original.key) {
      if (!pending.needsApproval) {
        throw _unresolved;
      }
      return NeedsConfirmation(_prepared(pending));
    }
    if (!isSamePulseIntent(original.action, pending.action)) {
      throw const ApiError(
        code: ApiErrorCodes.idempotencyConflict,
        field: ApiFields.key,
        message: 'The key belongs to another pending pulse.',
      );
    }
    if (!pending.needsApproval) {
      return _submit(pending);
    }
    if (!identical(original, pending)) {
      throw _expired;
    }
    return presentation.approved
        ? _confirmPrepared(pending, presentation: presentation)
        : NeedsConfirmation(_prepared(pending));
  }

  Future<SaveOutcome> _confirmPrepared(
    PendingPulse original, {
    required PreparedPulse presentation,
  }) async {
    final next = PendingPulse(
      withPulseApproval(original.action, action: presentation),
      permission: original.permission,
    );
    // Rust can replay an existing receipt for a required review without a new write.
    if (!next.needsApproval) {
      await _stage(next);
    }
    return _submit(next);
  }

  Future<void> _stage(PendingPulse pending) async {
    await _pending.stage(pending);
    _lastReceipt = null;
  }

  Future<SaveOutcome> _submit(PendingPulse action) async {
    final outcome = await _pending.submit(
      () => _session.confirmPulse(action.action),
    );
    switch (outcome) {
      case ffi.SaveOutcome_NeedsConfirmation(:final prepared):
        final review = PendingPulse(prepared, permission: action.permission);
        final proposal = _prepared(review);
        await _stage(review);
        return NeedsConfirmation(proposal);
      case ffi.SaveOutcome_Saved(:final receipt):
        final saved = pulseReceiptFromRust(receipt);
        await _pending.clear();
        _lastReceipt = saved;
        return Saved(saved);
    }
  }

  @override
  Future<List<PulsePoint>> effectivePulseHistory([HistoryQuery? query]) =>
      _operations.run(() async {
        final points = await _session.effectivePulseHistory(
          historyQueryToRust(query),
        );
        return List<PulsePoint>.unmodifiable(points.map(pulsePointFromRust));
      });

  @override
  Future<ZoneSnapshot> zoneStatus() => _operations.run(() async {
    final snapshot = await _session.zoneStatus();
    return zoneSnapshotFromRust(snapshot);
  });

  @override
  Future<void> close() => _operations.close(_session.close);

  PreparedPulse _prepared(PendingPulse action) {
    final prepared = preparedPulseFromRust(action.action);
    _preparedByTarget[prepared.target] = action;
    return prepared;
  }
}
