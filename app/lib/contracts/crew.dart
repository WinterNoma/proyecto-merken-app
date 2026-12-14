import 'package:flutter/foundation.dart';

abstract interface class CrewApi {
  Future<GroundSnapshot?> cachedSnapshot();
  Future<GroundSnapshot> refreshSnapshot({String? previousSnapshotId});
  Future<List<ArchiveMember>> listAstronauts();
  Future<List<TelemetryPoint>> listTelemetry(TelemetryQuery query);
  Future<TelemetryCheck> verifyChain(CrewKey member);
  Future<ImportPreview> prepareImport(ImportTarget target);
  Future<ImportReceipt> confirmImport(ImportPreview preview);
  Future<ImportReceipt?> lastImport({ImportPreview? preview});
}

enum CrewOrigin { simulatedFeed, simulationArchive }

enum ContextAction { notAssessed, reviewMedical, immediateProtocol }

enum TelemetryMetric {
  heartRate,
  oxygenInBlood,
  bloodPressure,
  glucose,
  bodyTemperature,
  sleep,
  mood,
  hrv,
  bodyBattery,
  distanceFromEarth,
}

@immutable
final class CrewKey {
  const CrewKey({required this.snapshotId, required this.memberId});
  final String snapshotId;
  final int memberId;
}

@immutable
final class GroundSnapshot {
  GroundSnapshot({
    required this.snapshotId,
    required DateTime receivedAtUtc,
    required List<CrewMember> members,
    required this.stored,
    required this.skipped,
  }) : receivedAtUtc = receivedAtUtc.toUtc(),
       members = List.unmodifiable(members);

  final String snapshotId;
  final DateTime receivedAtUtc;
  final List<CrewMember> members;
  final int stored;
  final int skipped;
  CrewOrigin get origin => CrewOrigin.simulatedFeed;
}

@immutable
final class CrewMember {
  CrewMember({
    required this.key,
    required this.name,
    required this.linked,
    this.assessment,
    required List<TelemetryReading> readings,
    required this.excluded,
  }) : readings = List.unmodifiable(readings);

  final CrewKey key;
  final String name;
  final bool linked;
  final ContextAction? assessment;
  final List<TelemetryReading> readings;
  final int excluded;
}

@immutable
final class ArchiveMember {
  const ArchiveMember({required this.astronautId, required this.name});
  final String astronautId;
  final String name;
  CrewOrigin get origin => CrewOrigin.simulationArchive;
}

@immutable
sealed class TelemetryReading {
  const TelemetryReading(this.metric);
  final TelemetryMetric metric;
}

final class ScalarReading extends TelemetryReading {
  const ScalarReading({
    required TelemetryMetric metric,
    required this.value,
    required this.unit,
  }) : super(metric);
  final double value;
  final String unit;
}

final class PressureReading extends TelemetryReading {
  const PressureReading({
    required this.systolicMmHg,
    required this.diastolicMmHg,
  }) : super(TelemetryMetric.bloodPressure);
  final double systolicMmHg;
  final double diastolicMmHg;
}

final class MoodReading extends TelemetryReading {
  const MoodReading({required this.label}) : super(TelemetryMetric.mood);
  final String label;
}

@immutable
final class TelemetryPoint {
  TelemetryPoint({
    required this.member,
    required this.readingId,
    required this.reading,
    required DateTime observedAtUtc,
    required this.batchId,
    required this.previousHash,
    required this.rowHash,
  }) : observedAtUtc = observedAtUtc.toUtc();

  final CrewKey member;
  final int readingId;
  final TelemetryReading reading;
  final DateTime observedAtUtc;
  final String batchId;
  final String previousHash;
  final String rowHash;
}

@immutable
final class TelemetryQuery {
  TelemetryQuery({
    required this.member,
    this.metric,
    DateTime? fromUtc,
    DateTime? toUtc,
    this.limit = 100,
  }) : fromUtc = fromUtc?.toUtc(),
       toUtc = toUtc?.toUtc();

  final CrewKey member;
  final TelemetryMetric? metric;
  final DateTime? fromUtc;
  final DateTime? toUtc;
  final int limit;
}

@immutable
final class TelemetryCheck {
  const TelemetryCheck({
    required this.member,
    required this.ok,
    required this.checked,
    required this.seriesChecked,
    this.throughReadingId,
    this.firstBadReadingId,
    this.problem,
  });
  final CrewKey member;
  final bool ok;
  final int checked;
  final int seriesChecked;
  final int? throughReadingId;
  final int? firstBadReadingId;
  final String? problem;
}

@immutable
sealed class ImportTarget {
  const ImportTarget();
}

final class FeedImport extends ImportTarget {
  const FeedImport(this.member);
  final CrewKey member;
}

final class ArchiveImport extends ImportTarget {
  const ArchiveImport(this.astronautId);
  final String astronautId;
}

@immutable
final class ImportPreview {
  ImportPreview({
    required this.target,
    required this.name,
    required this.accepted,
    required this.excluded,
    required this.replacesDemo,
    required DateTime fromUtc,
    required DateTime toUtc,
  }) : fromUtc = fromUtc.toUtc(),
       toUtc = toUtc.toUtc();

  final ImportTarget target;
  final String name;
  final int accepted;
  final int excluded;
  final bool replacesDemo;
  final DateTime fromUtc;
  final DateTime toUtc;
}

@immutable
final class ImportReceipt {
  const ImportReceipt({
    required this.origin,
    required this.name,
    required this.imported,
    required this.excluded,
  });
  final CrewOrigin origin;
  final String name;
  final int imported;
  final int excluded;
}
