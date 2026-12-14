import 'package:flutter/foundation.dart';

import '../../platform/pulsys_api.dart';
import '../pulse/pulse_input_values.dart';

enum ManualFormPhase {
  checking,
  editing,
  preparing,
  review,
  sending,
  retrySave,
  discarding,
  retryDiscard,
  recoveryBlocked,
  recoveryRejected,
  saved,
}

typedef PrepareFormAction = Future<PreparedAction> Function(String key);

final class ManualFormAttempt extends ChangeNotifier {
  ManualFormAttempt(
    this._journal, {
    String Function()? keyGenerator,
    this.onHistoryChange,
  }) : _keyGenerator = keyGenerator ?? generateUuidV4;

  final JournalApi _journal;
  final VoidCallback? onHistoryChange;
  final String Function() _keyGenerator;
  ManualFormPhase _phase = ManualFormPhase.checking;
  _PendingReview? _pending;
  _PendingReview? _resume;
  ManualReceipt? _receipt;
  ApiError? _error;
  bool _earlierReceipt = false;
  bool _reviewChangedDestination = false;
  bool _recovering = false;
  bool _disposed = false;

  ManualFormPhase get phase => _phase;
  PreparedAction? get review =>
      _phase == ManualFormPhase.review ? _pending?.action : null;
  bool get earlierReview => _pending?.earlier ?? false;
  ManualReceipt? get receipt => _receipt;
  bool get earlierReceipt => _earlierReceipt;
  ApiError? get error => _error;
  bool get busy => switch (phase) {
    ManualFormPhase.checking ||
    ManualFormPhase.preparing ||
    ManualFormPhase.sending ||
    ManualFormPhase.discarding => true,
    _ => false,
  };
  bool get canLeave =>
      _resume == null &&
      switch (_phase) {
        ManualFormPhase.editing ||
        ManualFormPhase.recoveryBlocked ||
        ManualFormPhase.recoveryRejected ||
        ManualFormPhase.saved => true,
        _ => false,
      };

  Future<void> recover() async {
    if (_recovering || _disposed) {
      return;
    }
    _recovering = true;
    _transition(ManualFormPhase.checking);
    try {
      switch (await _journal.recoverAction()) {
        case NoPendingAction():
          _continueEditing();
        case RecoveredReview(:final action):
          final resumed = _resume;
          final earlier = resumed?.action.key != action.key;
          if (!earlier) {
            _resume = null;
          }
          _showReview(_PendingReview(action, earlier: earlier));
        case RecoveredAction(:final receipt):
          final earlier = _resume?.action.key != receipt.key;
          if (!earlier) {
            _resume = null;
          }
          _showReceipt(receipt, earlier: earlier);
        case RecoveryBlocked(:final error, :final rejected):
          _transition(
            rejected
                ? ManualFormPhase.recoveryRejected
                : ManualFormPhase.recoveryBlocked,
            error: error,
          );
      }
    } on ApiError catch (error) {
      _transition(ManualFormPhase.recoveryBlocked, error: error);
    } finally {
      _recovering = false;
    }
  }

  Future<void> submit(PrepareFormAction prepare) async {
    if (phase != ManualFormPhase.editing) {
      return;
    }
    final key = _keyGenerator();
    _transition(ManualFormPhase.preparing);
    final PreparedAction action;
    try {
      action = await prepare(key);
    } on ApiError catch (error) {
      if (_isBlockedByPending(error)) {
        await _resolveBlockingAction(error);
      } else {
        _reject(error);
      }
      return;
    }
    if (action.key != key) {
      _reject(
        const ApiError(
          code: ApiErrorCodes.idempotencyConflict,
          message: 'The prepared key differs from the requested key.',
        ),
      );
      return;
    }
    if (_disposed) {
      return;
    }
    if (!action.requiresConfirmation && _needsExplicitReview(action)) {
      _showReview(_PendingReview(action, staged: false));
      return;
    }
    await _send(_PendingReview(action));
  }

  bool _needsExplicitReview(PreparedAction action) =>
      _reviewChangedDestination ||
      action.content is EventContent ||
      action.demoToReplace != null ||
      action.warnings.isNotEmpty;

  Future<void> approve() async {
    final pending = _pending;
    if (phase == ManualFormPhase.review && pending != null) {
      await _send(
        _PendingReview(
          pending.action,
          earlier: pending.earlier,
          approved: true,
        ),
      );
    }
  }

