import 'package:material_ui/material_ui.dart';

import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../overview/status_summary.dart';
import '../records/record_format.dart';

class ReportPreview extends StatelessWidget {
  const ReportPreview({super.key, required this.overview});

  final HealthOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s4,
      children: [
        _ReportSection(
          heading: l10n.profileReportPreview,
          children: _summary(l10n),
        ),
        _ReportSection(
          heading: l10n.profileReportAlerts,
          children: [
            if (overview.alerts.isEmpty) Text(l10n.profileReportNoAlerts),
            for (final alert in overview.alerts)
              _ReportEvaluation(evaluation: alert),
          ],
        ),
        _ReportSection(
          heading: l10n.profileReportEvaluations,
          children: [
            if (overview.indicators.isEmpty && overview.symptoms.isEmpty)
              Text(l10n.profileReportNoEvaluations),
            for (final evaluation in [
              ...overview.indicators,
              ...overview.symptoms,
            ])
              _ReportEvaluation(evaluation: evaluation),
          ],
        ),
        _ReportSection(
          heading: l10n.profileReportContext,
          children: [
            if (overview.context.isEmpty) Text(l10n.profileReportNoContext),
            for (final reading in overview.context)
              _ReportContextReading(reading: reading),
          ],
        ),
        _ReportSection(
          heading: l10n.profileReportSynchronization,
          children: [
            Text(l10n.profileReportQueue(overview.pending, overview.failed)),
            if (overview.lastPushAtUtc case final DateTime time)
              Text(l10n.profileRow(l10n.profileReportLastPush, utcLabel(time))),
            if (overview.lastPullAtUtc case final DateTime time)
              Text(l10n.profileRow(l10n.profileReportLastPull, utcLabel(time))),
          ],
        ),
      ],
    );
  }

  List<Widget> _summary(AppLocalizations l10n) => [
    if (overview.isDemo)
      Text(
        l10n.profileRow(l10n.profileOrigin, l10n.pulseDemoTag),
        style: PulsysTypography.bodyStrong,
      ),
    if (overview.isDemo) Text(l10n.profileDemoNotice),
    if (overview.profile.identity?.displayName case final String name)
      Text(name),
    if (overview.profile.identity?.astronautId case final String id)
      Text(l10n.profileRow(l10n.profileAstronautId, id)),
    Text(
      l10n.profileRow(
        l10n.profileReportState,
        assessmentLabel(l10n, overview.status),
      ),
    ),
    Text(
      l10n.profileRow(
        l10n.profileReportEscalation,
        escalationLabel(l10n, overview.escalation),
      ),
    ),
    if (overview.worst.isNotEmpty)
      Text(
        l10n.profileRow(
          l10n.profileReportWorst,
          overview.worst.map((cause) => causeLabel(l10n, cause)).join(' · '),
        ),
      ),
    Text(
      l10n.profileRow(
        l10n.profileReportSnapshot,
        utcLabel(overview.evaluatedAtUtc),
      ),
    ),
    Text(
      l10n.profileRow(l10n.profileCoreVersion, overview.profile.coreVersion),
    ),
    Text(
      l10n.profileRow(l10n.profileRulesVersion, overview.profile.rulesVersion),
    ),
  ];
}

class _ReportEvaluation extends StatelessWidget {
  const _ReportEvaluation({required this.evaluation});

  final HealthEvaluation evaluation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: PulsysSpacing.s1,
      children: [
        Semantics(
          header: true,
          child: Text(
            causeLabel(l10n, evaluation.cause),
            style: PulsysTypography.bodyStrong,
          ),
        ),
        Text(assessmentLabel(l10n, evaluation.status)),
        if (_reasonLabel(l10n) case final String reason) Text(reason),
        if (evaluation.cause is EventCause && evaluation.summary.isNotEmpty)
          Text(evaluation.summary),
        if (evaluation.persistent) Text(l10n.statusPersistent),
        Text(
          l10n.profileRow(
            l10n.profileReportEscalation,
            escalationLabel(l10n, evaluation.escalation),
          ),
        ),
        if (evaluation.latestValue case final RecordValue value)
          Text(
            l10n.profileRow(
              l10n.profileReportReading,
              recordLabel(l10n, value),
            ),
          ),
        if (evaluation.latestMeasuredAtUtc case final DateTime time)
          Text(l10n.profileRow(l10n.profileReportReadingAt, utcLabel(time))),
        if (evaluation.eventOccurredAtUtc case final DateTime time)
          Text(l10n.profileRow(l10n.profileReportOccurredAt, utcLabel(time))),
        Text(
          l10n.profileRow(
            l10n.profileReportEvaluationAt,
            utcLabel(evaluation.evaluatedAtUtc),
          ),
        ),
        if (evaluation.evaluatedRecordId case final String id)
          Text(l10n.navEvaluatedRecord(id)),
        if (evaluation.inputEventIds.isNotEmpty)
          Text(l10n.navEvidenceEvents(evaluation.inputEventIds.join(', '))),
        Text(
          l10n.profileRow(
            l10n.profileOrigin,
            evaluationSource(
              l10n,
              kind: evaluation.sourceKind,
              reference: evaluation.sourceRef,
              ruleId: evaluation.ruleId,
              version: evaluation.ruleVersion,
            ),
          ),
        ),
      ],
    );
  }

  String? _reasonLabel(AppLocalizations l10n) => switch (evaluation.reason) {
    NotEvaluatedReason.noData => l10n.statusNoData,
    NotEvaluatedReason.tooFewData => l10n.statusInsufficientHistory(
      evaluation.historyCount,
      evaluation.historyNeeded,
    ),
    NotEvaluatedReason.stale => l10n.statusStale,
    NotEvaluatedReason.notApplicable => l10n.statusContextOnly,
    null => null,
  };
}

class _ReportContextReading extends StatelessWidget {
  const _ReportContextReading({required this.reading});

  final ContextReading reading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final value = reading.latestValue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: PulsysSpacing.s1,
      children: [
        Text(
          indicatorLabel(l10n, reading.indicator),
          style: PulsysTypography.bodyStrong,
        ),
        Text(value == null ? l10n.statusNoData : recordLabel(l10n, value)),
        if (reading.latestMeasuredAtUtc case final DateTime time)
          Text(l10n.profileRow(l10n.profileReportReadingAt, utcLabel(time))),
      ],
    );
  }
}

class _ReportSection extends StatelessWidget {
  const _ReportSection({required this.heading, required this.children});

  final String heading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(PulsysSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s3,
        children: [
          Semantics(
            header: true,
            child: Text(heading, style: PulsysTypography.componentHeading),
          ),
          ...children,
        ],
      ),
    ),
  );
}
