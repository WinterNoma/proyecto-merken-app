import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import 'journal_records.dart';

Future<void> expectJournalOverview(
  PulsysApi api,
  Map<Indicator, SavedJournalRecord> originals,
  SavedJournalRecord correction,
  ManualReceipt help,
) async {
  final snapshot = await api.zoneStatus();
  expect(snapshot.isStoreEmpty, isFalse);
  expect(snapshot.isDemo, isFalse);
  expect(snapshot.evaluatedAtUtc.isUtc, isTrue);
  expect(snapshot.overview, isNotNull);
  final overview = snapshot.overview!;
  expect(overview.evaluatedAtUtc, snapshot.evaluatedAtUtc);
  expect(overview.isDemo, isFalse);
  expect(overview.profile.isDemo, isFalse);
  expect(overview.profile.identity, isNull);
  expect(overview.canLoadDemo, isFalse);
  expect(overview.lastPushAtUtc, isNull);

  final pressure = overview.evaluationFor(Indicator.bloodPressure);
  expect(pressure?.evaluatedRecordId, correction.receipt.entityId);
  expect(pressure?.latestMeasuredAtUtc, correction.receipt.atUtc);
  expectJournalValue(pressure?.latestValue, correction.input.value);

  final radiation = originals[Indicator.spaceRadiation]!;
  final context = overview.contextFor(Indicator.spaceRadiation);
  expect(context?.inputRecordIds, [radiation.receipt.entityId]);
  expect(context?.latestMeasuredAtUtc, radiation.receipt.atUtc);
  expectJournalValue(context?.latestValue, radiation.input.value);

  final symptom = originals[Indicator.symptom]!;
  final zone = (symptom.input.value as SymptomValue).bodyZone;
  final zoneEvaluation = snapshot.zones
      .singleWhere((state) => state.zoneId == zone)
      .symptoms
      .single;
  expect(zoneEvaluation.inputRecordIds, [symptom.receipt.entityId]);
  final symptomEvaluation = overview.symptoms.single;
  expect(
    symptomEvaluation.cause,
    isA<SymptomCause>().having((cause) => cause.bodyZone, 'body zone', zone),
  );
  expect(symptomEvaluation.inputRecordIds, zoneEvaluation.inputRecordIds);
  expectJournalValue(symptomEvaluation.latestValue, symptom.input.value);

  final alert = overview.alerts.single;
  expect(
    alert.cause,
    isA<EventCause>().having((cause) => cause.kind, 'kind', EventKind.needHelp),
  );
  expect(alert.inputEventIds, [help.entityId]);
  expect(alert.eventOccurredAtUtc, help.atUtc);
}

Future<void> expectJournalExport(
  Directory directory,
  ExportReceipt receipt,
  Map<Indicator, SavedJournalRecord> originals,
  SavedJournalRecord correction,
  ManualReceipt help,
) async {
  final exported = File(receipt.path);
  final file = File(await exported.resolveSymbolicLinks());
  final privatePath = await directory.resolveSymbolicLinks();
  expect(file.parent.path, '$privatePath${Platform.pathSeparator}exports');
  expect(file.path, endsWith('.json'));
  expect(await file.length(), receipt.bytes);

  final document =
      jsonDecode(await file.readAsString()) as Map<String, Object?>;
  expect(document['format_version'], 1);
  expect(
    DateTime.parse(document['exported_at'] as String),
    receipt.generatedAtUtc,
  );
  expect(document['telemetry'], isNull);
  expect(receipt.telemetry, 0);
  final scope = document['scope'] as Map<String, Object?>;
  expect(scope['include_telemetry'], isFalse);

  final records = (document['records'] as List<Object?>)
      .cast<Map<String, Object?>>();
  final saved = [...originals.values, correction];
  expect(receipt.records, saved.length);
  expect(records, hasLength(receipt.records));
  for (final record in saved) {
    final entry = records.singleWhere(
      (row) => row['record_id'] == record.receipt.entityId,
    );
    expect(entry['root_id'], record.receipt.rootId);
    expect(entry['replaces'], record.input.replaces);
    expect(entry['note'], record.input.note);
    expect(entry['is_demo'], isFalse);
    expect(
      DateTime.parse(entry['measured_at'] as String),
      record.receipt.atUtc,
    );
  }

  final events = (document['events'] as List<Object?>)
      .cast<Map<String, Object?>>();
  expect(receipt.events, 1);
  expect(events, hasLength(receipt.events));
  final event = events.single;
  expect(event['event_id'], help.entityId);
  expect(event['message'], (help.content as EventContent).message);
  expect(event['is_demo'], isFalse);
  expect(DateTime.parse(event['occurred_at'] as String), help.atUtc);
}
