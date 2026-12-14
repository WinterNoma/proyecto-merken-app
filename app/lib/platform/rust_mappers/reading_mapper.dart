import '../generated/api/journal.dart' as wire;
import '../pulsys_api.dart';
import 'catalog_mapper.dart';
import 'pulse_mapper.dart';
import 'rust_values.dart';

wire.RecordInput recordInputToRust(RecordInput input) => wire.RecordInput(
  key: input.key,
  value: _valueToRust(input.value),
  measuredAtMs: input.measuredAtUtc?.millisecondsSinceEpoch,
  note: input.note,
  replaces: input.replaces,
);

wire.RecordQuery recordQueryToRust(RecordQuery query) => wire.RecordQuery(
  indicator: indicatorToRust(query.indicator),
  bodyZone: mapOptional(query.bodyZone, bodyZoneToRust),
  fromMs: query.fromUtc?.millisecondsSinceEpoch,
  toMs: query.toUtc?.millisecondsSinceEpoch,
  limit: query.limit,
  includeSuperseded: query.includeSuperseded,
);

RecordPoint recordPointFromRust(wire.RecordPoint point) => RecordPoint(
  recordId: point.recordId,
  rootId: point.rootId,
  replaces: point.replaces,
  value: recordValueFromRust(point.value),
  note: point.note,
  source: recordSourceFromRust(point.source),
  measuredAtUtc: utcFromMilliseconds(point.measuredAtMs),
  loggedAtUtc: utcFromMilliseconds(point.loggedAtMs),
  isDemo: point.isDemo,
  effective: point.effective,
  supersededBy: point.supersededBy,
  futureTimestamp: point.futureTimestamp,
);

wire.RecordValue _valueToRust(RecordValue value) => switch (value) {
  HeartRateValue(:final bpm) => wire.RecordValue.heartRate(bpm: bpm),
  BloodPressureValue(:final systolicMmHg, :final diastolicMmHg) =>
    wire.RecordValue.bloodPressure(
      wire.BloodPressureMmHg(
        systolicMmHg: systolicMmHg,
        diastolicMmHg: diastolicMmHg,
      ),
    ),
  BodyTemperatureValue(:final celsius) => wire.RecordValue.bodyTemperature(
    celsius: celsius,
  ),
  GlucoseValue(:final mgDl) => wire.RecordValue.glucose(mgDl: mgDl),
  SleepValue(
    :final hours,
    :final quality,
    :final windowStartUtc,
    :final windowEndUtc,
  ) =>
    wire.RecordValue.sleep(
      wire.SleepWindow(
        hours: hours,
        quality: mapOptional(quality, sleepQualityToRust),
        windowStartMs: windowStartUtc.millisecondsSinceEpoch,
        windowEndMs: windowEndUtc.millisecondsSinceEpoch,
      ),
    ),
  MoodValue(:final score) => wire.RecordValue.mood(score: _unsignedByte(score)),
  OxygenInBloodValue(:final percentage) => wire.RecordValue.oxygenInBlood(
    percentage: percentage,
  ),
  SpaceRadiationValue(:final usvH) => wire.RecordValue.spaceRadiation(
    usvH: usvH,
  ),
  DistanceFromEarthValue(:final km) => wire.RecordValue.distanceFromEarth(
    km: km,
  ),
  NutritionValue(:final kcal) => wire.RecordValue.nutrition(kcal: kcal),
  SymptomValue(:final bodyZone, :final score, :final description) =>
    wire.RecordValue.symptom(
      wire.SymptomReading(
        bodyZone: bodyZoneToRust(bodyZone),
        score: _unsignedByte(score),
        description: description,
      ),
    ),
};

int _unsignedByte(int score) {
  if (score < 0 || score > 255) {
    throw const ApiError(
      code: ApiErrorCodes.invalidValue,
      field: 'value.score',
      message: 'The score cannot be represented by the native field.',
    );
  }
  return score;
}

RecordValue recordValueFromRust(wire.RecordValue value) => switch (value) {
  wire.RecordValue_HeartRate(:final bpm) => HeartRateValue(bpm: bpm),
  wire.RecordValue_BloodPressure(
    field0: wire.BloodPressureMmHg(:final systolicMmHg, :final diastolicMmHg),
  ) =>
    BloodPressureValue(
      systolicMmHg: systolicMmHg,
      diastolicMmHg: diastolicMmHg,
    ),
  wire.RecordValue_BodyTemperature(:final celsius) => BodyTemperatureValue(
    celsius: celsius,
  ),
  wire.RecordValue_Glucose(:final mgDl) => GlucoseValue(mgDl: mgDl),
  wire.RecordValue_Sleep(
    field0: wire.SleepWindow(
      :final hours,
      :final quality,
      :final windowStartMs,
      :final windowEndMs,
    ),
  ) =>
    SleepValue(
      hours: hours,
      quality: mapOptional(quality, sleepQualityFromRust),
      windowStartUtc: utcFromMilliseconds(windowStartMs),
      windowEndUtc: utcFromMilliseconds(windowEndMs),
    ),
  wire.RecordValue_Mood(:final score) => MoodValue(score: score),
  wire.RecordValue_OxygenInBlood(:final percentage) => OxygenInBloodValue(
    percentage: percentage,
  ),
  wire.RecordValue_SpaceRadiation(:final usvH) => SpaceRadiationValue(
    usvH: usvH,
  ),
  wire.RecordValue_DistanceFromEarth(:final km) => DistanceFromEarthValue(
    km: km,
  ),
  wire.RecordValue_Nutrition(:final kcal) => NutritionValue(kcal: kcal),
  wire.RecordValue_Symptom(
    field0: wire.SymptomReading(
      :final bodyZone,
      :final score,
      :final description,
    ),
  ) =>
    SymptomValue(
      bodyZone: bodyZoneFromRust(bodyZone),
      score: score,
      description: description,
    ),
};
