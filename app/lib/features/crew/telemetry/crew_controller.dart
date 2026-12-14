import 'package:flutter/foundation.dart';

import '../../../platform/pulsys_api.dart';
import '../../history/history_visit.dart';
import 'crew_telemetry_controller.dart';

enum CrewImportPhase { preparing, reviewing, confirming, checkingReceipt }

enum CrewImportFeedback {
  previewFailed,
  confirmFailed,
  gateChanged,
  cancelled,
  receiptUncertain,
  receiptMissing,
  pendingPulse,
  pendingAction,
}

final class CrewController extends ChangeNotifier {
  CrewController(this._api, {this.onSelected, this.onHistoryChange})
    : telemetry = CrewTelemetryController(_api.crew);

  final ValueChanged<ImportTarget>? onSelected;
  final VoidCallback? onHistoryChange;

  final PulsysApi _api;
  final CrewTelemetryController telemetry;
  bool _disposed = false;
  bool _readingSnapshot = false;
  bool _cacheFailed = false;
  bool _refreshing = false;
  bool _refreshFailed = false;
  GroundSnapshot? _snapshot;
  bool _readingArchive = false;
  bool _archiveFailed = false;
  List<ArchiveMember> _archive = const [];
  ImportTarget? _selection;
  HealthOverview? _overview;
  bool? _storeEmpty;
  bool _checkingImport = false;
  CrewImportPhase? _phase;
  CrewImportFeedback? _feedback;
  ImportPreview? _preview;
  ImportReceipt? _receipt;
  bool _readingLastReceipt = false;
  bool _lastReceiptFailed = false;

  GroundSnapshot? get snapshot => _snapshot;
  bool get readingSnapshot => _readingSnapshot;
  bool get cacheFailed => _cacheFailed;
  bool get refreshing => _refreshing;
  bool get refreshFailed => _refreshFailed;
  bool get readingArchive => _readingArchive;
  bool get archiveFailed => _archiveFailed;
  List<ArchiveMember> get archive => _archive;
  ImportTarget? get selection => _selection;
  bool get checkingImport => _checkingImport;
  bool? get canLoadDemo => _overview?.canLoadDemo;
  CrewImportPhase? get phase => _phase;
  CrewImportFeedback? get feedback => _feedback;
  ImportReceipt? get receipt => _receipt;
  bool get readingReceipt =>
      _readingLastReceipt || _phase == CrewImportPhase.checkingReceipt;
  bool get lastReceiptFailed => _lastReceiptFailed;
  bool get canRecoverReceipt => _phase == null && _preview != null;

  bool get canRefresh => !_readingSnapshot && !_refreshing && _phase == null;

  bool get canPreview =>
      _selection != null &&
      canLoadDemo == true &&
      !_checkingImport &&
      !_readingSnapshot &&
      !_readingArchive &&
      !_refreshing &&
      !_readingLastReceipt &&
      _preview == null &&
      _phase == null;

  CrewMember? get selectedFeedMember {
    if (_selection case FeedImport(:final member)) {
      return _snapshot?.members
          .where((item) => sameCrewKey(item.key, member))
          .firstOrNull;
    }
    return null;
  }

  ArchiveMember? get selectedArchiveMember {
    if (_selection case ArchiveImport(:final astronautId)) {
      return _archive
          .where((item) => item.astronautId == astronautId)
          .firstOrNull;
    }
    return null;
  }

  Future<void> open(ImportTarget? previous) async {
    await loadLocal();
    if (_disposed || _selection != null) return;
    switch (previous) {
      case FeedImport(:final member):
        final current = _snapshot?.members
            .where((entry) => entry.key.memberId == member.memberId)
            .firstOrNull;
        if (current != null) select(FeedImport(current.key));
      case ArchiveImport(:final astronautId):
        if (_archive.any((entry) => entry.astronautId == astronautId)) {
          select(previous);
        }
      case null:
        return;
    }
  }

  Future<void> loadLocal() async {
    await Future.wait([readCache(), readArchive(), readImportStatus()]);
  }

