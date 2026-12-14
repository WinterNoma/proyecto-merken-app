import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pulsys/platform/device/app_environment.dart';
import 'package:pulsys/platform/pulsys_api.dart';
import 'package:pulsys/platform/rust_adapter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Shows offline telemetry and imports only the reviewed simulation',
    (_) async {
      await HttpOverrides.runZoned(
        _crewFlow,
        createHttpClient: (_) =>
            throw StateError('Simulations must be offline.'),
      );
    },
  );
}

Future<void> _crewFlow() async {
  final environment = await AppEnvironment.load();
  final directory = await environment.privateDirectory.createTemp('crew-flow-');
  addTearDown(() => directory.delete(recursive: true));

  Future<PulsysApi> open() async {
    final api = await RustAdapter.open(
      privateDirectory: directory,
      appVersion: environment.appVersion,
    );
    addTearDown(api.close);
    return api;
  }

  final first = await open();
  expect(await first.crew.cachedSnapshot(), isNull);
  final snapshot = await first.crew.refreshSnapshot();
  expect(snapshot.members, hasLength(3));
  expect(snapshot.origin, CrewOrigin.simulatedFeed);
  final member = snapshot.members.singleWhere((m) => m.key.memberId == 11);
  await _checkReadings(first.crew, member, snapshot);
  final preview = await first.crew.prepareImport(FeedImport(member.key));
  expect(preview.accepted, 6);
  expect(preview.excluded, 4);
  expect(preview.replacesDemo, isFalse);
  expect(await first.effectivePulseHistory(), isEmpty);
  expect((await first.crew.confirmImport(preview)).imported, preview.accepted);
  final pulse = (await first.effectivePulseHistory()).single;
  expect(pulse.source, RecordSource.simulatedFeed);
  expect(pulse.measuredAtUtc, snapshot.receivedAtUtc);
  expect(pulse.isDemo, isTrue);
  await first.close();

  final api = await open();
  expect((await api.crew.cachedSnapshot())?.snapshotId, snapshot.snapshotId);
  expect((await api.crew.lastImport())?.origin, CrewOrigin.simulatedFeed);
  await expectLater(
    api.crew.confirmImport(preview),
    throwsA(
      isA<ApiError>().having(
        (e) => e.code,
        'code',
        ApiErrorCodes.actionExpired,
      ),
    ),
  );
  expect((await api.effectivePulseHistory()).single.recordId, pulse.recordId);
  await _correctDemoPulse(api, pulse);
  await _correctDemoGlucose(api.journal);
  await _replaceWithArchive(api);
  expect(await api.recoverPulse(), isA<NoPendingPulse>());
  await _verifyExport(api.journal, snapshot);
  await api.journal.clearDemo();
  expect(await api.crew.lastImport(), isNull);
  expect(await api.effectivePulseHistory(), isEmpty);
  expect((await api.crew.verifyChain(member.key)).checked, 10);
}

Future<void> _correctDemoPulse(PulsysApi api, PulsePoint original) async {
  final action = await api.preparePulse(
    PulseInput(
      key: '21c18cd8-cc04-40e9-b0a6-b2e9e1e9bdd7',
      bpm: Bpm(75),
      measuredAtUtc: original.measuredAtUtc,
      replaces: original.recordId,
    ),
  );
  final result = await api.confirmPulse(
    action.requiresConfirmation ? action.approve() : action,
  );
  final receipt = (result as Saved).receipt;
  expect(receipt.isDemo, isTrue);
  expect(receipt.source, RecordSource.simulatedFeedCorrection);
  final corrected = (await api.effectivePulseHistory()).single;
  expect(corrected.source, receipt.source);
  expect(corrected.measuredAtUtc, original.measuredAtUtc);
  final recovered = await api.recoverPulse() as RecoveredReceipt;
  expect(recovered.receipt.key, receipt.key);
}

