import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:pulsys/features/history/pulse_trend.dart';
import 'package:pulsys/platform/device/app_environment.dart';
import 'package:pulsys/platform/pulsys_api.dart';
import 'package:pulsys/platform/rust_adapter.dart';

const _historyLimit = 2000;
const _drawnPoints = 30;
const _warmups = 3;
const _sampleCount = 25;
const _seedProgressInterval = 250;

Future<void> main() async {
  if (!kProfileMode) {
    _log('FAILED reason=profile_required');
    return;
  }

  final binding = WidgetsFlutterBinding.ensureInitialized();
  _showStatus('Measuring pulse series');
  var readings = 0;
  try {
    await binding.waitUntilFirstFrameRasterized;
    final environment = await AppEnvironment.load();
    final anchorMs = DateTime.now().millisecondsSinceEpoch;
    // Separate the fixture timestamps while preserving their one-second spacing.
    for (final (size, offsetMs) in const [
      (_drawnPoints, 0),
      (_historyLimit, 1),
    ]) {
      readings = size;
      final latestUtc = DateTime.fromMillisecondsSinceEpoch(
        anchorMs - offsetMs,
        isUtc: true,
      );
      await _withTemporaryStore(environment, _Series(readings, latestUtc));
    }
  } catch (error) {
    _log('FAILED readings=$readings reason=${_failureCode(error)}');
    _showStatus('Pulse series measurements failed');
    return;
  }

  _log('DONE');
  _showStatus('Pulse series measurements complete');
}

Future<void> _withTemporaryStore(
  AppEnvironment environment,
  _Series series,
) async {
  _log('START readings=${series.count}');
  final directory = await environment.privateDirectory.createTemp(
    'profile-series-',
  );
  try {
    final api = await RustAdapter.open(
      privateDirectory: directory,
      appVersion: environment.appVersion,
    );
    try {
      await _profileSeries(api, series);
    } finally {
      await api.close();
    }
  } finally {
    await directory.delete(recursive: true);
  }
}

Future<void> _profileSeries(PulsysApi api, _Series series) async {
  final query = HistoryQuery(limit: _historyLimit);
  if ((await api.effectivePulseHistory(query)).isNotEmpty) {
    throw _Check.nonemptyFixture;
  }
  await _seedSeries(api, series);

  final history = await _measureApi(
    readings: series.count,
    operation: 'effectivePulseHistory',
    run: () => api.effectivePulseHistory(query),
    verify: (points) => _verifyHistoryBounds(points, series),
  );
  _verifyHistory(history, series);
  await _measureApi(
    readings: series.count,
    operation: 'zoneStatus',
    run: api.zoneStatus,
    verify: (snapshot) => _verifyZones(snapshot, history.first),
  );
  _measureTrend(history);
  _log('VERIFIED readings=${series.count} trend_points=$_drawnPoints');
}

final class _Series {
  const _Series(this.count, this.latestUtc);

  static const lowestBpm = 72;
  static const _bpmCycle = 19;
  static const highestBpm = lowestBpm + _bpmCycle - 1;

  final int count;
  final DateTime latestUtc;

  DateTime measuredAt(int oldestFirstIndex) =>
      latestUtc.subtract(Duration(seconds: count - 1 - oldestFirstIndex));

  Bpm bpmAt(int oldestFirstIndex) =>
      Bpm((lowestBpm + (count - 1 - oldestFirstIndex) % _bpmCycle).toDouble());

  PulseInput inputAt(int oldestFirstIndex) {
    final seriesHex = count.toRadixString(16).padLeft(4, '0');
    final indexHex = oldestFirstIndex.toRadixString(16).padLeft(8, '0');
    return PulseInput(
      key: '5489a220-3a24-4abd-8a2e-$seriesHex$indexHex',
      bpm: bpmAt(oldestFirstIndex),
      measuredAtUtc: measuredAt(oldestFirstIndex),
    );
  }
}

Future<void> _seedSeries(PulsysApi api, _Series series) async {
  final stopwatch = Stopwatch()..start();
  for (var index = 0; index < series.count; index++) {
    await _savePulse(api, series.inputAt(index));
    final recorded = index + 1;
    if (recorded % _seedProgressInterval == 0 && recorded < series.count) {
      _log('SEED readings=${series.count} recorded=$recorded');
    }
  }
  stopwatch.stop();
  _log(
    'SEEDED readings=${series.count} elapsed_us=${stopwatch.elapsedMicroseconds}',
  );
}

Future<void> _savePulse(PulsysApi api, PulseInput input) async {
  final action = await api.preparePulse(input);
  var outcome = await api.confirmPulse(action);
  if (outcome case NeedsConfirmation(:final prepared)) {
    outcome = await api.confirmPulse(prepared.approve());
  }
  if (outcome is! Saved ||
      outcome.receipt.key != input.key ||
      outcome.receipt.measuredAtUtc != input.measuredAtUtc ||
      outcome.receipt.bpm != input.bpm ||
      outcome.receipt.isDemo) {
    throw _Check.seedReceipt;
  }
}

