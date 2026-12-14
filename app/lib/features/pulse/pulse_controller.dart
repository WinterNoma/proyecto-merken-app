import 'package:flutter/foundation.dart';

import '../../platform/pulsys_api.dart';
import 'pulse_form_validation.dart';
import 'pulse_input_values.dart';

export 'pulse_form_validation.dart'
    show BpmValidationError, NoteValidationError, TimeValidationError;

enum PulseFormPhase { editing, confirming, submitting, saved, error }

enum PulseStatusLoad {
  loading,
  current,
  failed,
  retrying;

  bool get unavailable => this == failed || this == retrying;
}

enum PulseSubmitError {
  idempotencyConflict,
  actionExpired,
  localServiceUnavailable,
  storageBusy,
  pendingAction,
  notFoundReplaces,
  genericSave,
}

final class PulseController extends ChangeNotifier {
  PulseController({
    required this.api,
    String Function()? keyGenerator,
    this.onHistoryChange,
  }) : _keyGenerator = keyGenerator ?? generateUuidV4 {
    _intentKey = _keyGenerator();
  }

  static const int maxNoteLength = maxPulseNoteLength;
  static const int defaultHistoryLimit = 50;

  final PulsysApi api;
  final VoidCallback? onHistoryChange;
  final String Function() _keyGenerator;

  String _bpmText = '';
  String _measuredAtText = '';
  DateTime? _preservedMeasuredAtUtc;
  String _noteText = '';
  late String _intentKey;
  bool _intentSubmitted = false;
  PreparedPulse? _pendingPrepared;
  String? _replaces;
  PulsePoint? _correction;
  bool _reviewDestination = false;
  bool? _reviewedDemo;
  bool _recovering = false;
  PulseRecoveryBlocked? _recoveryBlock;

  PulseFormPhase _phase = PulseFormPhase.editing;
  BpmValidationError? _bpmError;
  TimeValidationError? _measuredAtError;
  NoteValidationError? _noteError;
  PulseSubmitError? _generalError;
  PulseReceipt? _lastReceipt;

  List<PulsePoint> _history = const <PulsePoint>[];
  bool _historyLoading = false;
  bool _historyLoadFailed = false;
  int _historyRequest = 0;
  ZoneSnapshot? _zoneSnapshot;
  PulseStatusLoad _statusLoad = PulseStatusLoad.loading;
  int _zonesRequest = 0;
  bool _disposed = false;

  PulseFormPhase get phase => _phase;
  bool get isSubmitting => _phase == PulseFormPhase.submitting;
  BpmValidationError? get bpmError => _bpmError;
  TimeValidationError? get measuredAtError => _measuredAtError;
  NoteValidationError? get noteError => _noteError;
  PulseSubmitError? get generalError => _generalError;
  PulseReceipt? get lastReceipt => _lastReceipt;
  PreparedPulse? get pendingConfirmation =>
      _phase == PulseFormPhase.confirming ? _pendingPrepared : null;
  List<PulsePoint> get history => _history;
  bool get historyLoading => _historyLoading;
  bool get historyLoadFailed => _historyLoadFailed;
  ZoneSnapshot? get zoneSnapshot => _zoneSnapshot;
  PulseStatusLoad get statusLoad => _statusLoad;
  bool get zonesLoadFailed => _statusLoad.unavailable;
  String get currentIntentKey => _intentKey;
  String get bpmText => _bpmText;
  String get measuredAtText => _measuredAtText;
  String get noteText => _noteText;
  String? get replaces => _replaces;

  bool? get diaryIsDemo =>
      _zoneSnapshot?.isDemo ??
      _lastReceipt?.isDemo ??
      _history.firstOrNull?.isDemo ??
      _reviewedDemo;

  bool? get correctionIsDemo {
    if (_replaces == null) return null;
    return switch (_pendingPrepared) {
      final prepared? => prepared.target is DemoPulseTarget,
      null => _correction?.isDemo,
    };
  }

  DateTime? get originalObservationAtUtc {
    final correction = _correction;
    return correction != null && correction.source.isObservationTime
        ? correction.measuredAtUtc
        : null;
  }