  Future<void> readLastReceipt() async {
    if (_disposed ||
        _readingLastReceipt ||
        _phase != null ||
        _preview != null) {
      return;
    }
    _readingLastReceipt = true;
    _lastReceiptFailed = false;
    notifyListeners();
    try {
      final receipt = await _api.crew.lastImport();
      if (_disposed) return;
      _receipt = receipt;
    } catch (_) {
      if (_disposed) return;
      _lastReceiptFailed = true;
    }
    _readingLastReceipt = false;
    notifyListeners();
  }

  Future<void> readCache() async {
    if (_disposed || _readingSnapshot || _refreshing) return;
    _readingSnapshot = true;
    _cacheFailed = false;
    notifyListeners();
    try {
      final cached = await _api.crew.cachedSnapshot();
      if (_disposed) return;
      _applySnapshot(cached);
    } catch (_) {
      if (_disposed) return;
      _cacheFailed = true;
    }
    _readingSnapshot = false;
    notifyListeners();
  }

  Future<void> refreshFeed() async {
    if (_disposed || !canRefresh) return;
    final mayFillStore = _storeEmpty != false;
    _refreshing = true;
    _refreshFailed = false;
    notifyListeners();
    try {
      final snapshot = await _api.crew.refreshSnapshot(
        previousSnapshotId: _snapshot?.snapshotId,
      );
      if (_disposed) return;
      _cacheFailed = false;
      _applySnapshot(snapshot, refreshTelemetry: true);
    } catch (_) {
      if (_disposed) return;
      _refreshFailed = true;
    } finally {
      // Telemetry counts toward the empty diary even without a crew import.
      if (mayFillStore) onHistoryChange?.call();
    }
    _refreshing = false;
    notifyListeners();
  }

  void _applySnapshot(
    GroundSnapshot? snapshot, {
    bool refreshTelemetry = false,
  }) {
    _snapshot = snapshot;
    if (_selection case FeedImport(:final member)) {
      final updated = snapshot?.members
          .where((item) => item.key.memberId == member.memberId)
          .firstOrNull;
      if (updated == null) {
        _selection = null;
        telemetry.select(null);
      } else if (refreshTelemetry || !sameCrewKey(member, updated.key)) {
        _selection = FeedImport(updated.key);
        telemetry.select(updated.key, retainFilter: true);
      }
    }
  }

  Future<void> readArchive() async {
    if (_disposed || _readingArchive) return;
    _readingArchive = true;
    _archiveFailed = false;
    notifyListeners();
    try {
      final archive = await _api.crew.listAstronauts();
      if (_disposed) return;
      _archive = List.unmodifiable(archive);
      if (_selection is ArchiveImport && selectedArchiveMember == null) {
        _selection = null;
      }
    } catch (_) {
      if (_disposed) return;
      _archiveFailed = true;
    }
    _readingArchive = false;
    notifyListeners();
  }

  void select(ImportTarget target) {
    if (_disposed || _phase != null || sameImportTarget(_selection, target)) {
      return;
    }
    _selection = target;
    onSelected?.call(target);
    if (_preview == null) _feedback = null;
    telemetry.select(switch (target) {
      FeedImport(:final member) => member,
      ArchiveImport() => null,
    });
    notifyListeners();
  }

  Future<void> readImportStatus() async {
    if (_disposed || _checkingImport) return;
    _checkingImport = true;
    notifyListeners();
    try {
      final status = await _api.zoneStatus();
      if (_disposed) return;
      _storeEmpty = status.isStoreEmpty;
      _overview = status.overview;
    } catch (_) {
      if (_disposed) return;
      _storeEmpty = null;
      _overview = null;
    }
    _checkingImport = false;
    notifyListeners();
  }

