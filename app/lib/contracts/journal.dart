import 'package:flutter/foundation.dart';

import 'api_error.dart';
import 'catalog.dart';
import 'pulse_types.dart';
import 'record_types.dart';

abstract interface class JournalApi {
  Future<PreparedAction> prepareRecord(RecordInput input);
  Future<PreparedAction> prepareEvent(EventInput input);
  Future<ManualOutcome> confirmAction(
    PreparedAction action, {
    bool approved = false,
  });
  Future<void> cancelPendingAction(PreparedAction action);
  Future<ManualRecovery> recoverAction();
  Future<List<RecordPoint>> listRecords(RecordQuery query);
  Future<List<EventPoint>> listEvents({int limit = 100});
  Future<void> loadScenario(DemoScenario scenario);
  Future<void> clearDemo();
  Future<ExportReceipt> exportJson({bool includeTelemetry = false});
  Future<ExportCopyResult> saveExportCopy(ExportReceipt receipt);
}

enum ExportCopyResult { saved, cancelled }

@immutable
final class EventInput {
  EventInput({
    required this.key,
    required this.kind,
    this.message,
    this.bodyZone,
    DateTime? occurredAtUtc,
  }) : occurredAtUtc = occurredAtUtc?.toUtc();

  final String key;
  final EventKind kind;
  final String? message;
  final BodyZone? bodyZone;
  final DateTime? occurredAtUtc;
}

@immutable
final class EventPoint {
  EventPoint({
    required this.eventId,
    required this.kind,
    required this.certainty,
    required this.priority,
    this.message,
    this.bodyZone,
    required DateTime occurredAtUtc,
    required DateTime loggedAtUtc,
    required this.isDemo,
    required this.state,
  }) : occurredAtUtc = occurredAtUtc.toUtc(),
       loggedAtUtc = loggedAtUtc.toUtc();

  final String eventId;
  final EventKind kind;
  final Certainty certainty;
  final EventPriority priority;
  final String? message;
  final BodyZone? bodyZone;
  final DateTime occurredAtUtc;
  final DateTime loggedAtUtc;
  final bool isDemo;
  final EventState state;
}

@immutable
sealed class ActionContent {
  const ActionContent();
}

@immutable
final class RecordContent extends ActionContent {
  const RecordContent({required this.value, this.note, this.replaces});

  final RecordValue value;
  final String? note;
  final String? replaces;
}

@immutable
final class EventContent extends ActionContent {
  const EventContent({required this.kind, this.message, this.bodyZone});

  final EventKind kind;
  final String? message;
  final BodyZone? bodyZone;
}

@immutable
final class PreparedAction {
  PreparedAction({
    required this.key,
    required DateTime atUtc,
    required this.content,
    required this.target,
    this.correctionRootId,
    this.demoToReplace,
    required List<PulseWarning> warnings,
    required this.confirmation,
  }) : atUtc = atUtc.toUtc(),
       warnings = List<PulseWarning>.unmodifiable(warnings);

  final String key;
  final DateTime atUtc;
  final ActionContent content;
  final PulseTarget target;
  final String? correctionRootId;
  final DemoTarget? demoToReplace;
  final List<PulseWarning> warnings;
  final PulseConfirmation confirmation;

  bool get requiresConfirmation =>
      confirmation == PulseConfirmation.requiredReview;
}

@immutable
final class ManualReceipt {
  ManualReceipt({
    required this.key,
    required this.entityId,
    this.rootId,
    this.source,
    required this.content,
    required DateTime atUtc,
    required DateTime loggedAtUtc,
    required this.isDemo,
    required this.outboxState,
  }) : atUtc = atUtc.toUtc(),
       loggedAtUtc = loggedAtUtc.toUtc();

  final String key;
  final String entityId;
  final String? rootId;
  final RecordSource? source;
  final ActionContent content;
  final DateTime atUtc;
  final DateTime loggedAtUtc;
  final bool isDemo;
  final PulseOutboxState outboxState;
}

@immutable
sealed class ManualOutcome {
  const ManualOutcome();
}

final class ReviewRequired extends ManualOutcome {
  const ReviewRequired(this.action);
  final PreparedAction action;
}

final class ActionSaved extends ManualOutcome {
  const ActionSaved(this.receipt);
  final ManualReceipt receipt;
}

@immutable
sealed class ManualRecovery {
  const ManualRecovery();
}

final class NoPendingAction extends ManualRecovery {
  const NoPendingAction();
}

final class RecoveredReview extends ManualRecovery {
  const RecoveredReview(this.action);
  final PreparedAction action;
}

final class RecoveredAction extends ManualRecovery {
  const RecoveredAction(this.receipt);
  final ManualReceipt receipt;
}

final class RecoveryBlocked extends ManualRecovery {
  const RecoveryBlocked(this.error) : rejected = false;
  const RecoveryBlocked.rejected(this.error) : rejected = true;

  final bool rejected;
  final ApiError error;
}

@immutable
final class ExportReceipt {
  ExportReceipt({
    required this.path,
    required DateTime generatedAtUtc,
    required this.bytes,
    required this.records,
    required this.events,
    required this.evaluations,
    required this.telemetry,
  }) : generatedAtUtc = generatedAtUtc.toUtc();

  final String path;
  final DateTime generatedAtUtc;
  final int bytes;
  final int records;
  final int events;
  final int evaluations;
  final int telemetry;
}
