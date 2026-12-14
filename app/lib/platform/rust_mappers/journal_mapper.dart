import '../generated/api.dart' as ffi;
import '../generated/api/journal.dart' as wire;
import '../pulsys_api.dart';
import 'catalog_mapper.dart';
import 'pulse_mapper.dart';
import 'reading_mapper.dart';
import 'rust_values.dart';

wire.EventInput eventInputToRust(EventInput input) => wire.EventInput(
  key: input.key,
  kind: eventKindToRust(input.kind),
  message: input.message,
  bodyZone: mapOptional(input.bodyZone, bodyZoneToRust),
  occurredAtMs: input.occurredAtUtc?.millisecondsSinceEpoch,
);

EventPoint eventPointFromRust(wire.EventPoint point) => EventPoint(
  eventId: point.eventId,
  kind: eventKindFromRust(point.kind),
  certainty: certaintyFromRust(point.certainty),
  priority: eventPriorityFromRust(point.priority),
  message: point.message,
  bodyZone: mapOptional(point.bodyZone, bodyZoneFromRust),
  occurredAtUtc: utcFromMilliseconds(point.occurredAtMs),
  loggedAtUtc: utcFromMilliseconds(point.loggedAtMs),
  isDemo: point.isDemo,
  state: eventStateFromRust(point.state),
);

PreparedAction preparedActionFromRust(wire.PreparedAction action) =>
    PreparedAction(
      key: action.key,
      atUtc: utcFromMilliseconds(action.atMs),
      content: _contentFromRust(action.content),
      target: pulseTargetFromRust(action.target),
      correctionRootId: action.correctionRootId,
      demoToReplace: mapOptional(action.demoToReplace, demoFromRust),
      warnings: action.warnings.map(warningFromRust).toList(),
      confirmation: confirmationFromRust(action.confirmation),
    );

ActionContent _contentFromRust(wire.ActionContent content) => switch (content) {
  wire.ActionContent_Event(:final kind, :final message, :final bodyZone) =>
    EventContent(
      kind: eventKindFromRust(kind),
      message: message,
      bodyZone: mapOptional(bodyZone, bodyZoneFromRust),
    ),
  wire.ActionContent_Record(:final value, :final note, :final replaces) =>
    RecordContent(
      value: recordValueFromRust(value),
      note: note,
      replaces: replaces,
    ),
};

wire.PreparedAction approveAction(wire.PreparedAction original) =>
    wire.PreparedAction(
      key: original.key,
      atMs: original.atMs,
      content: original.content,
      target: original.target,
      correctionRootId: original.correctionRootId,
      demoToReplace: original.demoToReplace,
      warnings: original.warnings,
      confirmation: ffi.PulseConfirmation.approved,
      reviewFingerprint: original.reviewFingerprint,
    );

ManualReceipt manualReceiptFromRust(wire.ManualReceipt receipt) =>
    ManualReceipt(
      key: receipt.key,
      entityId: receipt.entityId,
      rootId: receipt.rootId,
      source: mapOptional(receipt.source, recordSourceFromRust),
      content: _contentFromRust(receipt.content),
      atUtc: utcFromMilliseconds(receipt.atMs),
      loggedAtUtc: utcFromMilliseconds(receipt.loggedAtMs),
      isDemo: receipt.isDemo,
      outboxState: outboxStateFromRust(receipt.outboxState),
    );

ExportReceipt exportReceiptFromRust(wire.ExportReceipt receipt) =>
    ExportReceipt(
      path: receipt.path,
      generatedAtUtc: utcFromMilliseconds(receipt.generatedAtMs),
      bytes: receipt.bytes,
      records: receipt.records,
      events: receipt.events,
      evaluations: receipt.evaluations,
      telemetry: receipt.telemetry,
    );
