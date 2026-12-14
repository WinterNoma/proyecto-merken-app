import 'package:flutter/foundation.dart';

import 'api_error.dart';

@immutable
final class Bpm {
  const Bpm._(this.value);

  factory Bpm(double value) {
    if (!value.isFinite || value <= 0) {
      throw ArgumentError.value(
        value,
        'value',
        'Bpm must be finite and greater than zero.',
      );
    }
    return Bpm._(value);
  }

  static const String unit = 'bpm';

  final double value;

  static Bpm? tryFrom(double value) {
    if (!value.isFinite || value <= 0) {
      return null;
    }
    return Bpm._(value);
  }

  String format() {
    final text = value.toString();
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  @override
  bool operator ==(Object other) => other is Bpm && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => '${format()} $unit';
}

enum RecordSource {
  form,
  text,
  voice,
  earth,
  garmin,
  simulatedFeed,
  simulatedFeedCorrection,
  simulationArchive;

  bool get isObservationTime =>
      this == simulatedFeed || this == simulatedFeedCorrection;
}

enum PulseOutboxState { pending, localOnly }

@immutable
final class DemoTarget {
  const DemoTarget({this.astronautId, required this.generation});

  final String? astronautId;
  final String generation;

  @override
  bool operator ==(Object other) =>
      other is DemoTarget &&
      other.astronautId == astronautId &&
      other.generation == generation;

  @override
  int get hashCode => Object.hash(astronautId, generation);
}

@immutable
sealed class PulseTarget {
  const PulseTarget();
}

final class LocalPulseTarget extends PulseTarget {
  const LocalPulseTarget({required this.storeId, this.astronautId});

  final String storeId;
  final String? astronautId;

  @override
  bool operator ==(Object other) =>
      other is LocalPulseTarget &&
      other.storeId == storeId &&
      other.astronautId == astronautId;

  @override
  int get hashCode => Object.hash(storeId, astronautId);
}

final class DemoPulseTarget extends PulseTarget {
  const DemoPulseTarget({required this.demo});

  final DemoTarget demo;

  @override
  bool operator ==(Object other) =>
      other is DemoPulseTarget && other.demo == demo;

  @override
  int get hashCode => demo.hashCode;
}

@immutable
final class PulseWarning {
  const PulseWarning({required this.code, required this.ruleId});

  static const String unusualValue = 'unusual_value';
  static const String futureTimestamp = 'future_timestamp';
  static const String oldMeasurement = 'old_measurement';

  final String code;
  final String ruleId;

  @override
  bool operator ==(Object other) =>
      other is PulseWarning && other.code == code && other.ruleId == ruleId;

  @override
  int get hashCode => Object.hash(code, ruleId);
}

@immutable
final class PulseInput {
  PulseInput({
    required this.key,
    required this.bpm,
    DateTime? measuredAtUtc,
    this.note,
    this.replaces,
  }) : measuredAtUtc = measuredAtUtc?.toUtc();

  final String key;
  final Bpm bpm;
  final DateTime? measuredAtUtc;
  final String? note;
  final String? replaces;

  @override
  bool operator ==(Object other) =>
      other is PulseInput &&
      other.key == key &&
      other.bpm == bpm &&
      other.measuredAtUtc == measuredAtUtc &&
      other.note == note &&
      other.replaces == replaces;

  @override
  int get hashCode => Object.hash(key, bpm, measuredAtUtc, note, replaces);
}

enum PulseConfirmation { notRequired, requiredReview, approved }

@immutable
final class PreparedPulse {
  PreparedPulse({
    required this.key,
    required this.bpm,
    required DateTime measuredAtUtc,
    this.note,
    this.replaces,
    required this.target,
    required List<PulseWarning> warnings,
    this.demoToReplace,
    bool approved = false,
    PulseConfirmation? confirmation,
  }) : confirmation =
           confirmation ??
           (approved
               ? PulseConfirmation.approved
               : warnings.isNotEmpty || demoToReplace != null
               ? PulseConfirmation.requiredReview
               : PulseConfirmation.notRequired),
       measuredAtUtc = measuredAtUtc.toUtc(),
       warnings = List<PulseWarning>.unmodifiable(warnings);