  Future<ImportPreview?> prepareImport() async {
    final target = _selection;
    if (_disposed || target == null || !canPreview) return null;
    _phase = CrewImportPhase.preparing;
    _receipt = null;
    _lastReceiptFailed = false;
    _feedback = null;
    notifyListeners();
    await readImportStatus();
    if (_disposed) return null;
    if (canLoadDemo != true) {
      _finishImport(CrewImportFeedback.gateChanged);
      return null;
    }
    try {
      final preview = await _api.crew.prepareImport(target);
      if (_disposed) return null;
      if (sameImportTarget(target, preview.target)) {
        _preview = preview;
        _phase = CrewImportPhase.reviewing;
        notifyListeners();
        return preview;
      }
    } on ApiError catch (error) {
      if (_disposed) return null;
      _finishImport(
        _specificRejection(error) ?? CrewImportFeedback.previewFailed,
      );
      return null;
    } catch (_) {
      if (_disposed) return null;
    }
    _finishImport(CrewImportFeedback.previewFailed);
    return null;
  }

  void cancelImport(ImportPreview preview) {
    if (_disposed || !identical(_preview, preview)) return;
    if (_phase != CrewImportPhase.reviewing) return;
    _finishImport(CrewImportFeedback.cancelled);
  }

  Future<void> confirmImport(ImportPreview preview) async {
    if (_disposed || !identical(_preview, preview)) return;
    if (_phase != CrewImportPhase.reviewing) return;
    _phase = CrewImportPhase.confirming;
    notifyListeners();
    await readImportStatus();
    if (_disposed) return;
    if (canLoadDemo != true || preview.replacesDemo != _overview?.isDemo) {
      _finishImport(CrewImportFeedback.gateChanged);
      return;
    }
    final receipt = await _confirm(preview);
    if (receipt != null && !_disposed) await _acceptReceipt(receipt);
  }

  Future<ImportReceipt?> _confirm(ImportPreview preview) async {
    try {
      return await observeDemoWrite(
        () => _api.crew.confirmImport(preview),
        onHistoryChange: onHistoryChange,
      );
    } on ApiError catch (error) {
      if (_disposed) return null;
      final rejection = _specificRejection(error);
      if (rejection != null || error.isDefinitiveRejection) {
        _finishImport(rejection ?? CrewImportFeedback.confirmFailed);
        return null;
      }
    } catch (_) {
      if (_disposed) return null;
    }
    await _recoverReceipt(preview);
    return null;
  }

  Future<void> recoverImportReceipt() async {
    final preview = _preview;
    if (_disposed || !canRecoverReceipt || preview == null) return;
    await _recoverReceipt(preview);
  }

  Future<void> _recoverReceipt(ImportPreview preview) async {
    _phase = CrewImportPhase.checkingReceipt;
    _feedback = null;
    notifyListeners();
    final ImportReceipt? receipt;
    try {
      receipt = await _api.crew.lastImport(preview: preview);
    } catch (_) {
      if (_disposed) return;
      _phase = null;
      _feedback = CrewImportFeedback.receiptUncertain;
      notifyListeners();
      return;
    }
    if (_disposed) return;
    if (receipt == null) {
      _finishImport(CrewImportFeedback.receiptMissing);
      return;
    }
    await _acceptReceipt(receipt);
  }

  Future<void> _acceptReceipt(ImportReceipt receipt) async {
    _receipt = receipt;
    notifyListeners();
    await loadLocal();
    if (!_disposed) _finishImport();
  }

  CrewImportFeedback? _specificRejection(ApiError error) =>
      switch (error.code) {
        ApiErrorCodes.pendingPulse => CrewImportFeedback.pendingPulse,
        ApiErrorCodes.pendingAction => CrewImportFeedback.pendingAction,
        'real_data_present' => CrewImportFeedback.gateChanged,
        _ => null,
      };

  void _finishImport([CrewImportFeedback? feedback]) {
    _preview = null;
    _phase = null;
    _feedback = feedback;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    telemetry.dispose();
    super.dispose();
  }
}

CrewOrigin importOrigin(ImportTarget target) => switch (target) {
  FeedImport() => CrewOrigin.simulatedFeed,
  ArchiveImport() => CrewOrigin.simulationArchive,
};
