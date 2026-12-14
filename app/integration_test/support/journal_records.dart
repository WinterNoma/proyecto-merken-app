import 'package:flutter_test/flutter_test.dart';
import 'package:pulsys/platform/pulsys_api.dart';

typedef SavedJournalRecord = ({RecordInput input, ManualReceipt receipt});

Future<Map<Indicator, SavedJournalRecord>> saveJournalRecords(
  JournalApi journal,
  DateTime atUtc,
) async {
  await _expectInvalidDiastolicPressure(journal, atUtc);
  final saved = <Indicator, SavedJournalRecord>{};
  for (final (index, value) in _recordValues(atUtc).indexed) {
    final indicator = value.indicator;
    final serial = (index + 1).toString().padLeft(12, '0');
    final measuredAtUtc = atUtc.add(Duration(milliseconds: 137 * (index + 1)));
    final input = RecordInput(
      key: '280ced69-d6dd-44c4-b7d9-$serial',
      value: value,
      measuredAtUtc: measuredAtUtc,
      note: indicator == Indicator.nutrition
          ? null
          : 'Nota ficticia — ${indicator.name} Ω 🧪',
    );
    final record = await _saveRecord(journal, input);
    final history = await journal.listRecords(
      RecordQuery(
        indicator: indicator,
        bodyZone: value is SymptomValue ? value.bodyZone : null,
        fromUtc: measuredAtUtc,
        toUtc: measuredAtUtc,
      ),
    );
    expect(history, hasLength(1), reason: indicator.name);
    final point = history.single;
    _expectJournalPoint(point, record);
    expect(point.effective, isTrue, reason: indicator.name);
    expect(point.supersededBy, isNull, reason: indicator.name);
    saved[indicator] = record;
  }
  expect(saved.keys, unorderedEquals(Indicator.values));
  expect(
    await journal.listRecords(
      RecordQuery(indicator: Indicator.symptom, bodyZone: BodyZone.leftHand),
    ),
    isEmpty,
  );
  return saved;
}

List<RecordValue> _recordValues(DateTime atUtc) => [
  const HeartRateValue(bpm: 73.5),
  const BloodPressureValue(systolicMmHg: 118.25, diastolicMmHg: 75.5),
  const BodyTemperatureValue(celsius: 36.625),
  const GlucoseValue(mgDl: 96.25),
  SleepValue(
    hours: 7.25,
    quality: SleepQuality.fair,
    windowStartUtc: atUtc.subtract(const Duration(hours: 8, milliseconds: 456)),
    windowEndUtc: atUtc.subtract(const Duration(milliseconds: 234)),
  ),
  const MoodValue(score: 7),
  const OxygenInBloodValue(percentage: 98.5),
  const SpaceRadiationValue(usvH: 31.125),
  const DistanceFromEarthValue(km: 395.625),
  const NutritionValue(kcal: 2183.5),
  const SymptomValue(
    bodyZone: BodyZone.rightHand,
    score: 5,
    description: 'Síntoma ficticio — 右手 👋',
  ),
];

Future<void> _expectInvalidDiastolicPressure(
  JournalApi journal,
  DateTime atUtc,
) async {
  await expectLater(
    journal.prepareRecord(
      RecordInput(
        key: '447c3841-8ed6-45c7-9be9-95c4ea64d9ae',
        value: const BloodPressureValue(systolicMmHg: 118, diastolicMmHg: 0),
        measuredAtUtc: atUtc,
      ),
    ),
    throwsA(
      isA<ApiError>()
          .having((error) => error.code, 'code', ApiErrorCodes.invalidValue)
          .having((error) => error.field, 'field', 'diastolic'),
    ),
  );
  expect(
    await journal.listRecords(RecordQuery(indicator: Indicator.bloodPressure)),
    isEmpty,
  );
}

Future<SavedJournalRecord> _saveRecord(
  JournalApi journal,
  RecordInput input,
) async {
  final prepared = await journal.prepareRecord(input);
  expect(
    prepared.requiresConfirmation,
    isFalse,
    reason: input.value.indicator.name,
  );
  expect(prepared.key, input.key);
  expect(prepared.atUtc, input.measuredAtUtc);
  expect(prepared.atUtc.isUtc, isTrue);
  expect(prepared.correctionRootId, input.replaces);
  _expectRecordContent(prepared.content, input);

  final outcome = await journal.confirmAction(prepared);
  expect(outcome, isA<ActionSaved>(), reason: input.value.indicator.name);
  final receipt = (outcome as ActionSaved).receipt;
  expect(receipt.key, input.key);
  expect(receipt.atUtc, input.measuredAtUtc);
  expect(receipt.loggedAtUtc.isUtc, isTrue);
  expect(receipt.rootId, input.replaces ?? receipt.entityId);
  expect(receipt.outboxState, PulseOutboxState.pending);
  expect(receipt.isDemo, isFalse);
  _expectRecordContent(receipt.content, input);
  return (input: input, receipt: receipt);
}