  bool get correctionSourceUnknown => _replaces != null && _correction == null;

  RecordSource? reviewTimeSource(PreparedPulse prepared) {
    if (correctionSourceUnknown) return null;
    return originalObservationAtUtc == prepared.measuredAtUtc
        ? RecordSource.simulatedFeedCorrection
        : RecordSource.form;
  }

  ApiError? get recoveryError => _recoveryBlock?.error;
  bool get recoveryRejected => _recoveryBlock?.rejected ?? false;
  bool get canLeaveForm =>
      !isSubmitting && !_recovering && _phase != PulseFormPhase.confirming;
  bool get _canUseForm => canLeaveForm && _recoveryBlock == null;
  bool get canEdit => _canUseForm && _pendingPrepared == null;
  bool get canSubmit => _canUseForm && _phase != PulseFormPhase.saved;
  bool get canStartNewReading => canEdit;

  Future<void> recoverAndRefresh() async {
    if (isSubmitting || _recovering) {
      return;
    }
    _recovering = true;
    _notifySafely();
    try {
      final recovery = await api.recoverPulse();
      _recoveryBlock = null;
      switch (recovery) {
        case NoPendingPulse():
          break;
        case RecoveredPulse(:final prepared):
          _adoptPrepared(prepared);
          _phase = PulseFormPhase.confirming;
        case RecoveredReceipt(:final receipt, :final fromCache):
          if (!fromCache) onHistoryChange?.call();
          _showReceipt(receipt);
        case final PulseRecoveryBlocked blocked:
          if (!blocked.rejected) onHistoryChange?.call();
          _recoveryBlock = blocked;
          if (blocked.rejected && _pendingPrepared != null) {
            _retireRejectedAttempt(blocked.error);
          }
      }
    } on ApiError catch (error) {
      onHistoryChange?.call();
      _recoveryBlock = PulseRecoveryBlocked(error);
    } finally {
      _recovering = false;
      _notifySafely();
    }
    if (!_disposed) await refreshOverview();
  }

  void _retireRejectedAttempt(ApiError error) {
    _pendingPrepared = null;
    _intentKey = _keyGenerator();
    _intentSubmitted = false;
    _generalError = null;
    _phase = PulseFormPhase.editing;
    _reviewDestination = error.code == ApiErrorCodes.actionExpired;
  }

  Future<void> refreshOverview() async {
    await Future.wait<void>(<Future<void>>[refreshHistory(), _readZones()]);
  }

  Future<void> refreshHistory() async {
    final request = ++_historyRequest;
    _historyLoading = true;
    _notifySafely();
    try {
      final history = await api.effectivePulseHistory(
        HistoryQuery(limit: defaultHistoryLimit),
      );
      if (request == _historyRequest) {
        _history = history;
        _historyLoadFailed = false;
      }
    } on ApiError {
      if (request == _historyRequest) {
        _historyLoadFailed = true;
      }
    } finally {
      if (request == _historyRequest) {
        _historyLoading = false;
        _notifySafely();
      }
    }
  }

  Future<void> refreshZones() async {
    if (_statusLoad == PulseStatusLoad.retrying) return;
    await _readZones();
  }

  Future<void> _readZones() async {
    final request = ++_zonesRequest;
    if (zonesLoadFailed) {
      _statusLoad = PulseStatusLoad.retrying;
      _notifySafely();
    }
    try {
      final snapshot = await api.zoneStatus();
      if (request == _zonesRequest) {
        _zoneSnapshot = snapshot;
        _statusLoad = PulseStatusLoad.current;
      }
    } on ApiError {
      if (request == _zonesRequest) {
        _statusLoad = PulseStatusLoad.failed;
      }
    }
    if (request == _zonesRequest) {
      _notifySafely();
    }
  }

  void startNewReading() {
    if (!canStartNewReading) {
      return;
    }
    _startEditing();
  }

  void startCorrection(PulsePoint point) {
    if (!canEdit) {
      return;
    }
    _startEditing(correction: point);
  }

