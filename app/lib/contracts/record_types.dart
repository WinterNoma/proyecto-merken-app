import 'package:flutter/foundation.dart';

import 'catalog.dart';
import 'pulse_types.dart';

@immutable
sealed class RecordValue {
  const RecordValue(this.indicator);

  final Indicator indicator;
}

@immutable
final class HeartRateValue extends RecordValue {
  const HeartRateValue({required this.bpm}) : super(Indicator.heartRate);

  final double bpm;
}

@immutable
final class BloodPressureValue extends RecordValue {
  const BloodPressureValue({
    required this.systolicMmHg,
    required this.diastolicMmHg,
  }) : super(Indicator.bloodPressure);

  final double systolicMmHg;
  final double diastolicMmHg;
}

@immutable
final class BodyTemperatureValue extends RecordValue {
  const BodyTemperatureValue({required this.celsius})
    : super(Indicator.bodyTemperature);

  final double celsius;
}

@immutable
final class GlucoseValue extends RecordValue {
  const GlucoseValue({required this.mgDl}) : super(Indicator.glucose);

  final double mgDl;
}

@immutable
final class SleepValue extends RecordValue {
  SleepValue({
    required this.hours,
    this.quality,
    required DateTime windowStartUtc,
    required DateTime windowEndUtc,
  }) : windowStartUtc = windowStartUtc.toUtc(),
       windowEndUtc = windowEndUtc.toUtc(),
       super(Indicator.sleep);

  final double hours;
  final SleepQuality? quality;
  final DateTime windowStartUtc;
  final DateTime windowEndUtc;
}

@immutable
final class MoodValue extends RecordValue {
  const MoodValue({required this.score}) : super(Indicator.mood);

  final int score;
}

@immutable
final class OxygenInBloodValue extends RecordValue {
  const OxygenInBloodValue({required this.percentage})
    : super(Indicator.oxygenInBlood);

  final double percentage;
}

@immutable
final class SpaceRadiationValue extends RecordValue {
  const SpaceRadiationValue({required this.usvH})
    : super(Indicator.spaceRadiation);

  final double usvH;
}

@immutable
final class DistanceFromEarthValue extends RecordValue {
  const DistanceFromEarthValue({required this.km})
    : super(Indicator.distanceFromEarth);

  final double km;
}

@immutable
final class NutritionValue extends RecordValue {
  const NutritionValue({required this.kcal}) : super(Indicator.nutrition);

  final double kcal;
}

@immutable
final class SymptomValue extends RecordValue {
  const SymptomValue({
    required this.bodyZone,
    required this.score,
    this.description,
  }) : super(Indicator.symptom);

  final BodyZone bodyZone;
  final int score;
  final String? description;
}

@immutable
final class RecordInput {
  RecordInput({
    required this.key,
    required this.value,
    DateTime? measuredAtUtc,
    this.note,
    this.replaces,
  }) : measuredAtUtc = measuredAtUtc?.toUtc();

  final String key;
  final RecordValue value;
  final DateTime? measuredAtUtc;
  final String? note;
  final String? replaces;
}

@immutable
final class RecordQuery {
  RecordQuery({
    required this.indicator,
    this.bodyZone,
    DateTime? fromUtc,
    DateTime? toUtc,
    this.limit,
    this.includeSuperseded = false,
  }) : fromUtc = fromUtc?.toUtc(),
       toUtc = toUtc?.toUtc();

  final Indicator indicator;
  final BodyZone? bodyZone;
  final DateTime? fromUtc;
  final DateTime? toUtc;
  final int? limit;
  final bool includeSuperseded;
}

@immutable
final class RecordPoint {
  RecordPoint({
    required this.recordId,
    required this.rootId,
    this.replaces,
    required this.value,
    this.note,
    required this.source,
    required DateTime measuredAtUtc,
    required DateTime loggedAtUtc,
    required this.isDemo,
    required this.effective,
    this.supersededBy,
    required this.futureTimestamp,
  }) : measuredAtUtc = measuredAtUtc.toUtc(),
       loggedAtUtc = loggedAtUtc.toUtc();

  final String recordId;
  final String rootId;
  final String? replaces;
  final RecordValue value;
  final String? note;
  final RecordSource source;
  final DateTime measuredAtUtc;
  final DateTime loggedAtUtc;
  final bool isDemo;
  final bool effective;
  final String? supersededBy;
  final bool futureTimestamp;
}
