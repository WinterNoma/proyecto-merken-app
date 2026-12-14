import 'dart:async';
import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge.dart' show FrbException;

import 'device/pending_pulse_file.dart';
import 'device/rust_session.dart';
import 'generated/api.dart' as ffi;
import 'pulsys_api.dart';
import 'rust_mappers/evaluation_mapper.dart';
import 'rust_mappers/pulse_mapper.dart';

final class RustAdapter implements PulsysApi {
  RustAdapter._(this._session, this._pendingFile);

  static const _closed = ApiError(
    code: ApiErrorCodes.closed,
    message: 'The store session is closed.',
  );
  static const _busy = ApiError(
    code: ApiErrorCodes.busy,
    message: 'A pending pulse operation is already in progress.',
  );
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
  PulseRecovery _recovery = const NoPendingPulse();
  final PendingPulseFile _pendingFile;
  // PreparedPulse.approve() keeps the same target instance.
  final _preparedByTarget = Expando<ffi.PreparedPulse>();
  ffi.PreparedPulse? _pendingAction;
  Future<void>? _pendingOperation;
  Future<void>? _closing;

  static Future<RustAdapter> open({
    required Directory privateDirectory,
    required String appVersion,
  }) async {
    final session = await _call(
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
    final adapter = RustAdapter._(session, PendingPulseFile(privateDirectory));
    await adapter._restorePending();
    return adapter;
  }

  @override
  Future<PulseRecovery> recoverPulse() => _withPendingOperation(() async {
    final pending = _pendingAction;
    if (_recovery is PulseRecoveryBlocked ||
        pending != null && !_awaitsApproval(pending)) {
      await _restorePending();
    }
    return _recovery;
  });

  @override
  Future<void> cancelPendingPulse(PreparedPulse action) =>
      _withPendingOperation(() => _cancelPendingPulse(action));

  Future<void> _cancelPendingPulse(PreparedPulse action) async {
    if (_recovery case PulseRecoveryBlocked(:final error)) {
      throw error;
    }
    final pending = _pendingAction;
    if (pending == null) {
      return;
    }
    final original = _preparedByTarget[action.target];
    if (original == null || !isSamePulseIntent(original, pending)) {
      throw _expired;
    }
    if (!_awaitsApproval(pending)) {
      throw _unresolved;
    }
    await _clearPending();
    _recovery = const NoPendingPulse();
  }

  @override
  Future<PreparedPulse> preparePulse(PulseInput input) async {
    _ensureOpen();
    final action = await _call(
      () => _session.preparePulse(pulseInputToRust(input)),
    );
    return _prepared(action);
  }

  @override
  Future<SaveOutcome> confirmPulse(PreparedPulse action) =>
      _withPendingOperation(() => _confirmPulse(action));

  Future<SaveOutcome> _confirmPulse(PreparedPulse action) async {
    final original = _preparedByTarget[action.target];
    if (original == null || !matchesPulsePresentation(action, original)) {
      throw _expired;
    }

    final outcome = await _confirmPrepared(
      withPulseApproval(original, action: action),
    );
    return switch (outcome) {
      ffi.SaveOutcome_NeedsConfirmation(:final prepared) => NeedsConfirmation(
        _prepared(prepared),
      ),
      ffi.SaveOutcome_Saved(:final receipt) => Saved(
        pulseReceiptFromRust(receipt),
      ),
    };
  }

  Future<ffi.SaveOutcome> _confirmPrepared(ffi.PreparedPulse action) async {
    if (_recovery case PulseRecoveryBlocked(:final error)) {
      throw error;
    }
    final pending = _pendingAction;
    if (pending != null && pending.key != action.key) {
      if (!_awaitsApproval(pending)) {
        throw _unresolved;
      }
      return ffi.SaveOutcome.needsConfirmation(prepared: pending);
    }
    if (pending != null && !isSamePulseIntent(action, pending)) {
      throw const ApiError(
        code: ApiErrorCodes.idempotencyConflict,
        field: ApiFields.key,
        message: 'The key belongs to another pending pulse.',
      );
    }
    if (pending != null && !_awaitsApproval(pending)) {
      return _submitPending(pending);
    }
    if (pending == null && _awaitsApproval(action)) {
      return _submit(action);
    }

    await _stagePending(action);
    return _submitPending(action);
  }

  Future<void> _stagePending(ffi.PreparedPulse action) async {
    final bytes = await _call(() => _session.encodePreparedPulse(action));
    await _pendingFile.stage(bytes);
    _pendingAction = action;
    _recovery = _awaitsApproval(action)
        ? RecoveredPulse(_prepared(action))
        : const NoPendingPulse();
  }

  Future<ffi.SaveOutcome> _submit(ffi.PreparedPulse action) =>
      _call(() => _session.confirmPulse(action));

  Future<ffi.SaveOutcome> _submitPending(ffi.PreparedPulse action) async {
    final ffi.SaveOutcome outcome;
    try {
      outcome = await _submit(action);
    } on ApiError catch (error) {
      if (_isDefinitive(error)) {
        await _clearPending();
        _recovery = const NoPendingPulse();
      }
      rethrow;
    }
    switch (outcome) {
      case ffi.SaveOutcome_NeedsConfirmation(:final prepared):
        await _stagePending(prepared);
      case ffi.SaveOutcome_Saved(:final receipt):
        final recovered = RecoveredReceipt(pulseReceiptFromRust(receipt));
        await _clearPending();
        _recovery = recovered;
    }
    return outcome;
  }

  Future<void> _restorePending() async {
    try {
      final action = _pendingAction ?? await _readPending();
      if (action == null) {
        _recovery = const NoPendingPulse();
        return;
      }
      _pendingAction = action;
      if (_awaitsApproval(action)) {
        _recovery = RecoveredPulse(_prepared(action));
        return;
      }
      await _submitPending(action);
    } on ApiError catch (error) {
      _recovery = PulseRecoveryBlocked(error);
    }
  }

  Future<ffi.PreparedPulse?> _readPending() async {
    final bytes = await _pendingFile.read();
    if (bytes == null) {
      return null;
    }
    return _call(() => _session.decodePreparedPulse(bytes));
  }

  Future<void> _clearPending() async {
    await _pendingFile.clear();
    _pendingAction = null;
  }

  @override
  Future<List<PulsePoint>> effectivePulseHistory([HistoryQuery? query]) async {
    _ensureOpen();
    final points = await _call(
      () => _session.effectivePulseHistory(historyQueryToRust(query)),
    );
    return List<PulsePoint>.unmodifiable(points.map(pulsePointFromRust));
  }

  @override
  Future<ZoneSnapshot> zoneStatus() async {
    _ensureOpen();
    final snapshot = await _call(_session.zoneStatus);
    return zoneSnapshotFromRust(snapshot);
  }

  @override
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    final pending = _pendingOperation;
    if (pending != null) {
      await pending;
    }
    await _call(_session.close);
  }

