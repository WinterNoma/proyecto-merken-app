import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';
import '../overview/status_summary.dart';
import '../pulse/pulse_format.dart';
import '../records/record_format.dart';
import 'recommendation_reason.dart';

class SnapshotEvidence extends StatelessWidget {
  const SnapshotEvidence({
    super.key,
    required this.snapshot,
    required this.reason,
    required this.usedPoint,
  });

  final ZoneSnapshot snapshot;
  final RecommendationReason reason;
  final PulsePoint? usedPoint;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final primary = reason;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s3,
      children: [
        PulsysSurface(
          key: const ValueKey('recommendation-sources'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: PulsysSpacing.s2,
            children: [
              Text(l10n.navSources, style: PulsysTypography.componentHeading),
              ..._sources(l10n),
            ],
          ),
        ),
        PulsysSurface(
          key: const ValueKey('recommendation-measurements'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: PulsysSpacing.s2,
            children: [
              Text(
                l10n.navMeasurements,
                style: PulsysTypography.componentHeading,
              ),
              if (primary case PulseRecommendationReason(:final evaluation))
                _PulseEvidence(evaluation: evaluation, point: usedPoint),
              if (primary case ZoneRecommendationReason(:final zone))
                _ZoneEvidence(zone: zone),
              for (final zone in snapshot.zones)
                if (primary is! ZoneRecommendationReason ||
                    zone != primary.zone)
                  _ZoneEvidence(zone: zone),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _sources(AppLocalizations l10n) => switch (reason) {
    PulseRecommendationReason(:final evaluation) => [
      Text(
        evaluationSource(
          l10n,
          kind: evaluation.sourceKind,
          reference: evaluation.sourceRef,
          ruleId: evaluation.ruleId,
          version: evaluation.ruleVersion,
        ),
        style: PulsysTypography.caption,
      ),
    ],
    ZoneRecommendationReason(:final zone) => [
      if (zone.symptoms.isEmpty) Text(l10n.bodyNoEvidence),
      for (final symptom in zone.symptoms) _SymptomSource(symptom: symptom),
    ],
  };
}

class _PulseEvidence extends StatelessWidget {
  const _PulseEvidence({required this.evaluation, required this.point});
  final PulseEvaluation evaluation;
  final PulsePoint? point;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reading = point;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: [
        if (reading != null) ...[
          if (reading.isDemo)
            Text(l10n.pulseDemoTag, style: PulsysTypography.identifier),
          Text(
            '${reading.bpm.format()} ${l10n.pulseBpmUnit}',
            style: PulsysTypography.metric,
          ),
          Text(
            reading.source.isObservationTime
                ? l10n.crewObserved(utcLabel(reading.measuredAtUtc))
                : l10n.reasonsMeasuredAt(utcLabel(reading.measuredAtUtc)),
            style: PulsysTypography.caption,
          ),
          Text(PulseFormat.recordSource(l10n, reading.source)),
        ],
        Text(
          l10n.navEvaluatedRecord(
            evaluation.evaluatedRecordId ?? l10n.bodyMissing,
          ),
          style: PulsysTypography.dataCaption,
        ),
        _RecordEvidence(
          recordIds: evaluation.inputRecordIds,
          eventIds: const [],
          evaluatedAtUtc: evaluation.evaluatedAtUtc,
        ),
      ],
    );
  }
}

class _ZoneEvidence extends StatelessWidget {
  const _ZoneEvidence({required this.zone});
  final ZoneState zone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final status = BodyStatus.from(zone.status);
    return Column(
      key: ValueKey('recommendation-zone-${zone.zoneId.id(l10n)}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: [
        const Divider(),
        PulsysStatus(
          tone: status.tone,
          label: l10n.navZoneStatus(
            zone.zoneId.label(l10n),
            status.label(l10n),
          ),
        ),
        for (final symptom in zone.symptoms) ...[
          Text(BodyStatus.from(symptom.status).label(l10n)),
          _RecordEvidence(
            recordIds: symptom.inputRecordIds,
            eventIds: symptom.inputEventIds,
            evaluatedAtUtc: symptom.evaluatedAtUtc,
          ),
          _SymptomSource(symptom: symptom),
        ],
      ],
    );
  }
}

class _SymptomSource extends StatelessWidget {
  const _SymptomSource({required this.symptom});
  final SymptomEvaluation symptom;

  @override
  Widget build(BuildContext context) => Text(
    evaluationSource(
      AppLocalizations.of(context),
      kind: symptom.sourceKind,
      reference: symptom.sourceRef,
      ruleId: symptom.ruleId,
      version: symptom.ruleVersion,
    ),
    style: PulsysTypography.caption,
  );
}

class _RecordEvidence extends StatelessWidget {
  const _RecordEvidence({
    required this.recordIds,
    required this.eventIds,
    required this.evaluatedAtUtc,
  });
  final List<String> recordIds;
  final List<String> eventIds;
  final DateTime evaluatedAtUtc;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: [
        Text(
          l10n.reasonsEvaluatedAt(utcLabel(evaluatedAtUtc)),
          style: PulsysTypography.caption,
        ),
        if (recordIds.isNotEmpty)
          Text(
            l10n.navEvidenceRecords(recordIds.join(', ')),
            style: PulsysTypography.dataCaption,
          ),
        if (eventIds.isNotEmpty)
          Text(
            l10n.navEvidenceEvents(eventIds.join(', ')),
            style: PulsysTypography.dataCaption,
          ),
      ],
    );
  }
}
