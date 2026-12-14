import 'package:flutter_test/flutter_test.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import 'fake_journal_api.dart';
import 'fake_pulsys_api.dart';

void main() {
  test('a correction supersedes all prior versions before filtering', () async {
    final early = DateTime.utc(2026, 11, 18, 9);
    final late = DateTime.utc(2026, 11, 18, 10);
    final journal = FakeJournalApi(clock: () => late);

    Future<ManualReceipt> save(
      String key,
      DateTime atUtc, {
      String? replaces,
    }) async {
      final action = await journal.prepareRecord(
        RecordInput(
          key: key,
          value: const SymptomValue(bodyZone: BodyZone.leftArm, score: 2),
          measuredAtUtc: atUtc,
          note: key,
          replaces: replaces,
        ),
      );
      final outcome = await journal.confirmAction(action) as ActionSaved;
      return outcome.receipt;
    }

    final original = await save('original', early);
    final first = await save('first', early, replaces: original.entityId);
    final last = await save('last', late, replaces: original.entityId);
    expect(last.rootId, original.entityId);
    expect(last.loggedAtUtc, late);

    final query = RecordQuery(
      indicator: Indicator.symptom,
      bodyZone: BodyZone.leftArm,
      toUtc: early,
    );
    expect(await journal.listRecords(query), isEmpty);
    final older = await journal.listRecords(
      RecordQuery(
        indicator: Indicator.symptom,
        bodyZone: BodyZone.leftArm,
        fromUtc: early,
        toUtc: early,
        limit: 1,
        includeSuperseded: true,
      ),
    );
    expect(older.single.recordId, first.entityId);
    expect(older.single.supersededBy, last.entityId);
    expect(older.single.note, 'first');
    expect(journal.recordQueries.first, same(query));

    final effective = await journal.listRecords(
      RecordQuery(indicator: Indicator.symptom),
    );
    expect(effective.single.recordId, last.entityId);
    expect(effective.single.replaces, original.entityId);
    expect(effective.single.note, 'last');
  });

  const eventPriorities = {
    EventKind.needHelp: EventPriority.urgent,
    EventKind.feelingReport: EventPriority.normal,
  };
  for (final entry in eventPriorities.entries) {
    test(
      '${entry.key.name} requires explicit approval before it is readable',
      () async {
        final now = DateTime.utc(2026, 11, 18, 13);
        final api = FakePulsysApi(clock: () => now);
        final journal = api.journal as FakeJournalApi;
        final draft = EventInput(
          key: 'event',
          kind: entry.key,
          message: 'Fixture message',
          bodyZone: BodyZone.head,
        );
        final action = await journal.prepareEvent(draft);
        expect(action.atUtc, now);
        expect(action.requiresConfirmation, isTrue);
        expect(await journal.confirmAction(action), isA<ReviewRequired>());
        expect(await journal.listEvents(), isEmpty);
        expect(await journal.recoverAction(), isA<RecoveredReview>());

        final saved =
            await journal.confirmAction(action, approved: true) as ActionSaved;
        expect(saved.receipt.rootId, isNull);
        expect(saved.receipt.loggedAtUtc, now);
        final events = await journal.listEvents(limit: 1);
        expect(events.single.eventId, saved.receipt.entityId);
        expect(events.single.kind, draft.kind);
        expect(events.single.priority, entry.value);
        expect(events.single.message, draft.message);
        expect(events.single.bodyZone, draft.bodyZone);
        expect(events.single.state, EventState.pending);
        expect(await journal.recoverAction(), isA<NoPendingAction>());
        expect(journal.preparedEvents.single, same(draft));
        expect(journal.confirmedActions.map((call) => call.approved), [
          false,
          true,
        ]);
        expect(journal.eventLimits, [100, 1]);
      },
    );
  }

  test(
    'a DEMO pulse correction keeps the destination, root and note',
    () async {
      final now = DateTime.utc(2026, 11, 18, 12);
      const demo = DemoTarget(generation: 'fixture', astronautId: 'crew');
      final api = FakePulsysApi(
        demoTarget: demo,
        initialHistory: [
          PulsePoint(
            recordId: 'rec-1',
            rootId: 'rec-1',
            bpm: Bpm(72),
            source: RecordSource.form,
            measuredAtUtc: now,
            loggedAtUtc: now,
            isDemo: true,
          ),
        ],
      );
      final action = await api.preparePulse(
        PulseInput(
          key: 'correction',
          bpm: Bpm(73),
          replaces: 'rec-1',
          note: 'Fixture correction',
        ),
      );
      expect(action.target, const DemoPulseTarget(demo: demo));
      expect(action.requiresConfirmation, isFalse);
      expect(action.demoToReplace, isNull);
      final outcome = await api.confirmPulse(action) as Saved;
      expect(outcome.receipt.outboxState, PulseOutboxState.localOnly);
      expect(api.historySnapshot, hasLength(2));
      final point = (await api.effectivePulseHistory()).single;
      expect(point.rootId, 'rec-1');
      expect(point.note, 'Fixture correction');
      expect(point.isDemo, isTrue);
      expect((await api.zoneStatus()).isDemo, isTrue);
    },
  );
}
