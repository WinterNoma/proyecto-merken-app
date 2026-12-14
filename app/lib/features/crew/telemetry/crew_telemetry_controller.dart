import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../platform/pulsys_api.dart';

bool sameCrewKey(CrewKey first, CrewKey second) =>
    first.snapshotId == second.snapshotId && first.memberId == second.memberId;

bool sameImportTarget(ImportTarget? first, ImportTarget second) => switch ((
  first,
  second,
)) {
  (FeedImport(member: final a), FeedImport(member: final b)) => sameCrewKey(
    a,
    b,
  ),
  (ArchiveImport(astronautId: final a), ArchiveImport(astronautId: final b)) =>
    a == b,
  _ => false,
};

enum TelemetryLoad { idle, loading, ready, failed }

final class CrewTelemetryController extends ChangeNotifier {
  CrewTelemetryController(this._api);

  static const readingLimit = 25;
  final CrewApi _api;
  int _readingsRequest = 0;
  int _checkRequest = 0;
  bool _disposed = false;
  CrewKey? _member;
  TelemetryMetric? _metric;
  List<TelemetryPoint> _points = const [];
  TelemetryCheck? _check;
  TelemetryLoad _readingsLoad = TelemetryLoad.idle;
  TelemetryLoad _checkLoad = TelemetryLoad.idle;

  TelemetryMetric? get metric => _metric;
  List<TelemetryPoint> get points => _points;
  TelemetryCheck? get check => _check;
  TelemetryLoad get readingsLoad => _readingsLoad;
  TelemetryLoad get checkLoad => _checkLoad;

  void select(CrewKey? member, {bool retainFilter = false}) {
    final metric = retainFilter ? _metric : null;
    _member = member;
    _metric = metric;
    _readingsRequest++;
    _checkRequest++;
    _points = const [];
    _check = null;
    _readingsLoad = TelemetryLoad.idle;
    _checkLoad = TelemetryLoad.idle;
    if (member == null) {
      notifyListeners();
      return;
    }
    unawaited(loadReadings());
    unawaited(checkChain());
  }

  void filter(TelemetryMetric? metric) {
    if (_disposed || _member == null || _metric == metric) return;
    _metric = metric;
    unawaited(loadReadings());
  }

  Future<void> loadReadings() async {
    final member = _member;
    final metric = _metric;
    if (member == null || _disposed) return;
    final request = ++_readingsRequest;
    _points = const [];
    _readingsLoad = TelemetryLoad.loading;
    notifyListeners();
    try {
      final points = await _api.listTelemetry(
        TelemetryQuery(member: member, metric: metric, limit: readingLimit),
      );
      if (!_currentReadings(request)) return;
      _acceptPoints(points, member, metric);
    } catch (_) {
      if (!_currentReadings(request)) return;
      _readingsLoad = TelemetryLoad.failed;
    }
    notifyListeners();
  }

  bool _currentReadings(int request) =>
      !_disposed && _readingsRequest == request;

  void _acceptPoints(
    List<TelemetryPoint> points,
    CrewKey member,
    TelemetryMetric? metric,
  ) {
    final matching = points.every(
      (point) =>
          sameCrewKey(point.member, member) &&
          (metric == null || point.reading.metric == metric),
    );
    if (!matching || points.length > readingLimit) {
      _readingsLoad = TelemetryLoad.failed;
      return;
    }
    _points = List.unmodifiable(points);
    _readingsLoad = TelemetryLoad.ready;
  }

  Future<void> checkChain() async {
    final member = _member;
    if (member == null || _disposed) return;
    final request = ++_checkRequest;
    _check = null;
    _checkLoad = TelemetryLoad.loading;
    notifyListeners();
    try {
      final check = await _api.verifyChain(member);
      if (!_currentCheck(request)) return;
      if (sameCrewKey(check.member, member)) {
        _check = check;
        _checkLoad = TelemetryLoad.ready;
      } else {
        _checkLoad = TelemetryLoad.failed;
      }
    } catch (_) {
      if (!_currentCheck(request)) return;
      _checkLoad = TelemetryLoad.failed;
    }
    notifyListeners();
  }

  bool _currentCheck(int request) => !_disposed && _checkRequest == request;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
