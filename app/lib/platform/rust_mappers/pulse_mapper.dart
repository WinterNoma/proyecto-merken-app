import 'package:flutter/foundation.dart' show listEquals;

import '../generated/api.dart' as ffi;
import '../pulsys_api.dart';
import 'rust_values.dart';

ffi.PulseInput pulseInputToRust(PulseInput input) => ffi.PulseInput(
  key: input.key,
  bpm: input.bpm.value,
  measuredAtMs: input.measuredAtUtc?.millisecondsSinceEpoch,
  note: input.note,
  replaces: input.replaces,
);

ffi.HistoryQuery historyQueryToRust(HistoryQuery? query) => ffi.HistoryQuery(
  fromMs: query?.fromUtc?.millisecondsSinceEpoch,
  toMs: query?.toUtc?.millisecondsSinceEpoch,
  limit: query?.limit,
);

PulseTarget _pulseTarget(ffi.PulseTarget value) => switch (value) {
  ffi.PulseTarget_Local(:final storeId, :final astronautId) => LocalPulseTarget(
    storeId: storeId,
    astronautId: astronautId,
  ),
  ffi.PulseTarget_Demo(:final field0) => DemoPulseTarget(demo: _demo(field0)),
};

PreparedPulse preparedPulseFromRust(ffi.PreparedPulse action) => PreparedPulse(
  key: action.key,
  bpm: Bpm(action.bpm),
  measuredAtUtc: utcFromMilliseconds(action.measuredAtMs),
  note: action.note,
  replaces: action.replaces,
  target: _pulseTarget(action.context.target),
  warnings: action.warnings.map(_warning).toList(),
  demoToReplace: mapOptional(action.context.demoToReplace, _demo),
  confirmation: switch (action.confirmation) {
    ffi.PulseConfirmation.notRequired => PulseConfirmation.notRequired,
    ffi.PulseConfirmation.required_ => PulseConfirmation.requiredReview,
    ffi.PulseConfirmation.approved => PulseConfirmation.approved,
  },
);

bool matchesPulsePresentation(
  PreparedPulse action,
  ffi.PreparedPulse original,
) =>
    action.key == original.key &&
    action.bpm.value == original.bpm &&
    action.measuredAtUtc == utcFromMilliseconds(original.measuredAtMs) &&
    action.note == original.note &&
    action.replaces == original.replaces &&
    action.demoToReplace ==
        mapOptional(original.context.demoToReplace, _demo) &&
    listEquals(action.warnings, original.warnings.map(_warning).toList());

bool isSamePulseIntent(ffi.PreparedPulse action, ffi.PreparedPulse pending) =>
    action.key == pending.key &&
    action.bpm == pending.bpm &&
    action.measuredAtMs == pending.measuredAtMs &&
    action.note == pending.note &&
    action.replaces == pending.replaces &&
    action.context.target == pending.context.target &&
    action.context.correctionRootId == pending.context.correctionRootId;

ffi.PreparedPulse withPulseApproval(
  ffi.PreparedPulse original, {
  required PreparedPulse action,
}) {
  if (!action.approved) {
    return original;
  }
  return ffi.PreparedPulse(
    key: original.key,
    bpm: original.bpm,
    measuredAtMs: original.measuredAtMs,
    note: original.note,
    replaces: original.replaces,
    context: original.context,
    warnings: original.warnings,
    confirmation: ffi.PulseConfirmation.approved,
  );
}

DemoTarget _demo(ffi.DemoTarget value) =>
    DemoTarget(astronautId: value.astronautId, generation: value.generation);

PulseWarning _warning(ffi.PulseWarning value) =>
    PulseWarning(code: value.code, ruleId: value.ruleId);

PulseReceipt pulseReceiptFromRust(ffi.PulseReceipt value) => PulseReceipt(
  key: value.key,
  recordId: value.recordId,
  rootId: value.rootId,
  replaces: value.replaces,
  bpm: _bpm(value.bpm, value.unit),
  source: _recordSource(value.source),
  measuredAtUtc: utcFromMilliseconds(value.measuredAtMs),
  loggedAtUtc: utcFromMilliseconds(value.loggedAtMs),
  isDemo: value.isDemo,
  outboxState: switch (value.outboxState) {
    ffi.PulseOutboxState.pending => PulseOutboxState.pending,
    ffi.PulseOutboxState.localOnly => PulseOutboxState.localOnly,
  },
);

PulsePoint pulsePointFromRust(ffi.PulsePoint value) => PulsePoint(
  recordId: value.recordId,
  rootId: value.rootId,
  replaces: value.replaces,
  bpm: _bpm(value.bpm, value.unit),
  source: _recordSource(value.source),
  measuredAtUtc: utcFromMilliseconds(value.measuredAtMs),
  loggedAtUtc: utcFromMilliseconds(value.loggedAtMs),
  isDemo: value.isDemo,
);

Bpm _bpm(double value, String unit) {
  final bpm = Bpm.tryFrom(value);
  if (unit != Bpm.unit || bpm == null) {
    throw const ApiError(
      code: ApiErrorCodes.invalidSchema,
      field: ApiFields.bpm,
      message: 'The store returned an invalid pulse measurement.',
    );
  }
  return bpm;
}

RecordSource _recordSource(ffi.RecordSource value) => switch (value) {
  ffi.RecordSource.form => RecordSource.form,
  ffi.RecordSource.text => RecordSource.text,
  ffi.RecordSource.voice => RecordSource.voice,
  ffi.RecordSource.earth => RecordSource.earth,
  ffi.RecordSource.garmin => RecordSource.garmin,
};
