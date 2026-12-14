import 'dart:typed_data';

import '../generated/api.dart' as ffi;
import '../generated/api/journal.dart' as wire;
import '../pulsys_api.dart';
import '../rust_mappers/catalog_mapper.dart';
import '../rust_mappers/journal_mapper.dart';
import '../rust_mappers/reading_mapper.dart';

abstract interface class JournalSession {
  Future<wire.PreparedAction> prepareRecord(RecordInput input);
  Future<wire.PreparedAction> prepareEvent(EventInput input);
  Future<wire.ManualOutcome> confirmAction(wire.PreparedAction action);
  Future<Uint8List> encodePreparedAction(wire.PreparedAction action);
  Future<wire.PreparedAction> decodePreparedAction(Uint8List bytes);
  Future<bool> isManualAction(Uint8List bytes);
  Future<List<RecordPoint>> listRecords(RecordQuery query);
  Future<List<EventPoint>> listEvents({int limit = 100});
  Future<void> loadScenario(DemoScenario scenario);
  Future<void> clearDemo();
  Future<ExportReceipt> exportJson({bool includeTelemetry = false});
}

final class NativeJournalSession implements JournalSession {
  const NativeJournalSession(this._session);

  final ffi.Session _session;

  @override
  Future<wire.PreparedAction> prepareRecord(RecordInput input) =>
      wire.prepareRecord(session: _session, input: recordInputToRust(input));

  @override
  Future<wire.PreparedAction> prepareEvent(EventInput input) =>
      wire.prepareEvent(session: _session, input: eventInputToRust(input));

  @override
  Future<wire.ManualOutcome> confirmAction(wire.PreparedAction action) =>
      switch (action.content) {
        wire.ActionContent_Event() => wire.raise(
          session: _session,
          action: action,
        ),
        wire.ActionContent_Record() => wire.confirmRecord(
          session: _session,
          action: action,
        ),
      };

  @override
  Future<Uint8List> encodePreparedAction(wire.PreparedAction action) =>
      wire.encodePreparedAction(action: action);

  @override
  Future<wire.PreparedAction> decodePreparedAction(Uint8List bytes) =>
      wire.decodePreparedAction(bytes: bytes);

  @override
  Future<bool> isManualAction(Uint8List bytes) =>
      wire.isManualAction(bytes: bytes);

  @override
  Future<List<RecordPoint>> listRecords(RecordQuery query) async {
    final points = await wire.listRecords(
      session: _session,
      query: recordQueryToRust(query),
    );
    return List<RecordPoint>.unmodifiable(points.map(recordPointFromRust));
  }

  @override
  Future<List<EventPoint>> listEvents({int limit = 100}) async {
    final events = await wire.listEvents(session: _session, limit: limit);
    return List<EventPoint>.unmodifiable(events.map(eventPointFromRust));
  }

  @override
  Future<void> loadScenario(DemoScenario scenario) =>
      wire.loadScenario(session: _session, scenario: scenarioToRust(scenario));

  @override
  Future<void> clearDemo() => wire.clearDemo(session: _session);

  @override
  Future<ExportReceipt> exportJson({bool includeTelemetry = false}) async {
    final receipt = await wire.exportJson(
      session: _session,
      includeTelemetry: includeTelemetry,
    );
    return exportReceiptFromRust(receipt);
  }
}
