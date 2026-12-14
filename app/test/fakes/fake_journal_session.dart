import 'dart:typed_data';

import 'package:pulsys/platform/device/journal_session.dart';
import 'package:pulsys/platform/generated/api.dart' as ffi;
import 'package:pulsys/platform/generated/api/journal.dart' as wire;
import 'package:pulsys/platform/pulsys_api.dart';

final class FakeJournalSession implements JournalSession {
  static const _v2 = 2;
  static const _occurredAtMs = 1800000000000;
  static const _loggedAtMs = _occurredAtMs + 1;
  static const _target = ffi.PulseTarget.local(storeId: 'store');

  final _encoded = <int, wire.PreparedAction>{};
  final receipts = <String, wire.ManualReceipt>{};
  final confirmed = <wire.PreparedAction>[];
  final loadedDemos = <DemoScenario>[];
  bool savingDemoCorrection = false;
  int demoClears = 0;
  ffi.ApiError? detectError;
  ffi.ApiError? confirmError;
  ffi.ApiError? confirmResponseError;
  Future<void> Function()? beforeConfirm;
  String? nextWarning;

  @override
  Future<wire.PreparedAction> prepareRecord(RecordInput input) async {
    final value = input.value;
    if (value is! MoodValue) {
      throw ArgumentError.value(value, 'value', 'The fixture supports mood.');
    }
    return wire.PreparedAction(
      key: input.key,
      atMs: input.measuredAtUtc?.millisecondsSinceEpoch ?? _occurredAtMs,
      content: wire.ActionContent.record(
        value: wire.RecordValue.mood(score: value.score),
        note: input.note,
        replaces: input.replaces,
      ),
      target: _target,
      warnings: const <ffi.PulseWarning>[],
      confirmation: ffi.PulseConfirmation.notRequired,
      reviewFingerprint: _fingerprint(1),
    );
  }

  @override
  Future<wire.PreparedAction> prepareEvent(EventInput input) async {
    if (input.kind != EventKind.needHelp || input.bodyZone != null) {
      throw ArgumentError.value(input.kind, 'kind', 'Use the help fixture.');
    }
    return wire.PreparedAction(
      key: input.key,
      atMs: input.occurredAtUtc?.millisecondsSinceEpoch ?? _occurredAtMs,
      content: wire.ActionContent.event(
        kind: wire.EventKind.needHelp,
        message: input.message,
        bodyZone: null,
      ),
      target: _target,
      warnings: const <ffi.PulseWarning>[],
      confirmation: ffi.PulseConfirmation.required_,
      reviewFingerprint: _fingerprint(1),
    );
  }

  @override
  Future<bool> isManualAction(Uint8List bytes) async {
    if (detectError case final error?) {
      throw error;
    }
    return bytes.length == 2 && bytes.first == _v2;
  }

  @override
  Future<Uint8List> encodePreparedAction(wire.PreparedAction action) async {
    final token = _encoded.length + 1;
    _encoded[token] = action;
    return Uint8List.fromList(<int>[_v2, token]);
  }

  @override
  Future<wire.PreparedAction> decodePreparedAction(Uint8List bytes) async {
    final action = await isManualAction(bytes) ? _encoded[bytes.last] : null;
    if (action != null) {
      return action;
    }
    throw const ffi.ApiError(
      code: 'invalid_value',
      message: 'Invalid fixture.',
    );
  }

  @override
  Future<wire.ManualOutcome> confirmAction(wire.PreparedAction action) async {
    confirmed.add(action);
    if (beforeConfirm case final pause?) {
      await pause();
    }
    final error = confirmError;
    confirmError = null;
    if (error != null) {
      throw error;
    }
    if (receipts[action.key] case final receipt?) {
      return wire.ManualOutcome.saved(receipt: receipt);
    }
    final warning = nextWarning;
    nextWarning = null;
    if (warning != null) {
      return wire.ManualOutcome.needsConfirmation(
        prepared: _renew(action, warning),
      );
    }
    if (action.confirmation == ffi.PulseConfirmation.required_) {
      return wire.ManualOutcome.needsConfirmation(prepared: action);
    }
    final receipt = wire.ManualReceipt(
      key: action.key,
      entityId: 'entity-${receipts.length + 1}',
      rootId: action.content is wire.ActionContent_Record ? 'root' : null,
      content: action.content,
      atMs: action.atMs,
      loggedAtMs: _loggedAtMs,
      isDemo: savingDemoCorrection,
      outboxState: savingDemoCorrection
          ? ffi.PulseOutboxState.localOnly
          : ffi.PulseOutboxState.pending,
    );
    receipts[action.key] = receipt;
    final responseError = confirmResponseError;
    confirmResponseError = null;
    if (responseError != null) {
      throw responseError;
    }
    return wire.ManualOutcome.saved(receipt: receipt);
  }

  wire.PreparedAction _renew(wire.PreparedAction action, String warning) =>
      wire.PreparedAction(
        key: action.key,
        atMs: action.atMs,
        content: action.content,
        target: action.target,
        correctionRootId: action.correctionRootId,
        demoToReplace: action.demoToReplace,
        warnings: [ffi.PulseWarning(code: warning, ruleId: 'fixture')],
        confirmation: ffi.PulseConfirmation.required_,
        reviewFingerprint: _fingerprint(action.reviewFingerprint.first + 1),
      );

  Uint8List _fingerprint(int marker) => Uint8List(32)..[0] = marker;

  @override
  Future<void> loadScenario(DemoScenario scenario) async {
    loadedDemos.add(scenario);
  }

  @override
  Future<void> clearDemo() async {
    demoClears++;
  }

  @override
  Future<List<RecordPoint>> listRecords(RecordQuery query) async => const [];

  @override
  Future<List<EventPoint>> listEvents({int limit = 100}) async => const [];

  @override
  Future<ExportReceipt> exportJson({bool includeTelemetry = false}) async =>
      ExportReceipt(
        path: 'exports/fixture.json',
        generatedAtUtc: DateTime.utc(2026),
        bytes: 123,
        records: 1,
        events: 0,
        evaluations: 0,
        telemetry: 0,
      );
}