  Future<T> _withPendingOperation<T>(Future<T> Function() operation) async {
    _ensureOpen();
    if (_pendingOperation != null) {
      throw _busy;
    }
    final completion = Completer<void>();
    _pendingOperation = completion.future;
    try {
      return await operation();
    } finally {
      _pendingOperation = null;
      completion.complete();
    }
  }

  void _ensureOpen() {
    if (_closing != null) {
      throw _closed;
    }
  }

  PreparedPulse _prepared(ffi.PreparedPulse action) {
    final prepared = preparedPulseFromRust(action);
    _preparedByTarget[prepared.target] = action;
    return prepared;
  }
}

bool _awaitsApproval(ffi.PreparedPulse action) =>
    action.confirmation == ffi.PulseConfirmation.required_;

Future<T> _call<T>(Future<T> Function() operation) async {
  try {
    return await operation();
  } on ffi.ApiError catch (error) {
    throw ApiError(
      code: error.code,
      field: error.field,
      message: error.message,
    );
  } on FrbException {
    throw const ApiError(
      code: ApiErrorCodes.storageError,
      message: 'The native store operation failed.',
    );
  }
}

bool _isDefinitive(ApiError error) => switch (error.code) {
  ApiErrorCodes.actionExpired ||
  ApiErrorCodes.idempotencyConflict ||
  ApiErrorCodes.invalidValue ||
  ApiErrorCodes.notFound ||
  'unresolved_root' => true,
  _ => false,
};