Future<T> _measureApi<T>({
  required int readings,
  required String operation,
  required Future<T> Function() run,
  required void Function(T) verify,
}) async {
  final timing = _Timing();
  late T result;
  for (var sample = -_warmups; sample < _sampleCount; sample++) {
    timing.start();
    result = await run();
    timing.stop(keep: sample >= 0);
    verify(result);
  }
  timing.log(readings: readings, operation: operation);
  return result;
}

void _measureTrend(List<PulsePoint> history) {
  final timing = _Timing();
  for (var sample = -_warmups; sample < _sampleCount; sample++) {
    timing.start();
    final trend = PulseTrend.fromEffectiveHistory(history);
    timing.stop(keep: sample >= 0);
    _verifyTrend(trend, history);
  }
  timing.log(
    readings: history.length,
    operation: 'PulseTrend.fromEffectiveHistory',
  );
}

final class _Timing {
  final _stopwatch = Stopwatch();
  final _samplesUs = <int>[];

  void start() => _stopwatch
    ..reset()
    ..start();

  void stop({required bool keep}) {
    _stopwatch.stop();
    if (keep) _samplesUs.add(_stopwatch.elapsedMicroseconds);
  }

  void log({required int readings, required String operation}) {
    final sortedUs = [..._samplesUs]..sort();
    final p50Us = _nearestRank(sortedUs, 50);
    final p95Us = _nearestRank(sortedUs, 95);
    _log(
      'MEASURE readings=$readings operation=$operation warmups=$_warmups '
      'n=${sortedUs.length} p50_us=$p50Us p95_us=$p95Us '
      'samples_us=${_samplesUs.join(',')}',
    );
  }

  int _nearestRank(List<int> sorted, int percentile) =>
      sorted[(sorted.length * percentile + 99) ~/ 100 - 1];
}

void _verifyHistoryBounds(List<PulsePoint> history, _Series series) {
  if (history.length != series.count ||
      history.first.measuredAtUtc != series.latestUtc ||
      history.last.measuredAtUtc != series.measuredAt(0)) {
    throw _Check.historyBounds;
  }
}

void _verifyHistory(List<PulsePoint> history, _Series series) {
  for (var index = 0; index < history.length; index++) {
    final expected = series.count - 1 - index;
    final point = history[index];
    if (point.measuredAtUtc != series.measuredAt(expected) ||
        point.bpm != series.bpmAt(expected) ||
        point.source != RecordSource.form ||
        point.isDemo) {
      throw _Check.historyContent;
    }
  }
}

void _verifyZones(ZoneSnapshot snapshot, PulsePoint latest) {
  if (snapshot.isStoreEmpty ||
      snapshot.isDemo ||
      snapshot.overview == null ||
      snapshot.zones.length != BodyZone.values.length ||
      snapshot.zones.map((zone) => zone.zoneId).toSet().length !=
          BodyZone.values.length ||
      snapshot.pulse.evaluatedRecordId != latest.recordId ||
      snapshot.pulse.latestMeasuredAtUtc != latest.measuredAtUtc) {
    throw _Check.zoneStatus;
  }
}

void _verifyTrend(PulseTrend? trend, List<PulsePoint> history) {
  if (trend == null ||
      trend.sourceCount != history.length ||
      trend.points.length != _drawnPoints ||
      trend.points.first.recordId != history.last.recordId ||
      trend.points.last.recordId != history.first.recordId ||
      trend.minimumBpm.value != _Series.lowestBpm ||
      trend.maximumBpm.value != _Series.highestBpm ||
      trend.hasDemoReadings) {
    throw _Check.trend;
  }
  for (var index = 1; index < trend.points.length; index++) {
    if (!trend.points[index].measuredAtUtc.isAfter(
      trend.points[index - 1].measuredAtUtc,
    )) {
      throw _Check.trendOrder;
    }
  }
}

enum _Check implements Exception {
  nonemptyFixture,
  seedReceipt,
  historyBounds,
  historyContent,
  zoneStatus,
  trend,
  trendOrder,
}

String _failureCode(Object error) => switch (error) {
  _Check(:final name) => name,
  ApiError(:final code, :final field) => '$code field=${field ?? 'none'}',
  _ => '${error.runtimeType}',
};

void _log(String message) => debugPrintSynchronously('PULSYS_SERIES $message');

void _showStatus(String message) => runApp(
  Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: const Color(0xFF101216),
      child: Center(
        child: Text(
          message,
          style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 18),
        ),
      ),
    ),
  ),
);