  Future<void> retrySave() async {
    final pending = _pending;
    if (phase == ManualFormPhase.retrySave && pending != null) {
      await _send(pending, retrying: true);
    }
  }

  Future<void> _send(_PendingReview attempted, {bool retrying = false}) async {
    _pending = attempted;
    _transition(ManualFormPhase.sending);
    try {
      final outcome = await _journal.confirmAction(
        attempted.action,
        approved: attempted.approved,
      );
      switch (outcome) {
        case ReviewRequired(:final action):
          final same = action.key == attempted.action.key;
          if (!same) {
            _suspendOwnRetry(attempted, retrying: retrying);
          }
          _showReview(
            _PendingReview(action, earlier: attempted.earlier || !same),
          );
        case ActionSaved(:final receipt)
            when receipt.key == attempted.action.key:
          _showReceipt(receipt, earlier: attempted.earlier);
        case ActionSaved():
          _transition(ManualFormPhase.retrySave);
      }
    } on ApiError catch (error) {
      await _handleSendError(error, attempted, retrying: retrying);
    }
  }

  Future<void> _handleSendError(
    ApiError error,
    _PendingReview attempted, {
    required bool retrying,
  }) async {
    if (error.isDefinitiveRejection) {
      if (attempted.earlier) {
        _pending = null;
        _transition(ManualFormPhase.recoveryRejected, error: error);
      } else {
        _reject(error);
      }
    } else if (_isBlockedByPending(error)) {
      _suspendOwnRetry(attempted, retrying: retrying);
      await _resolveBlockingAction(error);
    } else {
      _transition(ManualFormPhase.retrySave, error: error);
    }
  }

  void _suspendOwnRetry(_PendingReview attempted, {required bool retrying}) {
    if (retrying && !attempted.earlier) {
      _resume = attempted;
    }
  }

  Future<void> _resolveBlockingAction(ApiError error) async {
    _pending = null;
    if (error.code == ApiErrorCodes.pendingPulse) {
      _transition(ManualFormPhase.recoveryBlocked, error: error);
    } else {
      await recover();
    }
  }

  bool _isBlockedByPending(ApiError error) =>
      error.code == ApiErrorCodes.pendingAction ||
      error.code == ApiErrorCodes.pendingPulse;

  Future<void> discardReview() async {
    final pending = _pending;
    if ((phase != ManualFormPhase.review &&
            phase != ManualFormPhase.retryDiscard) ||
        pending == null) {
      return;
    }
    _transition(ManualFormPhase.discarding);
    try {
      if (pending.staged) {
        await _journal.cancelPendingAction(pending.action);
      }
      _continueEditing();
    } on ApiError catch (error) {
      if (_isBlockedByPending(error) ||
          error.code == ApiErrorCodes.actionExpired) {
        await _resolveBlockingAction(error);
      } else {
        _transition(ManualFormPhase.retryDiscard, error: error);
      }
    }
  }

  void continueAfterReceipt() {
    if (phase == ManualFormPhase.saved && earlierReceipt) {
      _continueEditing();
    }
  }

  void clearError() {
    if (phase == ManualFormPhase.editing && _error != null) {
      _transition(ManualFormPhase.editing);
    }
  }

  void _continueEditing() {
    _receipt = null;
    _earlierReceipt = false;
    _pending = _resume;
    _resume = null;
    _transition(
      _pending == null ? ManualFormPhase.editing : ManualFormPhase.retrySave,
    );
  }

  void _reject(ApiError error) {
    _pending = null;
    _reviewChangedDestination |= error.code == ApiErrorCodes.actionExpired;
    _transition(ManualFormPhase.editing, error: error);
  }

  void _showReview(_PendingReview pending) {
    _pending = pending;
    _transition(ManualFormPhase.review);
  }

  void _showReceipt(ManualReceipt receipt, {required bool earlier}) {
    _pending = null;
    _receipt = receipt;
    _earlierReceipt = earlier;
    _transition(ManualFormPhase.saved);
  }

  void _transition(ManualFormPhase phase, {ApiError? error}) {
    _phase = phase;
    _error = error;
    if (phase == ManualFormPhase.saved ||
        phase == ManualFormPhase.retrySave ||
        phase == ManualFormPhase.recoveryBlocked) {
      onHistoryChange?.call();
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

final class _PendingReview {
  const _PendingReview(
    this.action, {
    this.earlier = false,
    this.staged = true,
    this.approved = false,
  });

  final PreparedAction action;
  final bool earlier;
  final bool staged;
  final bool approved;
}
