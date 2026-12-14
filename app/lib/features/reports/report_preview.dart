import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/colors.dart';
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
      spacing: PulsysSpacing.s3,
      children: [
        _ReportSection(
          heading: l10n.profileReportPreview,
          icon: Icons.summarize_outlined,
          children: _summary(l10n),
        ),
        _ReportSection(
          heading: l10n.profileReportAlerts,
          icon: Icons.notifications_outlined,
          separateEntries: true,
          children: [
            if (overview.alerts.isEmpty) Text(l10n.profileReportNoAlerts),
            for (final alert in overview.alerts)
              _ReportEvaluation(evaluation: alert),
          ],
        ),
        _ReportSection(
          heading: l10n.profileReportEvaluations,
          icon: Icons.fact_check_outlined,
          separateEntries: true,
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
          icon: Icons.monitor_heart_outlined,
          separateEntries: true,
          children: [
            if (overview.context.isEmpty) Text(l10n.profileReportNoContext),
            for (final reading in overview.context)
              _ReportContextReading(reading: reading),
          ],
        ),
        _ReportSection(
          heading: l10n.profileReportSynchronization,
          icon: Icons.sync,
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
      PulsysStatus(
        tone: PulsysTone.neutral,
        icon: Icons.science_outlined,
        label: l10n.profileRow(l10n.profileOrigin, l10n.pulseDemoTag),
      ),
    if (overview.isDemo)
      Text(l10n.profileDemoNotice, style: PulsysTypography.caption),
    if (overview.profile.identity?.displayName case final String name)
      Text(name, style: PulsysTypography.bodyStrong),
    if (overview.profile.identity?.astronautId case final String id)
      Text(
        l10n.profileRow(l10n.profileAstronautId, id),
        style: PulsysTypography.caption,
      ),
    PulsysStatus(
      tone: _assessmentTone(overview.status),
      label: l10n.profileRow(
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
      style: PulsysTypography.caption,
    ),
    Text(
      l10n.profileRow(l10n.profileCoreVersion, overview.profile.coreVersion),
      style: PulsysTypography.caption,
    ),
    Text(
      l10n.profileRow(l10n.profileRulesVersion, overview.profile.rulesVersion),
      style: PulsysTypography.caption,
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
        PulsysStatus(
          tone: _assessmentTone(evaluation.status),
          label: assessmentLabel(l10n, evaluation.status),
        ),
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
          Text(
            l10n.profileRow(l10n.recordReadingTime, utcLabel(time)),
            style: PulsysTypography.caption,
          ),
        if (evaluation.eventOccurredAtUtc case final DateTime time)
          Text(
            l10n.profileRow(l10n.profileReportOccurredAt, utcLabel(time)),
            style: PulsysTypography.caption,
          ),
        Text(
          l10n.profileRow(
            l10n.profileReportEvaluationAt,
            utcLabel(evaluation.evaluatedAtUtc),
          ),
          style: PulsysTypography.caption,
        ),
        if (evaluation.evaluatedRecordId case final String id)
          Text(l10n.navEvaluatedRecord(id), style: PulsysTypography.caption),
        if (evaluation.inputEventIds.isNotEmpty)
          Text(
            l10n.navEvidenceEvents(evaluation.inputEventIds.join(', ')),
            style: PulsysTypography.caption,
          ),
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
          style: PulsysTypography.caption,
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
          Text(
            l10n.profileRow(l10n.recordReadingTime, utcLabel(time)),
            style: PulsysTypography.caption,
          ),
      ],
    );
  }
}

class _ReportSection extends StatelessWidget {
  const _ReportSection({
    required this.heading,
    required this.icon,
    required this.children,
    this.separateEntries = false,
  });

  final String heading;
  final IconData icon;
  final List<Widget> children;
  final bool separateEntries;

  @override
  Widget build(BuildContext context) => PulsysSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: [
        Row(
          spacing: PulsysSpacing.s2,
          children: [
            Icon(
              icon,
              color: PulsysColors.textMuted,
              size: PulsysSpacing.iconSize,
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(heading, style: PulsysTypography.componentHeading),
              ),
            ),
          ],
        ),
        const Divider(height: PulsysSpacing.s2),
        for (final (index, child) in children.indexed) ...[
          if (separateEntries && index > 0)
            const Divider(height: PulsysSpacing.s2),
          child,
        ],
      ],
    ),
  );
}

PulsysTone _assessmentTone(EvaluationStatus status) => switch (status) {
  EvaluationStatus.notEvaluated => PulsysTone.neutral,
  EvaluationStatus.stable => PulsysTone.ok,
  EvaluationStatus.change => PulsysTone.warn,
  EvaluationStatus.alarm => PulsysTone.alarm,
};
