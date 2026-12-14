import '../generated/api/crew.dart' as wire;
import '../pulsys_api.dart';

DateTime _utc(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

wire.CrewKey crewKeyToRust(CrewKey member) =>
    wire.CrewKey(snapshotId: member.snapshotId, memberId: member.memberId);

wire.TelemetryMetric _metricToRust(TelemetryMetric metric) => switch (metric) {
  TelemetryMetric.heartRate => wire.TelemetryMetric.heartRate,
  TelemetryMetric.oxygenInBlood => wire.TelemetryMetric.oxygenInBlood,
  TelemetryMetric.bloodPressure => wire.TelemetryMetric.bloodPressure,
  TelemetryMetric.glucose => wire.TelemetryMetric.glucose,
  TelemetryMetric.bodyTemperature => wire.TelemetryMetric.bodyTemperature,
  TelemetryMetric.sleep => wire.TelemetryMetric.sleep,
  TelemetryMetric.mood => wire.TelemetryMetric.mood,
  TelemetryMetric.hrv => wire.TelemetryMetric.hrv,
  TelemetryMetric.bodyBattery => wire.TelemetryMetric.bodyBattery,
  TelemetryMetric.distanceFromEarth => wire.TelemetryMetric.distanceFromEarth,
};

TelemetryMetric _metric(wire.TelemetryMetric metric) => switch (metric) {
  wire.TelemetryMetric.heartRate => TelemetryMetric.heartRate,
  wire.TelemetryMetric.oxygenInBlood => TelemetryMetric.oxygenInBlood,
  wire.TelemetryMetric.bloodPressure => TelemetryMetric.bloodPressure,
  wire.TelemetryMetric.glucose => TelemetryMetric.glucose,
  wire.TelemetryMetric.bodyTemperature => TelemetryMetric.bodyTemperature,
  wire.TelemetryMetric.sleep => TelemetryMetric.sleep,
  wire.TelemetryMetric.mood => TelemetryMetric.mood,
  wire.TelemetryMetric.hrv => TelemetryMetric.hrv,
  wire.TelemetryMetric.bodyBattery => TelemetryMetric.bodyBattery,
  wire.TelemetryMetric.distanceFromEarth => TelemetryMetric.distanceFromEarth,
};

TelemetryReading _reading(wire.TelemetryReading reading) => switch (reading) {
  wire.TelemetryReading_Scalar(:final metric, :final value, :final unit) =>
    ScalarReading(metric: _metric(metric), value: value, unit: unit),
  wire.TelemetryReading_Pressure(:final systolicMmHg, :final diastolicMmHg) =>
    PressureReading(systolicMmHg: systolicMmHg, diastolicMmHg: diastolicMmHg),
  wire.TelemetryReading_Mood(:final label) => MoodReading(label: label),
};

CrewMember _member(String snapshotId, wire.CrewMember member) => CrewMember(
  key: CrewKey(snapshotId: snapshotId, memberId: member.memberId),
  name: member.name,
  linked: member.linked,
  assessment: switch (member.assessment) {
    null => null,
    wire.ContextAction.notAssessed => ContextAction.notAssessed,
    wire.ContextAction.reviewMedical => ContextAction.reviewMedical,
    wire.ContextAction.immediateProtocol => ContextAction.immediateProtocol,
  },
  readings: member.readings.map(_reading).toList(),
  excluded: member.excluded,
);

GroundSnapshot snapshotFromRust(wire.GroundSnapshot source) => GroundSnapshot(
  snapshotId: source.snapshotId,
  receivedAtUtc: _utc(source.receivedAtMs),
  members: source.members.map((m) => _member(source.snapshotId, m)).toList(),
  stored: source.stored,
  skipped: source.skipped,
);

wire.TelemetryQuery telemetryQueryToRust(TelemetryQuery query) {
  if (query.limit < 1 || query.limit > 1000) {
    throw const ApiError(
      code: ApiErrorCodes.invalidValue,
      field: 'limit',
      message: 'Telemetry limit must be between 1 and 1000.',
    );
  }
  final metric = query.metric;
  return wire.TelemetryQuery(
    member: crewKeyToRust(query.member),
    metric: metric == null ? null : _metricToRust(metric),
    fromMs: query.fromUtc?.millisecondsSinceEpoch,
    toMs: query.toUtc?.millisecondsSinceEpoch,
    limit: query.limit,
  );
}

TelemetryPoint pointFromRust(CrewKey member, wire.TelemetryPoint point) =>
    TelemetryPoint(
      member: member,
      readingId: point.readingId,
      reading: _reading(point.reading),
      observedAtUtc: _utc(point.observedAtMs),
      batchId: point.batchId,
      previousHash: point.previousHash,
      rowHash: point.rowHash,
    );

TelemetryCheck checkFromRust(CrewKey member, wire.TelemetryCheck check) =>
    TelemetryCheck(
      member: member,
      ok: check.ok,
      checked: check.checked,
      seriesChecked: check.seriesChecked,
      throughReadingId: check.throughReadingId,
      firstBadReadingId: check.firstBadReadingId,
      problem: check.problem,
    );

wire.ImportTarget targetToRust(ImportTarget target) => switch (target) {
  FeedImport(:final member) => wire.ImportTarget.feed(
    member: crewKeyToRust(member),
  ),
  ArchiveImport(:final astronautId) => wire.ImportTarget.archive(
    astronautId: astronautId,
  ),
};

ImportPreview previewFromRust(ImportTarget target, wire.ImportPreview source) =>
    ImportPreview(
      target: target,
      name: source.name,
      accepted: source.accepted,
      excluded: source.excluded,
      replacesDemo: source.replacesDemo,
      fromUtc: _utc(source.fromMs),
      toUtc: _utc(source.toMs),
    );