  void _startEditing({PulsePoint? correction}) {
    _intentKey = _keyGenerator();
    _intentSubmitted = false;
    _pendingPrepared = null;
    _replaces = correction?.recordId;
    _correction = correction;
    _bpmText = correction?.bpm.format() ?? '';
    final measuredAtUtc = correction?.measuredAtUtc.toUtc();
    _preservedMeasuredAtUtc = measuredAtUtc;
    _measuredAtText = measuredAtUtc == null || originalObservationAtUtc != null
        ? ''
        : formatUtcInput(measuredAtUtc);
    _noteText = correction?.note ?? '';
    _lastReceipt = null;
    _generalError = null;
    _bpmError = null;
    _measuredAtError = null;
    _noteError = null;
    _reviewDestination = false;
    _phase = PulseFormPhase.editing;
    _notifySafely();
  }

  void _adoptPrepared(PreparedPulse prepared) {
    _pendingPrepared = prepared;
    _reviewedDemo =
        prepared.target is DemoPulseTarget || prepared.demoToReplace != null;
    _intentKey = prepared.key;
    _intentSubmitted = true;
    _replaces = prepared.replaces;
    if (_replaces != _correction?.recordId) _correction = null;
    _bpmText = prepared.bpm.format();
    _preservedMeasuredAtUtc = prepared.measuredAtUtc;
    _measuredAtText = switch (reviewTimeSource(prepared)) {
      RecordSource.simulatedFeedCorrection => '',
      _ when originalObservationAtUtc != null || correctionSourceUnknown =>
        formatPreciseUtcInput(prepared.measuredAtUtc),
      _ => formatUtcInput(prepared.measuredAtUtc),
    };
    _noteText = prepared.note ?? '';
  }

  void updateBpm(String value) {
    if (!canEdit) {
      return;
    }
    if (_bpmText == value) {
      return;
    }
    _bpmText = value;
    _bpmError = null;
    _onContentEdited();
  }

  void updateMeasuredAt(String value) {
    if (!canEdit) {
      return;
    }
    if (_measuredAtText == value) {
      return;
    }
    _measuredAtText = value;
    _preservedMeasuredAtUtc = null;
    _measuredAtError = null;
    _onContentEdited();
  }

  void updateNote(String value) {
    if (!canEdit) {
      return;
    }
    if (_noteText == value) {
      return;
    }
    _noteText = value;
    _noteError = null;
    _onContentEdited();
  }

  void _onContentEdited() {
    _generalError = null;
    if (_intentSubmitted) {
      _intentKey = _keyGenerator();
      _intentSubmitted = false;
      _pendingPrepared = null;
    }
    if (_phase == PulseFormPhase.saved || _phase == PulseFormPhase.error) {
      _phase = PulseFormPhase.editing;
    }
    _notifySafely();
  }

  Future<void> submit() async {
    if (!canSubmit) {
      return;
    }
    _bpmError = null;
    _measuredAtError = null;
    _noteError = null;
    _generalError = null;
    _lastReceipt = null;

    final pending = _pendingPrepared;
    final input = pending == null ? _validatedInput() : null;
    if (pending == null && input == null) {
      _phase = PulseFormPhase.error;
      _notifySafely();
      return;
    }

    _phase = PulseFormPhase.submitting;
    _intentSubmitted = true;
    _notifySafely();
    try {
      final prepared = pending ?? await api.preparePulse(input!);
      _pendingPrepared = prepared;
      if (_reviewDestination) {
        _adoptPrepared(prepared);
        _phase = PulseFormPhase.confirming;
        _notifySafely();
        return;
      }
      await _handleOutcome(await api.confirmPulse(prepared));
    } on ApiError catch (error) {
      _handleApiError(error);
    }
  }

  PulseInput? _validatedInput() {
    final validation = validatePulseForm(
      key: _intentKey,
      bpmText: _bpmText,
      measuredAtText: _measuredAtText,
      noteText: _noteText,
      preservedMeasuredAtUtc:
          _preservedMeasuredAtUtc ??
          (_measuredAtText.trim().isEmpty ? originalObservationAtUtc : null),
      replaces: _replaces,
    );
    _bpmError = validation.bpmError;
    _measuredAtError = validation.measuredAtError;
    _noteError = validation.noteError;
    return validation.input;
  }