  final String key;
  final Bpm bpm;
  final DateTime measuredAtUtc;
  final String? note;
  final String? replaces;
  final PulseTarget target;
  final List<PulseWarning> warnings;
  final DemoTarget? demoToReplace;
  final PulseConfirmation confirmation;

  bool get approved => confirmation == PulseConfirmation.approved;

  bool get requiresConfirmation =>
      confirmation == PulseConfirmation.requiredReview;

  PreparedPulse approve() => PreparedPulse(
    key: key,
    bpm: bpm,
    measuredAtUtc: measuredAtUtc,
    note: note,
    replaces: replaces,
    target: target,
    warnings: warnings,
    demoToReplace: demoToReplace,
    approved: true,
  );
}

@immutable
sealed class SaveOutcome {
  const SaveOutcome();
}

final class NeedsConfirmation extends SaveOutcome {
  const NeedsConfirmation(this.prepared);

  final PreparedPulse prepared;
}

final class Saved extends SaveOutcome {
  const Saved(this.receipt);

  final PulseReceipt receipt;
}

@immutable
final class PulseReceipt {
  PulseReceipt({
    required this.key,
    required this.recordId,
    required this.rootId,
    this.replaces,
    required this.bpm,
    required this.source,
    required DateTime measuredAtUtc,
    required DateTime loggedAtUtc,
    required this.isDemo,
    required this.outboxState,
  }) : measuredAtUtc = measuredAtUtc.toUtc(),
       loggedAtUtc = loggedAtUtc.toUtc();

  final String key;
  final String recordId;
  final String rootId;
  final String? replaces;
  final Bpm bpm;
  final RecordSource source;
  final DateTime measuredAtUtc;
  final DateTime loggedAtUtc;
  final bool isDemo;
  final PulseOutboxState outboxState;

  String get unit => Bpm.unit;
}

@immutable
final class HistoryQuery {
  HistoryQuery({DateTime? fromUtc, DateTime? toUtc, this.limit})
    : fromUtc = fromUtc?.toUtc(),
      toUtc = toUtc?.toUtc();

  final DateTime? fromUtc;
  final DateTime? toUtc;
  final int? limit;
}

@immutable
final class PulsePoint {
  PulsePoint({
    required this.recordId,
    required this.rootId,
    this.replaces,
    this.note,
    required this.bpm,
    required this.source,
    required DateTime measuredAtUtc,
    required DateTime loggedAtUtc,
    required this.isDemo,
  }) : measuredAtUtc = measuredAtUtc.toUtc(),
       loggedAtUtc = loggedAtUtc.toUtc();

  final String recordId;
  final String rootId;
  final String? replaces;
  final String? note;
  final Bpm bpm;
  final RecordSource source;
  final DateTime measuredAtUtc;
  final DateTime loggedAtUtc;
  final bool isDemo;

  String get unit => Bpm.unit;
}

sealed class PulseRecovery {
  const PulseRecovery();
}

final class NoPendingPulse extends PulseRecovery {
  const NoPendingPulse();
}

final class RecoveredPulse extends PulseRecovery {
  const RecoveredPulse(this.prepared);

  final PreparedPulse prepared;
}

final class RecoveredReceipt extends PulseRecovery {
  const RecoveredReceipt(this.receipt) : fromCache = false;
  const RecoveredReceipt.cached(this.receipt) : fromCache = true;

  final PulseReceipt receipt;
  final bool fromCache;
}

final class PulseRecoveryBlocked extends PulseRecovery {
  const PulseRecoveryBlocked(this.error) : rejected = false;
  const PulseRecoveryBlocked.rejected(this.error) : rejected = true;

  final bool rejected;

  final ApiError error;
}