Future<void> _correctDemoGlucose(JournalApi journal) async {
  final query = RecordQuery(indicator: Indicator.glucose);
  final original = (await journal.listRecords(query)).single;
  final prepared = await journal.prepareRecord(
    RecordInput(
      key: '6ae04ca6-3d13-43ae-a45d-0b87102f2c20',
      value: const GlucoseValue(mgDl: 94),
      measuredAtUtc: original.measuredAtUtc,
      replaces: original.recordId,
    ),
  );
  final correction = await journal.confirmAction(prepared, approved: true);
  final receipt = (correction as ActionSaved).receipt;
  final current = (await journal.listRecords(query)).single;
  expect(receipt.source, RecordSource.simulatedFeedCorrection);
  expect(current.source, receipt.source);
  expect(current.measuredAtUtc, original.measuredAtUtc);
  final changedTime = await journal.prepareRecord(
    RecordInput(
      key: '99752c5e-8629-4a4f-a327-0a7ac38c2d71',
      value: current.value,
      measuredAtUtc: current.measuredAtUtc.subtract(const Duration(minutes: 2)),
      replaces: current.recordId,
    ),
  );
  final changed = await journal.confirmAction(changedTime, approved: true);
  expect((changed as ActionSaved).receipt.source, RecordSource.form);
  expect((await journal.listRecords(query)).single.source, RecordSource.form);
}

Future<void> _checkReadings(
  CrewApi crew,
  CrewMember member,
  GroundSnapshot snapshot,
) async {
  expect(member.linked, isTrue);
  expect(member.assessment, ContextAction.notAssessed);
  expect(member.excluded, 2);
  final points = await crew.listTelemetry(TelemetryQuery(member: member.key));
  expect(
    points.map((point) => point.reading.metric),
    unorderedEquals(TelemetryMetric.values),
  );
  for (final point in points) {
    expect(point.observedAtUtc, snapshot.receivedAtUtc);
    expect(point.batchId, snapshot.snapshotId);
    expect(point.rowHash, hasLength(64));
  }
  final readings = points.map((r) => r.reading);
  expect(readings.whereType<PressureReading>().single.diastolicMmHg, 78);
  expect(readings.whereType<MoodReading>().single.label, 'Calm');
  final selected = await crew.listTelemetry(
    TelemetryQuery(
      member: member.key,
      metric: TelemetryMetric.bodyTemperature,
      fromUtc: snapshot.receivedAtUtc,
      toUtc: snapshot.receivedAtUtc,
      limit: 1,
    ),
  );
  final temp = selected.single.reading as ScalarReading;
  expect(temp.unit, '°C');
  expect(temp.value, 36.7);
  final check = await crew.verifyChain(member.key);
  expect(check.ok, isTrue);
  expect(check.seriesChecked, points.length);
  expect(check.throughReadingId, points.first.readingId);
}

Future<void> _replaceWithArchive(PulsysApi api) async {
  final member = (await api.crew.listAstronauts()).first;
  expect(member.origin, CrewOrigin.simulationArchive);
  final preview = await api.crew.prepareImport(
    ArchiveImport(member.astronautId),
  );
  expect(preview.name, member.name);
  expect(preview.replacesDemo, isTrue);
  expect(await api.crew.lastImport(preview: preview), isNull);
  await api.crew.confirmImport(preview);
  final recovered = await api.crew.lastImport(preview: preview);
  expect(recovered?.imported, 5);
  expect(recovered?.origin, CrewOrigin.simulationArchive);
  expect(recovered?.name, member.name);
  final profile = (await api.zoneStatus()).overview?.profile;
  expect(profile?.identity?.astronautId, member.astronautId);
  expect(profile?.isDemo, isTrue);
  final pulses = await api.effectivePulseHistory();
  expect(pulses, hasLength(3));
  expect(pulses.first.measuredAtUtc, preview.toUtc);
  expect(
    pulses.map((p) => p.source),
    everyElement(RecordSource.simulationArchive),
  );
}

Future<void> _verifyExport(JournalApi journal, GroundSnapshot snapshot) async {
  final report = await journal.exportJson(includeTelemetry: true);
  final data = jsonDecode(
    await File(report.path).readAsString(),
  ) as Map<String, Object?>;
  final telemetry = data['telemetry']! as Map<String, Object?>;
  final rows = (telemetry['readings']! as List<Object?>)
      .cast<Map<String, Object?>>();
  expect(rows, hasLength(snapshot.stored));
  expect(rows.map((r) => r['source']), everyElement('simulated_fixture'));
  final check = telemetry['verification']! as Map<String, Object?>;
  expect(check['ok'], isTrue);
  expect(check['checked'], rows.length);
  expect(data['sync_state'], isEmpty);
  final records = (data['records']! as List<Object?>)
      .cast<Map<String, Object?>>();
  expect(records, hasLength(5));
  expect(records.map((r) => r['source']), everyElement('simulation_archive'));
}
