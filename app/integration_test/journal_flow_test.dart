import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pulsys/platform/device/app_environment.dart';
import 'package:pulsys/platform/pulsys_api.dart';
import 'package:pulsys/platform/rust_adapter.dart';

import 'support/journal_records.dart';
import 'support/journal_snapshot.dart';

const _helpMessage = 'Ayuda ficticia — vérification 🛰';
const _helpZone = BodyZone.leftLeg;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Saves, corrects and exports the journal offline', (_) async {
    await HttpOverrides.runZoned(
      _journalFlow,
      createHttpClient: (_) => throw StateError('Journal must work offline.'),
    );
  });
}

Future<void> _journalFlow() async {
  final environment = await AppEnvironment.load();
  final directory = await environment.privateDirectory.createTemp(
    'journal-flow-',
  );
  addTearDown(() => directory.delete(recursive: true));

  Future<PulsysApi> open() async {
    final api = await RustAdapter.open(
      privateDirectory: directory,
      appVersion: environment.appVersion,
    );
    addTearDown(api.close);
    return api;
  }

  final secondsSinceEpoch = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final atUtc = DateTime.fromMillisecondsSinceEpoch(
    (secondsSinceEpoch - 120) * 1000 + 123,
    isUtc: true,
  );
  final api = await open();
  expect((await api.zoneStatus()).isStoreEmpty, isTrue);
  final help = await _replaceDemoWithApprovedHelp(api, atUtc);
  final originals = await saveJournalRecords(api.journal, atUtc);
  final pressure = originals[Indicator.bloodPressure]!;
  final correction = await correctJournalPressure(api.journal, pressure);
  final exported = await api.journal.exportJson();
  await api.close();

  final reopened = await open();
  await expectPressureHistory(reopened.journal, pressure, correction);
  await _expectOnlyApprovedHelp(reopened.journal, help);
  await expectJournalOverview(reopened, originals, correction, help);
  await expectJournalExport(directory, exported, originals, correction, help);
}

Future<ManualReceipt> _replaceDemoWithApprovedHelp(
  PulsysApi api,
  DateTime atUtc,
) async {
  final journal = api.journal;
  await journal.loadScenario(DemoScenario.alarmEvent);
  final demo = (await journal.listEvents()).single;
  expect(demo.isDemo, isTrue);
  expect(demo.state, EventState.localOnly);
  final pressure = RecordQuery(indicator: Indicator.bloodPressure);
  expect(await journal.listRecords(pressure), isNotEmpty);
  final refused = await journal.prepareEvent(
    EventInput(
      key: '2646147e-35a3-473c-a57e-0fe74de4c88a',
      kind: EventKind.needHelp,
      message: 'Solicitud ficticia cancelada',
      occurredAtUtc: atUtc.subtract(const Duration(milliseconds: 1)),
    ),
  );
  final refusal = await journal.confirmAction(refused);
  expect(refusal, isA<ReviewRequired>());
  expect((await journal.listEvents()).single.eventId, demo.eventId);
  expect((await api.zoneStatus()).isDemo, isTrue);
  await journal.cancelPendingAction((refusal as ReviewRequired).action);
  expect(await journal.recoverAction(), isA<NoPendingAction>());

  final prepared = await journal.prepareEvent(
    EventInput(
      key: '4399d146-8ff7-43da-9c80-030f06c933f8',
      kind: EventKind.needHelp,
      message: _helpMessage,
      bodyZone: _helpZone,
      occurredAtUtc: atUtc,
    ),
  );
  expect(prepared.requiresConfirmation, isTrue);
  expect(prepared.demoToReplace?.astronautId, 'demo-astronaut');
  expect(prepared.demoToReplace?.generation, isNotEmpty);
  expect(prepared.target, isA<LocalPulseTarget>());
  expect(prepared.atUtc, atUtc);
  _expectHelpContent(prepared.content);
  final outcome = await journal.confirmAction(prepared, approved: true);
  expect(outcome, isA<ActionSaved>());
  final receipt = (outcome as ActionSaved).receipt;
  expect(receipt.key, prepared.key);
  expect(receipt.rootId, isNull);
  expect(receipt.atUtc, atUtc);
  expect(receipt.loggedAtUtc.isUtc, isTrue);
  expect(receipt.isDemo, isFalse);
  expect(receipt.outboxState, PulseOutboxState.pending);
  _expectHelpContent(receipt.content);
  expect(await journal.listRecords(pressure), isEmpty);
  expect((await api.zoneStatus()).isDemo, isFalse);
  await _expectOnlyApprovedHelp(journal, receipt);
  return receipt;
}

void _expectHelpContent(ActionContent content) {
  expect(content, isA<EventContent>());
  final event = content as EventContent;
  expect(event.kind, EventKind.needHelp);
  expect(event.message, _helpMessage);
  expect(event.bodyZone, _helpZone);
}

Future<void> _expectOnlyApprovedHelp(
  JournalApi journal,
  ManualReceipt receipt,
) async {
  final event = (await journal.listEvents()).single;
  expect(event.eventId, receipt.entityId);
  expect(event.occurredAtUtc, receipt.atUtc);
  expect(event.loggedAtUtc, receipt.loggedAtUtc);
  expect(event.kind, EventKind.needHelp);
  expect(event.message, _helpMessage);
  expect(event.bodyZone, _helpZone);
  expect(event.certainty, Certainty.symptom);
  expect(event.priority, EventPriority.urgent);
  expect(event.isDemo, isFalse);
  expect(event.state, EventState.pending);
}
