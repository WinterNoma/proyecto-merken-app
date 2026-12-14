import 'package:material_ui/material_ui.dart';

import '../../design/tokens/spacing.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../overview/status_summary.dart';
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

class HealthEvaluationEvidence extends StatelessWidget {
  const HealthEvaluationEvidence({super.key, required this.evaluation});

  final HealthEvaluation evaluation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final recordId = evaluation.evaluatedRecordId;
    final value = evaluation.latestValue;
    final recordIds = evaluation.inputRecordIds;
    final eventIds = evaluation.inputEventIds;
    final reference = _personalReference(l10n, evaluation);
    return Padding(
      padding: const EdgeInsets.only(
        left: PulsysSpacing.s4,
        right: PulsysSpacing.s4,
        bottom: PulsysSpacing.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s1,
        children: <Widget>[
          if (recordId != null) ...<Widget>[
            Text(l10n.navEvaluatedRecord(recordId)),
            if (value != null) Text(recordLabel(l10n, value)),
            if (reference != null) Text(reference),
            if (evaluation.latestMeasuredAtUtc case final readingAt?)
              Text(
                l10n.profileRow(l10n.recordReadingTime, utcLabel(readingAt)),
              ),
          ],
          if (recordIds.length > 1)
            Text(l10n.reasonsEarlierRecordIds(recordIds.skip(1).join(', '))),
          if (evaluation.cause is! EventCause && eventIds.isNotEmpty)
            Text(l10n.navEvidenceEvents(eventIds.join(', '))),
          if (recordIds.isEmpty && eventIds.isEmpty)
            Text(l10n.reasonsNoEvidence),
          Text(
            '${l10n.bodyEvaluationTime} · ${utcLabel(evaluation.evaluatedAtUtc)}',
          ),
          Text(
            evaluationSource(
              l10n,
              kind: evaluation.sourceKind,
              reference: evaluation.sourceRef,
              ruleId: evaluation.ruleId,
              version: evaluation.ruleVersion,
            ),
          ),
        ],
      ),
    );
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
