import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../platform/pulsys_api.dart';

bool hasFutureRecordTimestamp(RecordPoint point, DateTime nowUtc) =>
    point.futureTimestamp || point.measuredAtUtc.isAfter(nowUtc);

BodyZone? recordBodyZone(RecordPoint point) => switch (point.value) {
  SymptomValue(:final bodyZone) => bodyZone,
  _ => null,
};

@immutable
final class RecordTrendPoint {
  RecordTrendPoint(RecordPoint point)
    : measuredAtUtc = point.measuredAtUtc,
      source = point.source,
      values = _chartValues(point.value);

  final DateTime measuredAtUtc;
  final RecordSource source;
  final ({double primary, double? secondary}) values;

  static ({double primary, double? secondary}) _chartValues(RecordValue value) {
    return switch (value) {
      BloodPressureValue(:final systolicMmHg, :final diastolicMmHg) => (
        primary: systolicMmHg,
        secondary: diastolicMmHg,
      ),
      HeartRateValue(:final bpm) => (primary: bpm, secondary: null),
      BodyTemperatureValue(:final celsius) => (
        primary: celsius,
        secondary: null,
      ),
      GlucoseValue(:final mgDl) => (primary: mgDl, secondary: null),
      SleepValue(:final hours) => (primary: hours, secondary: null),
      MoodValue(:final score) => (primary: score.toDouble(), secondary: null),
      OxygenInBloodValue(:final percentage) => (
        primary: percentage,
        secondary: null,
      ),
      SpaceRadiationValue(:final usvH) => (primary: usvH, secondary: null),
      DistanceFromEarthValue(:final km) => (primary: km, secondary: null),
      NutritionValue(:final kcal) => (primary: kcal, secondary: null),
      SymptomValue(:final score) => (
        primary: score.toDouble(),
        secondary: null,
      ),
    };
  }
}

@immutable
final class RecordHistoryTrend {
  RecordHistoryTrend._(
    List<RecordTrendPoint> points,
    this.sourceCount, {
    required this.hasDemoReadings,
  }) : points = List<RecordTrendPoint>.unmodifiable(points),
       minimum = points.map(_lower).reduce(math.min),
       maximum = points.map(_upper).reduce(math.max);

  static const int pointLimit = 30;
  final List<RecordTrendPoint> points;
  final int sourceCount;
  final bool hasDemoReadings;
  final double minimum;
  final double maximum;

  bool get hasSecondary => points.first.values.secondary != null;
  DateTime get startUtc => points.first.measuredAtUtc;
  DateTime get endUtc => points.last.measuredAtUtc;

  static RecordHistoryTrend? fromRecords(
    List<RecordPoint> newestFirst,
    DateTime nowUtc,
  ) {
    final effective = newestFirst.reversed
        .where(
          (point) =>
              point.effective && !hasFutureRecordTimestamp(point, nowUtc),
        )
        .toList(growable: false);
    if (effective.isEmpty) return null;
    final demoOnly = effective.every((point) => point.isDemo);
    final points = effective
        .where((point) => point.isDemo == demoOnly)
        .map(RecordTrendPoint.new)
        .toList(growable: false);
    return RecordHistoryTrend._(
      _sample(points),
      points.length,
      hasDemoReadings: demoOnly,
    );
  }

  static double _lower(RecordTrendPoint point) => math.min(
    point.values.primary,
    point.values.secondary ?? point.values.primary,
  );

  static double _upper(RecordTrendPoint point) => math.max(
    point.values.primary,
    point.values.secondary ?? point.values.primary,
  );

  static List<RecordTrendPoint> _sample(List<RecordTrendPoint> points) {
    if (points.length <= pointLimit) return points;

    final selected = <int>{0, points.length - 1};
    selected.addAll(_extrema(points, (point) => point.values.primary));
    if (points.first.values.secondary != null) {
      selected.addAll(
        _extrema(
          points,
          (point) => point.values.secondary ?? point.values.primary,
        ),
      );
    }
    final available = <int>[
      for (var index = 1; index < points.length - 1; index++)
        if (!selected.contains(index)) index,
    ];
    final slots = pointLimit - selected.length;
    for (var slot = 0; slot < slots; slot++) {
      final middle = (2 * slot + 1) * available.length ~/ (2 * slots);
      selected.add(available[middle]);
    }
    final chronological = selected.toList()..sort();
    return chronological.map((index) => points[index]).toList(growable: false);
  }

  static List<int> _extrema(
    List<RecordTrendPoint> points,
    double Function(RecordTrendPoint) valueOf,
  ) {
    var minIndex = 0;
    var maxIndex = 0;
    for (var index = 1; index < points.length; index++) {
      final value = valueOf(points[index]);
      if (value < valueOf(points[minIndex])) minIndex = index;
      if (value > valueOf(points[maxIndex])) maxIndex = index;
    }
    return <int>[minIndex, maxIndex];
  }
}
