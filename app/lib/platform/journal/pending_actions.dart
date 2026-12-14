import 'dart:typed_data';

import '../device/journal_session.dart';
import '../device/pending_pulse_file.dart';
import '../device/rust_session.dart';
import '../generated/api.dart' as ffi;
import '../generated/api/journal.dart' as wire;
import '../pulsys_api.dart';
import 'native_call.dart';

final class ReviewPermission {
  bool _revoked = false;

  bool get isRevoked => _revoked;
}

sealed class PendingAction {
  PendingAction({ReviewPermission? permission})
    : permission = permission ?? ReviewPermission();

  final ReviewPermission permission;

  String get key;
  ApiError get preventsOtherAction;
  bool get needsApproval => confirmation == ffi.PulseConfirmation.required_;
  ffi.PulseConfirmation get confirmation;
}

final class PendingPulse extends PendingAction {
  PendingPulse(this.action, {super.permission});

  final ffi.PreparedPulse action;

  @override
  String get key => action.key;

  @override
  ffi.PulseConfirmation get confirmation => action.confirmation;

  @override
  ApiError get preventsOtherAction => const ApiError(
    code: ApiErrorCodes.pendingPulse,
    message: 'Recover the pending pulse in Pulse first.',
  );
}

final class PendingJournalAction extends PendingAction {
  PendingJournalAction(
    this.action, {
    wire.PreparedAction? reviewed,
    super.permission,
  }) : reviewed = reviewed ?? action;

  final wire.PreparedAction action;
  final wire.PreparedAction reviewed;

  @override
  String get key => action.key;

  @override
  ffi.PulseConfirmation get confirmation => action.confirmation;

  @override
  ApiError get preventsOtherAction => const ApiError(
    code: ApiErrorCodes.pendingAction,
    message: 'Recover the pending journal action first.',
  );
}

final class PendingActions {
  PendingActions(this._file, this._session, this._journal);

  final PendingPulseFile _file;
  final RustSession _session;
  final JournalSession _journal;
  PendingAction? _current;
  ApiError? _readError;

  PendingAction? get current {
    if (_readError case final error?) {
      throw error;
    }
    return _current;
  }

  Future<PendingAction?> read() async {
    try {
      final bytes = await _file.read();
      _current = bytes == null ? null : await _decode(bytes);
      _readError = null;
      return _current;
    } on ApiError catch (error) {
      _readError = error;
      return null;
    }
  }

  Future<PendingAction?> forRecovery() async {
    if (_readError != null) {
      await read();
    }
    return current;
  }

  Future<bool> hasDemoReceipt(String key) =>
      callRust(() => _session.hasDemoReceipt(key));

  Future<PendingAction> _decode(Uint8List bytes) async {
    if (await callRust(() => _journal.isManualAction(bytes))) {
      final action = await callRust(() => _journal.decodePreparedAction(bytes));
      return PendingJournalAction(action);
    }
    final action = await callRust(() => _session.decodePreparedPulse(bytes));
    return PendingPulse(action);
  }

  Future<void> stage(PendingAction action) async {
    final bytes = await switch (action) {
      PendingPulse(action: final pulse) => callRust(
        () => _session.encodePreparedPulse(pulse),
      ),
      PendingJournalAction(action: final manual) => callRust(
        () => _journal.encodePreparedAction(manual),
      ),
    };
    await _file.stage(bytes);
    _current = action;
  }

  Future<T> submit<T>(Future<T> Function() operation) async {
    try {
      return await callRust(operation);
    } on ApiError catch (error) {
      if (error.isDefinitiveRejection) {
        await clear();
      }
      rethrow;
    }
  }

  Future<void> clear() async {
    await _file.clear();
    _current = null;
  }

  Future<void> discard(PendingAction action) async {
    await clear();
    action.permission._revoked = true;
  }
}
