import 'package:flutter/foundation.dart';

import '../../../platform/pulsys_api.dart';
import '../history_visit.dart';
import 'record_history_trend.dart';

enum RecordHistoryRange {
  all(null),
  hours6(Duration(hours: 6)),
  hours24(Duration(hours: 24)),
  days7(Duration(days: 7));

  const RecordHistoryRange(this.duration);
  final Duration? duration;
}

sealed class RecordHistoryResult {
  const RecordHistoryResult();
}

final class RecordHistoryLoading extends RecordHistoryResult {
  const RecordHistoryLoading();
}

final class RecordHistoryFailure extends RecordHistoryResult {
  const RecordHistoryFailure();
}

final class RecordHistoryReady extends RecordHistoryResult {
  RecordHistoryReady(
    List<RecordPoint> points,
    this.nowUtc, {
    required this.trend,
  }) : points = List<RecordPoint>.unmodifiable(points);

  final List<RecordPoint> points;
  final DateTime nowUtc;
  final RecordHistoryTrend? trend;
}

final class RecordHistoryController extends ChangeNotifier {
  RecordHistoryController({
    required this._api,
    required this.indicator,
    BodyZone? initialZone,
    DateTime Function()? clock,
  }) : _zone = indicator == Indicator.symptom ? initialZone : null,
       _clock = clock ?? DateTime.now;

  static const int sourceLimit = 2000;

  final PulsysApi _api;
  final Indicator indicator;
  final DateTime Function() _clock;
  BodyZone? _zone;
  RecordHistoryRange _range = RecordHistoryRange.all;
  bool _includeSuperseded = false;
  RecordHistoryResult _result = const RecordHistoryLoading();
  bool _disposed = false;
  int _requestId = 0;
  bool _replacing = false;
  bool get replacing => _replacing;

  BodyZone? get zone => _zone;
  RecordHistoryRange get range => _range;
  bool get includeSuperseded => _includeSuperseded;
  RecordHistoryResult get result => _result;
  bool get chartNeedsZone => indicator == Indicator.symptom && _zone == null;

  Future<void> selectZone(BodyZone? zone) async {
    if (_zone == zone) return;
    _zone = zone;
    await load();
  }

  Future<void> selectRange(RecordHistoryRange range) async {
    if (_range == range) return;
    _range = range;
    await load();
  }

  Future<void> showSuperseded({required bool include}) async {
    if (_includeSuperseded == include) return;
    final result = _result;
    _includeSuperseded = include;
    await _load(
      throughUtc: result is RecordHistoryReady ? result.nowUtc : null,
    );
  }

  Future<void> load() => _load();

  Future<void> afterEdit(HistoryChange change) => _load(afterEdit: change);

  Future<void> _load({DateTime? throughUtc, HistoryChange? afterEdit}) async {
    if (_disposed) return;
    final requestId = ++_requestId;
    final nowUtc = throughUtc ?? _clock().toUtc();
    final duration = _range.duration;
    final query = RecordQuery(
      indicator: indicator,
      bodyZone: _zone,
      fromUtc: duration == null ? null : nowUtc.subtract(duration),
      toUtc: duration == null ? null : nowUtc,
      limit: sourceLimit,
      includeSuperseded: _includeSuperseded,
    );
    final previous = _result;
    final retainLayout =
        afterEdit != null &&
        previous is RecordHistoryReady &&
        (afterEdit == HistoryChange.unchanged ||
            !previous.points.any((point) => point.isDemo));
    _replacing = retainLayout && afterEdit == HistoryChange.possible;
    if (!retainLayout) _result = const RecordHistoryLoading();
    notifyListeners();
    try {
      final points = await _api.journal.listRecords(query);
      if (_stale(requestId)) return;
      final trend = await _loadTrend(query, points, nowUtc);
      if (_stale(requestId)) return;
      _result = RecordHistoryReady(points, nowUtc, trend: trend);
    } on ApiError {
      if (_stale(requestId)) return;
      _result = const RecordHistoryFailure();
    }
    _replacing = false;
    notifyListeners();
  }

  Future<RecordHistoryTrend?> _loadTrend(
    RecordQuery tableQuery,
    List<RecordPoint> tablePoints,
    DateTime nowUtc,
  ) async {
    if (chartNeedsZone) return null;

    // At the limit, replaced versions can occupy slots ahead of effective readings.
    final canBeTruncated =
        tableQuery.includeSuperseded &&
        tablePoints.length == sourceLimit &&
        tablePoints.any((point) => !point.effective || point.futureTimestamp);
    final effectivePoints = canBeTruncated
        ? await _api.journal.listRecords(
            RecordQuery(
              indicator: tableQuery.indicator,
              bodyZone: tableQuery.bodyZone,
              fromUtc: tableQuery.fromUtc,
              toUtc: tableQuery.toUtc,
              limit: sourceLimit,
            ),
          )
        : tablePoints;
    return RecordHistoryTrend.fromRecords(effectivePoints, nowUtc);
  }

  bool _stale(int requestId) => _disposed || requestId != _requestId;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
