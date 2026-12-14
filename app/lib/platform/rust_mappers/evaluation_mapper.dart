import '../generated/api.dart' as ffi;
import '../pulsys_api.dart';
import 'catalog_mapper.dart';
import 'health_mapper.dart';
import 'rust_values.dart';

ZoneSnapshot zoneSnapshotFromRust(ffi.ZoneSnapshot snapshot) => ZoneSnapshot(
  evaluatedAtUtc: utcFromMilliseconds(snapshot.evaluatedAtMs),
  isDemo: snapshot.isDemo,
  isStoreEmpty: snapshot.isStoreEmpty,
  zones: snapshot.zones.map(_zone).toList(),
  pulse: _evaluation(snapshot.pulse),
  overview: mapOptional(snapshot.overview, healthOverviewFromRust),
);

ZoneState _zone(ffi.ZoneState value) => ZoneState(
  zoneId: bodyZoneFromRust(value.zoneId),
  status: statusFromRust(value.status),
  symptoms: value.symptoms.map(_symptom).toList(),
);

SymptomEvaluation _symptom(ffi.SymptomEvaluation value) => SymptomEvaluation(
  status: statusFromRust(value.status),
  reason: mapOptional(value.reason, reasonFromRust),
  evaluatedAtUtc: utcFromMilliseconds(value.evaluatedAtMs),
  ruleId: value.ruleId,
  ruleVersion: value.ruleVersion,
  sourceKind: sourceKindFromRust(value.sourceKind),
  sourceRef: value.sourceRef,
  inputRecordIds: value.inputRecordIds,
  inputEventIds: value.inputEventIds,
);

PulseEvaluation _evaluation(ffi.PulseEvaluation value) => PulseEvaluation(
  status: statusFromRust(value.status),
  reason: mapOptional(value.reason, reasonFromRust),
  direction: mapOptional(value.direction, directionFromRust),
  persistent: value.persistent,
  escalation: escalationFromRust(value.escalation),
  evaluatedAtUtc: utcFromMilliseconds(value.evaluatedAtMs),
  latestMeasuredAtUtc: mapOptional(
    value.latestMeasuredAtMs,
    utcFromMilliseconds,
  ),
  ruleId: value.ruleId,
  ruleVersion: value.ruleVersion,
  sourceKind: sourceKindFromRust(value.sourceKind),
  sourceRef: value.sourceRef,
  inputRecordIds: value.inputRecordIds,
  historyCount: value.historyCount,
  historyNeeded: value.historyNeeded,
  baselineBpm: mapOptional(value.baselineBpm, Bpm.tryFrom),
);
