import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulsys/features/records/manual_form_attempt.dart';
import 'package:pulsys/features/records/record_form.dart';
import 'package:pulsys/features/records/record_format.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_journal_api.dart';

void main() {
  for (final (indicator, variant) in <(Indicator, Type)>[
    (Indicator.heartRate, HeartRateValue),
    (Indicator.bodyTemperature, BodyTemperatureValue),
    (Indicator.glucose, GlucoseValue),
    (Indicator.oxygenInBlood, OxygenInBloodValue),
    (Indicator.spaceRadiation, SpaceRadiationValue),
    (Indicator.distanceFromEarth, DistanceFromEarthValue),
    (Indicator.nutrition, NutritionValue),
  ]) {
    test('routes comma decimal into ${indicator.name} value', () {
      final form = RecordFormDraft(indicator);
      addTearDown(form.dispose);
      form.primary.text = '24,125';

      final value = form.input('fixture').value;

      expect(value.runtimeType, variant);
      expect(recordAmount(value), '24.125');
    });
  }

  test('carries both pressure components to the journal input', () {
    final form = RecordFormDraft(Indicator.bloodPressure);
    addTearDown(form.dispose);
    form.primary.text = '119,125';
    form.diastolic.text = '69,25';

    final value = form.input('fixture').value as BloodPressureValue;

    expect(value.systolicMmHg, 119.125);
    expect(value.diastolicMmHg, 69.25);
  });

  test('coalesces recovery requests while a local lookup is pending', () async {
    final journal = _DelayedRecoveryJournal();
    final form = ManualFormAttempt(journal);
    addTearDown(form.dispose);

    final recovery = form.recover();
    final retry = form.recover();
    expect(form.canLeave, isFalse);
    expect(journal.recoveryCalls, 1);
    journal.release.complete(const NoPendingAction());
    await Future.wait([recovery, retry]);

    expect(form.phase, ManualFormPhase.editing);
  });

  test(
    'keeps the approved event and replays the same receipt after loss',
    () async {
      final journal = _LostEventReplyJournal();
      final form = ManualFormAttempt(journal, keyGenerator: () => 'help-key');
      addTearDown(form.dispose);
      await form.recover();
      await form.submit(
        (key) => journal.prepareEvent(
          EventInput(key: key, kind: EventKind.needHelp, message: 'Fixture'),
        ),
      );
      expect(form.phase, ManualFormPhase.review);
      expect(await journal.listEvents(), isEmpty);

      await form.approve();
      expect(form.phase, ManualFormPhase.retrySave);
      expect(form.canLeave, isFalse);
      await form.discardReview();
      expect(journal.cancelledActions, isEmpty);
      final recorded = (await journal.listEvents()).single;

      await form.retrySave();

      expect(form.phase, ManualFormPhase.saved);
      expect(form.receipt?.entityId, recorded.eventId);
      expect(await journal.listEvents(), hasLength(1));
      expect(journal.preparedEvents, hasLength(1));
      expect(journal.confirmedActions.map((call) => call.approved), [
        false,
        true,
        true,
      ]);
      expect(journal.confirmedActions.map((call) => call.action.key).toSet(), {
        'help-key',
      });
    },
  );

  test('requires a fresh review after the local destination expires', () async {
    final journal = _ExpiredRecordJournal();
    var next = 0;
    final form = ManualFormAttempt(
      journal,
      keyGenerator: () => 'key-${++next}',
    );
    addTearDown(form.dispose);
    final prepare = _glucosePreparation(journal);
    await form.recover();

    await form.submit(prepare);
    expect(form.phase, ManualFormPhase.editing);
    expect(form.error?.code, ApiErrorCodes.actionExpired);
    await form.submit(prepare);

    expect(form.phase, ManualFormPhase.review);
    expect(form.review?.key, 'key-2');
    expect(journal.confirmedActions, isEmpty);
    await form.discardReview();
    expect(journal.cancelledActions, isEmpty);
    await form.submit(prepare);
    await form.approve();
    expect(form.receipt?.key, 'key-3');
    expect(journal.confirmedActions.single.approved, isTrue);
  });
}

Future<PreparedAction> Function(String) _glucosePreparation(
  JournalApi journal,
) =>
    (key) => journal.prepareRecord(
      RecordInput(key: key, value: const GlucoseValue(mgDl: 98.75)),
    );

final class _DelayedRecoveryJournal extends FakeJournalApi {
  final release = Completer<ManualRecovery>();

  @override
  Future<ManualRecovery> recoverAction() {
    recoveryCalls++;
    return release.future;
  }
}

final class _LostEventReplyJournal extends FakeJournalApi {
  bool _lostReply = false;

  @override
  Future<ManualOutcome> confirmAction(
    PreparedAction action, {
    bool approved = false,
  }) async {
    final outcome = await super.confirmAction(action, approved: approved);
    if (outcome is ActionSaved && !_lostReply) {
      _lostReply = true;
      throw const ApiError(
        code: ApiErrorCodes.storageError,
        message: 'Fixture',
      );
    }
    return outcome;
  }
}

final class _ExpiredRecordJournal extends FakeJournalApi {
  bool _first = true;

  @override
  Future<ManualOutcome> confirmAction(
    PreparedAction action, {
    bool approved = false,
  }) async {
    if (_first) {
      _first = false;
      throw const ApiError(
        code: ApiErrorCodes.actionExpired,
        message: 'Fixture',
      );
    }
    return super.confirmAction(action, approved: approved);
  }
}
