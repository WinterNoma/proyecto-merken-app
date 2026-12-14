import 'device/journal_session.dart';
import 'device/report_copy.dart';
import 'generated/api/journal.dart' as wire;
import 'journal/pending_actions.dart';
import 'journal/session_operations.dart';
import 'pulsys_api.dart';
import 'rust_mappers/journal_mapper.dart';

final class JournalAdapter implements JournalApi {
  JournalAdapter(this._session, this._pending, this._operations);

  static const _expired = ApiError(
    code: ApiErrorCodes.actionExpired,
    field: ApiFields.key,
    message: 'Review the latest preparation for this action.',
  );
  static const _unresolved = ApiError(
    code: ApiErrorCodes.storageError,
    message: 'Recover the authorized action before trying to discard it.',
  );

  final JournalSession _session;
  final PendingActions _pending;
  final SessionOperations _operations;
  final _preparations = Expando<PendingJournalAction>();
  ManualReceipt? _restoredReceipt;
  final _exports = Expando<bool>();
  ApiError? _startupRejection;

  Future<void> restore() async {
    final recovered = await recoverAction();
    if (recovered case RecoveredAction(:final receipt)) {
      _restoredReceipt = receipt;
    } else if (recovered case RecoveryBlocked(:final error, rejected: true)) {
      _startupRejection = error;
    }
  }

  @override
  Future<PreparedAction> prepareRecord(RecordInput input) =>
      _prepare(input.key, () => _session.prepareRecord(input));

  @override
  Future<PreparedAction> prepareEvent(EventInput input) =>
      _prepare(input.key, () => _session.prepareEvent(input));

  Future<PreparedAction> _prepare(
    String key,
    Future<wire.PreparedAction> Function() prepare,
  ) => _operations.run(() async {
    final pending = _pending.current;
    if (pending != null && (pending is PendingPulse || pending.key != key)) {
      throw pending.preventsOtherAction;
    }
    return _present(PendingJournalAction(await prepare()));
  });

  @override
  Future<ManualOutcome> confirmAction(
    PreparedAction action, {
    bool approved = false,
  }) => _operations.runExclusive(() => _confirm(action, approved: approved));

  Future<ManualOutcome> _confirm(
    PreparedAction action, {
    required bool approved,
  }) async {
    final original = _original(action);
    final pending = _matchingPending(original);
    if (pending != null && !pending.needsApproval) {
      return _submit(pending);
    }
    if (!approved && action.requiresConfirmation) {
      if (pending == null) {
        await _stage(original);
      }
      return ReviewRequired(action);
    }

    final authorized = PendingJournalAction(
      approved ? approveAction(original.action) : original.action,
      reviewed: original.action,
      permission: original.permission,
    );
    await _stage(authorized);
    return _submit(authorized);
  }

  PendingJournalAction _original(PreparedAction action) {
    final original = _preparations[action];
    if (original == null || original.permission.isRevoked) {
      throw _expired;
    }
    return original;
  }

  PendingJournalAction? _matchingPending(PendingJournalAction original) {
    final pending = _pending.current;
    if (pending == null) {
      return null;
    }
    if (pending is! PendingJournalAction || pending.key != original.key) {
      throw pending.preventsOtherAction;
    }
    if (!identical(pending.reviewed, original.action)) {
      throw _expired;
    }
    return pending;
  }

  Future<void> _stage(PendingJournalAction action) async {
    await _pending.stage(action);
    _restoredReceipt = null;
  }

  Future<ManualOutcome> _submit(PendingJournalAction authorized) async {
    final outcome = await _pending.submit(
      () => _session.confirmAction(authorized.action),
    );
    switch (outcome) {
      case wire.ManualOutcome_NeedsConfirmation(:final prepared):
        final review = PendingJournalAction(
          prepared,
          permission: authorized.permission,
        );
        final proposal = _present(review);
        await _stage(review);
        return ReviewRequired(proposal);
      case wire.ManualOutcome_Saved(:final receipt):
        final saved = manualReceiptFromRust(receipt);
        await _pending.clear();
        return ActionSaved(saved);
    }
  }

  @override
  Future<void> cancelPendingAction(PreparedAction action) =>
      _operations.runExclusive(() async {
        final pending = _matchingPending(_original(action));
        if (pending == null) {
          return;
        }
        if (!pending.needsApproval) {
          throw _unresolved;
        }
        await _pending.discard(pending);
        _restoredReceipt = null;
      });

  @override
  Future<ManualRecovery> recoverAction() => _operations.runExclusive(() async {
    PendingAction? pending;
    try {
      pending = await _pending.forRecovery();
      switch (pending) {
        case PendingPulse():
          return RecoveryBlocked(pending.preventsOtherAction);
        case PendingJournalAction(needsApproval: true):
          return RecoveredReview(_present(pending));
        case PendingJournalAction():
          final outcome = await _submit(pending);
          return switch (outcome) {
            ReviewRequired(:final action) => RecoveredReview(action),
            ActionSaved(:final receipt) => RecoveredAction(receipt),
          };
        case null:
          final rejection = _startupRejection;
          _startupRejection = null;
          if (rejection != null) {
            return RecoveryBlocked.rejected(rejection);
          }
          final receipt = _restoredReceipt;
          if (receipt != null &&
              receipt.isDemo &&
              !await _pending.hasDemoReceipt(receipt.key)) {
            _restoredReceipt = null;
            return const NoPendingAction();
          }
          _restoredReceipt = null;
          return switch (receipt) {
            final receipt? => RecoveredAction(receipt),
            null => const NoPendingAction(),
          };
      }
    } on ApiError catch (error) {
      if (pending is PendingJournalAction &&
          error.isDefinitiveRejection &&
          _pending.current == null) {
        return RecoveryBlocked.rejected(error);
      }
      return RecoveryBlocked(error);
    }
  });

  PreparedAction _present(PendingJournalAction action) {
    final prepared = preparedActionFromRust(action.action);
    _preparations[prepared] = action;
    return prepared;
  }

  @override
  Future<void> loadScenario(DemoScenario scenario) =>
      _changeDemo(() => _session.loadScenario(scenario));

  @override
  Future<void> clearDemo() => _changeDemo(_session.clearDemo);

  Future<void> _changeDemo(Future<void> Function() change) =>
      _operations.runExclusive(() async {
        if (_pending.current case final pending?) {
          throw pending.preventsOtherAction;
        }
        await change();
      });

  @override
  Future<List<RecordPoint>> listRecords(RecordQuery query) =>
      _operations.run(() => _session.listRecords(query));

  @override
  Future<List<EventPoint>> listEvents({int limit = 100}) =>
      _operations.run(() => _session.listEvents(limit: limit));

  @override
  Future<ExportReceipt> exportJson({bool includeTelemetry = false}) =>
      _operations.run(() async {
        final receipt = await _session.exportJson(
          includeTelemetry: includeTelemetry,
        );
        _exports[receipt] = true;
        return receipt;
      });

  @override
  Future<ExportCopyResult> saveExportCopy(ExportReceipt receipt) =>
      _operations.run(() {
        if (_exports[receipt] != true) {
          throw const ApiError(
            code: ApiErrorCodes.actionExpired,
            message: 'Generate a report in this session before saving a copy.',
          );
        }
        return saveReportCopy(receipt);
      });
}
