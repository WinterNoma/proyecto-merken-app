import 'dart:async';

import 'package:pulsys/platform/pulsys_api.dart';

final class FakeCrewApi implements CrewApi {
  FakeCrewApi({
    this.cached,
    this.astronauts = const [],
    this.onListTelemetry,
    this.onVerifyChain,
  });

  GroundSnapshot? cached;
  List<ArchiveMember> astronauts;
  bool replacesDemo = false;
  Future<GroundSnapshot> Function()? onRefresh;
  ApiError? refreshError;
  ApiError? prepareError;
  ApiError? confirmError;
  ApiError? receiptError;
  bool saveBeforeConfirmError = false;
  ImportReceipt? activeReceipt;
  ImportPreview? _activePreview;
  FutureOr<List<TelemetryPoint>> Function(TelemetryQuery)? onListTelemetry;
  FutureOr<TelemetryCheck> Function(CrewKey)? onVerifyChain;
  int cacheReads = 0;
  int archiveReads = 0;
  final refreshes = <String?>[];
  final queries = <TelemetryQuery>[];
  final checks = <CrewKey>[];
  final prepared = <ImportTarget>[];
  final confirmed = <ImportPreview>[];
  final receiptLookups = <ImportPreview?>[];

  @override
  Future<GroundSnapshot?> cachedSnapshot() async {
    cacheReads++;
    return cached;
  }

  @override
  Future<GroundSnapshot> refreshSnapshot({String? previousSnapshotId}) async {
    refreshes.add(previousSnapshotId);
    if (onRefresh case final refresh?) return refresh();
    final error = refreshError;
    if (error != null) throw error;
    return cached ?? (throw StateError('Missing snapshot fixture'));
  }

  @override
  Future<List<ArchiveMember>> listAstronauts() async {
    archiveReads++;
    return astronauts;
  }

  @override
  Future<List<TelemetryPoint>> listTelemetry(TelemetryQuery query) async {
    queries.add(query);
    return onListTelemetry?.call(query) ?? const <TelemetryPoint>[];
  }

  @override
  Future<TelemetryCheck> verifyChain(CrewKey member) async {
    checks.add(member);
    return onVerifyChain?.call(member) ??
        TelemetryCheck(member: member, ok: true, checked: 0, seriesChecked: 0);
  }

  @override
  Future<ImportPreview> prepareImport(ImportTarget target) async {
    prepared.add(target);
    final error = prepareError;
    if (error != null) throw error;
    final name = switch (target) {
      FeedImport(:final member) =>
        cached?.members
            .where((person) => person.key.memberId == member.memberId)
            .single
            .name,
      ArchiveImport(:final astronautId) =>
        astronauts
            .where((person) => person.astronautId == astronautId)
            .single
            .name,
    };
    return ImportPreview(
      target: target,
      name: name ?? (throw StateError('Missing crew member fixture')),
      accepted: 3,
      excluded: 1,
      replacesDemo: replacesDemo,
      fromUtc: DateTime.utc(2026, 12, 13, 20),
      toUtc: DateTime.utc(2026, 12, 13, 21),
    );
  }

  @override
  Future<ImportReceipt> confirmImport(ImportPreview preview) async {
    confirmed.add(preview);
    final error = confirmError;
    if (error != null && !saveBeforeConfirmError) throw error;
    final receipt = ImportReceipt(
      origin: switch (preview.target) {
        FeedImport() => CrewOrigin.simulatedFeed,
        ArchiveImport() => CrewOrigin.simulationArchive,
      },
      name: preview.name,
      imported: preview.accepted,
      excluded: preview.excluded,
    );
    activeReceipt = receipt;
    _activePreview = preview;
    if (error != null) throw error;
    return receipt;
  }

  @override
  Future<ImportReceipt?> lastImport({ImportPreview? preview}) async {
    receiptLookups.add(preview);
    final error = receiptError;
    if (error != null) throw error;
    if (preview != null && !identical(preview, _activePreview)) return null;
    return activeReceipt;
  }
}
