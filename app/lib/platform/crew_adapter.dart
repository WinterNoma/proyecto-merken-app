import 'journal/pending_actions.dart';
import 'journal/session_operations.dart';
import 'pulsys_api.dart';

final class CrewAdapter implements CrewApi {
  const CrewAdapter(this._native, this._pending, this._operations);

  final CrewApi _native;
  final PendingActions _pending;
  final SessionOperations _operations;

  @override
  Future<GroundSnapshot?> cachedSnapshot() =>
      _operations.run(_native.cachedSnapshot);

  @override
  Future<GroundSnapshot> refreshSnapshot({String? previousSnapshotId}) =>
      _operations.runExclusive(
        () => _native.refreshSnapshot(previousSnapshotId: previousSnapshotId),
      );

  @override
  Future<List<ArchiveMember>> listAstronauts() =>
      _operations.run(_native.listAstronauts);

  @override
  Future<List<TelemetryPoint>> listTelemetry(TelemetryQuery query) =>
      _operations.run(() => _native.listTelemetry(query));

  @override
  Future<TelemetryCheck> verifyChain(CrewKey member) =>
      _operations.run(() => _native.verifyChain(member));

  @override
  Future<ImportPreview> prepareImport(ImportTarget target) =>
      _import(() => _native.prepareImport(target));

  @override
  Future<ImportReceipt> confirmImport(ImportPreview preview) =>
      _import(() => _native.confirmImport(preview));

  @override
  Future<ImportReceipt?> lastImport({ImportPreview? preview}) =>
      _operations.run(() => _native.lastImport(preview: preview));

  Future<T> _import<T>(Future<T> Function() operation) =>
      _operations.runExclusive(() async {
        if (_pending.current case final pending?) {
          throw pending.preventsOtherAction;
        }
        return operation();
      });
}
