import 'package:material_ui/material_ui.dart';

import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../records/record_format.dart';

String healthEvaluationLabel(
  AppLocalizations l10n,
  HealthEvaluation evaluation,
) => <String>[
  evaluation.status == EvaluationStatus.notEvaluated
      ? switch (evaluation.reason) {
          NotEvaluatedReason.noData => l10n.statusNoData,
          NotEvaluatedReason.stale => l10n.statusStale,
          NotEvaluatedReason.tooFewData => l10n.statusInsufficientHistory(
            evaluation.historyCount,
            evaluation.historyNeeded,
          ),
          NotEvaluatedReason.notApplicable => l10n.statusContextOnly,
          null => l10n.statusNotEvaluated,
        }
      : assessmentLabel(l10n, evaluation.status),
  if (evaluation.direction case final direction?)
    switch (direction) {
      TrendDirection.up => l10n.reasonsAbove,
      TrendDirection.down => l10n.reasonsBelow,
    },
  if (evaluation.persistent) l10n.statusPersistent,
].join(' · ');

String evaluationSourceLabel(AppLocalizations l10n, SourceKind kind) =>
    switch (kind) {
      SourceKind.published => l10n.bodyPublished,
      SourceKind.approvedProtocol => l10n.bodyApprovedProtocol,
      SourceKind.demoHeuristic => l10n.bodyDemoHeuristic,
    };

class HealthEvaluationEvidence extends StatelessWidget {
  const HealthEvaluationEvidence({super.key, required this.evaluation});

  final HealthEvaluation evaluation;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(PulsysSpacing.s3),
    child: _details(AppLocalizations.of(context)),
  );

  Widget _details(AppLocalizations l10n) {
    final reading = evaluation.latestValue;
    final reference = _personalReference(l10n, evaluation);
    final recordId = evaluation.evaluatedRecordId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: [
        if (recordId != null) ...[
          Text(l10n.navMeasurements, style: PulsysTypography.label),
          if (reading != null)
            Text(recordLabel(l10n, reading), style: PulsysTypography.metric),
          if (reference != null) Text(reference),
          if (evaluation.latestMeasuredAtUtc case final readingAt?)
            Text(
              l10n.profileRow(l10n.recordReadingTime, utcLabel(readingAt)),
              style: PulsysTypography.caption,
            ),
        ],
        Text(
          l10n.reasonsEvaluatedAt(utcLabel(evaluation.evaluatedAtUtc)),
          style: PulsysTypography.caption,
        ),
        const Divider(),
        Text(l10n.navSources, style: PulsysTypography.label),
        Text(evaluationSourceLabel(l10n, evaluation.sourceKind)),
        Text(evaluation.sourceRef ?? l10n.bodyMissing),
        _metadata(l10n, l10n.bodyRuleId, evaluation.ruleId),
        _metadata(l10n, l10n.bodyRuleVersion, evaluation.ruleVersion),
        _metadata(l10n, l10n.profileCoreVersion, evaluation.coreVersion),
        const Divider(),
        ..._identifiers(l10n),
      ],
    );
  }

  Widget _metadata(AppLocalizations l10n, String label, String value) =>
      Text(l10n.profileRow(label, value), style: PulsysTypography.dataCaption);

  List<Widget> _identifiers(AppLocalizations l10n) {
    final records = evaluation.inputRecordIds;
    final events = evaluation.inputEventIds;
    return [
      if (records.isEmpty && events.isEmpty)
        Text(l10n.reasonsNoEvidence, style: PulsysTypography.caption),
      if (records.firstOrNull case final id?)
        Text(l10n.navEvaluatedRecord(id), style: PulsysTypography.dataCaption),
      if (events.isNotEmpty)
        Text(
          l10n.navEvidenceEvents(events.join('\n')),
          style: PulsysTypography.dataCaption,
        ),
      if (records.length > 1)
        Text(
          l10n.reasonsEarlierRecordIds(records.skip(1).join('\n')),
          style: PulsysTypography.dataCaption,
        ),
    ];
  }
}

String? _personalReference(AppLocalizations l10n, HealthEvaluation evaluation) {
  final baseline = evaluation.baseline;
  final reading = evaluation.latestValue;
  if (baseline == null ||
      reading == null ||
      evaluation.status != EvaluationStatus.change ||
      evaluation.direction == null ||
      !evaluation.ruleId.endsWith('.personal_change')) {
    return null;
  }
  final amount = recordNumber(baseline);
  final unit = indicatorUnit(l10n, reading.indicator);
  return '${l10n.reasonsBaseline} · $amount $unit';
}
