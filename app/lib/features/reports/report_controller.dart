import 'package:flutter/foundation.dart';

import '../../platform/pulsys_api.dart';

enum ReportExportFailure { general, telemetryLimit }

enum ReportCopyStatus { idle, copying, saved, cancelled, failed }

final class ReportController extends ChangeNotifier {
  ReportController(this._api);

  final PulsysApi _api;
  HealthOverview? _preview;
  ExportReceipt? _receipt;
  ReportExportFailure? _failure;
  bool _loading = false;
  bool _exporting = false;
  bool _includeTelemetry = false;
  ReportCopyStatus _copy = ReportCopyStatus.idle;
  bool _disposed = false;

  HealthOverview? get preview => _preview;
  ExportReceipt? get receipt => _receipt;
  ReportExportFailure? get failure => _failure;
  bool get loading => _loading;
  bool get exporting => _exporting;
  bool get includeTelemetry => _includeTelemetry;
  ReportCopyStatus get copy => _copy;
  bool get busy => _exporting || _copy == ReportCopyStatus.copying;

  Future<void> loadPreview() async {
    if (_disposed || _loading) return;
    _loading = true;
    notifyListeners();
    try {
      _preview = (await _api.zoneStatus()).overview;
    } catch (_) {
      _preview = null;
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  void selectContents({required bool includeTelemetry}) {
    if (_disposed || busy || _includeTelemetry == includeTelemetry) return;
    _includeTelemetry = includeTelemetry;
    _receipt = null;
    _failure = null;
    _copy = ReportCopyStatus.idle;
    notifyListeners();
  }

  Future<void> export() async {
    if (_disposed || busy) return;
    _exporting = true;
    _copy = ReportCopyStatus.idle;
    _receipt = null;
    _failure = null;
    notifyListeners();
    try {
      _receipt = await _api.journal.exportJson(
        includeTelemetry: _includeTelemetry,
      );
    } on ApiError catch (error) {
      _failure =
          error.code == ApiErrorCodes.invalidValue &&
              error.field == 'include_telemetry'
          ? ReportExportFailure.telemetryLimit
          : ReportExportFailure.general;
    } catch (_) {
      _failure = ReportExportFailure.general;
    } finally {
      _exporting = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> saveCopy() async {
    final source = _receipt;
    if (_disposed || busy || source == null) return;
    _copy = ReportCopyStatus.copying;
    notifyListeners();
    try {
      _copy = switch (await _api.journal.saveExportCopy(source)) {
        ExportCopyResult.saved => ReportCopyStatus.saved,
        ExportCopyResult.cancelled => ReportCopyStatus.cancelled,
      };
    } on ApiError {
      _copy = ReportCopyStatus.failed;
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
