import '../generated/api.dart' as ffi;
import '../generated/api/crew.dart' as wire;
import '../pulsys_api.dart';
import '../rust_mappers/crew_mapper.dart';

final class NativeCrewSession implements CrewApi {
  NativeCrewSession(this._session);

  final ffi.Session _session;
  final _approvals = Expando<wire.ImportPreview>();

  @override
  Future<GroundSnapshot?> cachedSnapshot() async {
    final result = await wire.cachedSnapshot(session: _session);
    return result == null ? null : snapshotFromRust(result);
  }

  @override
  Future<GroundSnapshot> refreshSnapshot({String? previousSnapshotId}) async =>
      snapshotFromRust(
        await wire.refreshSnapshot(
          session: _session,
          previousSnapshotId: previousSnapshotId,
        ),
      );

  @override
  Future<List<ArchiveMember>> listAstronauts() async {
    final members = await wire.listAstronauts(session: _session);
    return List<ArchiveMember>.unmodifiable(
      members.map(
        (m) => ArchiveMember(astronautId: m.astronautId, name: m.name),
      ),
    );
  }

  @override
  Future<List<TelemetryPoint>> listTelemetry(TelemetryQuery query) async {
    final readings = await wire.listTelemetry(
      session: _session,
      query: telemetryQueryToRust(query),
    );
    return List<TelemetryPoint>.unmodifiable(
      readings.map((row) => pointFromRust(query.member, row)),
    );
  }

  @override
  Future<TelemetryCheck> verifyChain(CrewKey member) async => checkFromRust(
    member,
    await wire.verifyTelemetry(
      session: _session,
      member: crewKeyToRust(member),
    ),
  );

  @override
  Future<ImportPreview> prepareImport(ImportTarget target) async {
    final source = await wire.prepareImport(
      session: _session,
      target: targetToRust(target),
    );
    final preview = previewFromRust(target, source);
    _approvals[preview] = source;
    return preview;
  }

  wire.ImportPreview _approval(ImportPreview preview) {
    final approval = _approvals[preview];
    if (approval == null) {
      throw const ApiError(
        code: ApiErrorCodes.actionExpired,
        message: 'Review this simulation again before importing.',
      );
    }
    return approval;
  }

  @override
  Future<ImportReceipt?> lastImport({ImportPreview? preview}) async {
    final result = await wire.lastImport(
      session: _session,
      token: preview == null ? null : _approval(preview).token,
    );
    return result == null ? null : _receipt(result);
  }

  @override
  Future<ImportReceipt> confirmImport(ImportPreview preview) async {
    final approval = _approval(preview);
    final result = await wire.confirmImport(
      session: _session,
      target: targetToRust(preview.target),
      anchorMs: approval.anchorMs,
      token: approval.token,
    );
    return _receipt(result);
  }

  ImportReceipt _receipt(wire.ImportReceipt result) => ImportReceipt(
    origin: switch (result.origin) {
      wire.CrewOrigin.simulatedFeed => CrewOrigin.simulatedFeed,
      wire.CrewOrigin.simulationArchive => CrewOrigin.simulationArchive,
    },
    name: result.name,
    imported: result.imported,
    excluded: result.excluded,
  );
}