  Future<void> confirmPending() async {
    if (_phase != PulseFormPhase.confirming || _recoveryBlock != null) {
      return;
    }
    final pending = _pendingPrepared;
    if (pending == null) {
      return;
    }

    final approved = pending.approve();
    _pendingPrepared = approved;
    _reviewDestination = false;
    _generalError = null;
    _phase = PulseFormPhase.submitting;
    _notifySafely();

    try {
      final outcome = await api.confirmPulse(approved);
      await _handleOutcome(outcome);
    } on ApiError catch (error) {
      _handleApiError(error);
    }
  }

  Future<void> cancelConfirmation() async {
    final pending = pendingConfirmation;
    if (pending == null) {
      return;
    }
    _phase = PulseFormPhase.submitting;
    _notifySafely();
    try {
      await api.cancelPendingPulse(pending);
      _pendingPrepared = null;
      _intentKey = _keyGenerator();
      _intentSubmitted = false;
      _reviewDestination = false;
      _phase = PulseFormPhase.editing;
    } on ApiError catch (error) {
      _recoveryBlock = PulseRecoveryBlocked(error);
      _phase = PulseFormPhase.error;
    }
    _notifySafely();
  }

  Future<void> _handleOutcome(SaveOutcome outcome) async {
    switch (outcome) {
      case NeedsConfirmation(:final prepared):
        _adoptPrepared(prepared);
        _phase = PulseFormPhase.confirming;
        _notifySafely();
      case Saved(:final receipt):
        onHistoryChange?.call();
        _showReceipt(receipt);
        _notifySafely();
        await refreshOverview();
        _notifySafely();
    }
  }

  void _showReceipt(PulseReceipt receipt) {
    final snapshot = _zoneSnapshot;
    if ((snapshot != null && snapshot.isDemo != receipt.isDemo) ||
        _history.any((point) => point.isDemo != receipt.isDemo)) {
      _zonesRequest++;
      _historyRequest++;
      _zoneSnapshot = null;
      _statusLoad = PulseStatusLoad.loading;
      _history = const [];
      _historyLoading = false;
    }
    _reviewedDemo = receipt.isDemo;
    _lastReceipt = receipt;
    _intentKey = receipt.key;
    _pendingPrepared = null;
    _phase = PulseFormPhase.saved;
    _reviewDestination = false;
    _intentSubmitted = true;
  }

  void _handleApiError(ApiError error) {
    _phase = PulseFormPhase.error;
    final code = error.code;
    if (error.isDefinitiveRejection) {
      _pendingPrepared = null;
    } else {
      onHistoryChange?.call();
    }
    if (code == ApiErrorCodes.actionExpired) {
      _intentKey = _keyGenerator();
      _intentSubmitted = false;
      _reviewDestination = true;
    }
    switch (error.field) {
      case ApiFields.bpm:
        _bpmError = BpmValidationError.invalid;
      case ApiFields.measuredAtMs:
        _measuredAtError = TimeValidationError.invalidFormat;
      case ApiFields.note:
        _noteError = NoteValidationError.tooLong;
      case ApiFields.replaces:
        _generalError = PulseSubmitError.notFoundReplaces;
      default:
        _generalError = _mapGeneralError(code);
    }
    _notifySafely();
  }

  PulseSubmitError _mapGeneralError(String code) {
    return switch (code) {
      ApiErrorCodes.idempotencyConflict => PulseSubmitError.idempotencyConflict,
      ApiErrorCodes.actionExpired => PulseSubmitError.actionExpired,
      ApiErrorCodes.closed => PulseSubmitError.localServiceUnavailable,
      ApiErrorCodes.busy ||
      ApiErrorCodes.storageError ||
      ApiErrorCodes.deadlineExceeded => PulseSubmitError.storageBusy,
      ApiErrorCodes.pendingAction => PulseSubmitError.pendingAction,
      ApiErrorCodes.notFound => PulseSubmitError.notFoundReplaces,
      _ => PulseSubmitError.genericSave,
    };
  }

  void _notifySafely() {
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