Future<SavedJournalRecord> correctJournalPressure(
  JournalApi journal,
  SavedJournalRecord original,
) async {
  final correction = await _saveRecord(
    journal,
    RecordInput(
      key: '226af70a-824f-4d7f-998c-875f61f60757',
      value: const BloodPressureValue(
        systolicMmHg: 119.75,
        diastolicMmHg: 76.125,
      ),
      measuredAtUtc: original.receipt.atUtc.add(
        const Duration(milliseconds: 21),
      ),
      note: 'Corrección ficticia — presión',
      replaces: original.receipt.entityId,
    ),
  );
  await expectPressureHistory(journal, original, correction);
  return correction;
}

Future<void> expectPressureHistory(
  JournalApi journal,
  SavedJournalRecord original,
  SavedJournalRecord correction,
) async {
  final effective = await journal.listRecords(
    RecordQuery(indicator: Indicator.bloodPressure),
  );
  expect(effective, hasLength(1));
  _expectJournalPoint(effective.single, correction);
  expect(effective.single.effective, isTrue);
  expect(effective.single.supersededBy, isNull);

  final versions = await journal.listRecords(
    RecordQuery(indicator: Indicator.bloodPressure, includeSuperseded: true),
  );
  expect(versions.map((point) => point.recordId), [
    correction.receipt.entityId,
    original.receipt.entityId,
  ]);
  _expectJournalPoint(versions.last, original);
  expect(versions.last.effective, isFalse);
  expect(versions.last.supersededBy, correction.receipt.entityId);
}

void _expectJournalPoint(RecordPoint point, SavedJournalRecord saved) {
  final (:input, :receipt) = saved;
  expect(point.recordId, receipt.entityId);
  expect(point.rootId, receipt.rootId);
  expect(point.replaces, input.replaces);
  expect(point.note, input.note);
  expect(point.source, RecordSource.form);
  expect(point.measuredAtUtc, receipt.atUtc);
  expect(point.loggedAtUtc, receipt.loggedAtUtc);
  expect(point.isDemo, isFalse);
  expect(point.futureTimestamp, isFalse);
  expectJournalValue(point.value, input.value);
}

void _expectRecordContent(ActionContent content, RecordInput input) {
  expect(content, isA<RecordContent>(), reason: input.value.indicator.name);
  final record = content as RecordContent;
  expect(record.note, input.note);
  expect(record.replaces, input.replaces);
  expectJournalValue(record.value, input.value);
}

void expectJournalValue(RecordValue? actual, RecordValue expected) {
  expect(actual?.indicator, expected.indicator);
  expect(_recordFields(actual!), _recordFields(expected));
}

Record _recordFields(RecordValue value) => switch (value) {
  HeartRateValue(:final bpm) => (bpm: bpm),
  BloodPressureValue(:final systolicMmHg, :final diastolicMmHg) => (
    systolicMmHg: systolicMmHg,
    diastolicMmHg: diastolicMmHg,
  ),
  BodyTemperatureValue(:final celsius) => (celsius: celsius),
  GlucoseValue(:final mgDl) => (mgDl: mgDl),
  SleepValue(
    :final hours,
    :final quality,
    :final windowStartUtc,
    :final windowEndUtc,
  ) =>
    (
      hours: hours,
      quality: quality,
      windowStartUtc: windowStartUtc,
      windowEndUtc: windowEndUtc,
    ),
  MoodValue(:final score) => (score: score),
  OxygenInBloodValue(:final percentage) => (percentage: percentage),
  SpaceRadiationValue(:final usvH) => (usvH: usvH),
  DistanceFromEarthValue(:final km) => (km: km),
  NutritionValue(:final kcal) => (kcal: kcal),
  SymptomValue(:final bodyZone, :final score, :final description) => (
    bodyZone: bodyZone,
    score: score,
    description: description,
  ),
};
