import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';
import '../records/record_format.dart';
import 'evaluation_sections.dart';
import 'health_evaluation_evidence.dart';
import 'recommendation_reason.dart';

class HealthRecommendations extends StatelessWidget {
  const HealthRecommendations({
    super.key,
    required this.overview,
    required this.latestPulse,
    this.alertFocus,
    this.notice,
    this.onNeedHelp,
  });

  final HealthOverview overview;
  final Widget latestPulse;
  final FocusNode? alertFocus;
  final String? notice;
  final VoidCallback? onNeedHelp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final principal = overviewReason(overview);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s3,
      children: [
        _ReasonSummary(
          overview: overview,
          principal: principal,
          notice: notice,
          onNeedHelp: onNeedHelp,
        ),
        if (overview.alerts.isNotEmpty)
          EvaluationSection(
            headingFocus: alertFocus,
            title: l10n.reasonsAlerts,
            evaluations: overview.alerts,
          ),
        latestPulse,
        _MeasurementSections(overview: overview),
      ],
    );
  }
}

class _ReasonSummary extends StatelessWidget {
  const _ReasonSummary({
    required this.overview,
    required this.principal,
    required this.notice,
    required this.onNeedHelp,
  });

  final HealthOverview overview;
  final HealthEvaluation? principal;
  final String? notice;
  final VoidCallback? onNeedHelp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reason = principal;
    return PulsysSurface(
      key: const ValueKey('recommendation-reason'),
      elevated: true,
      tone: BodyStatus.from(overview.status).tone,
      radius: PulsysRadii.panel,
      padding: const EdgeInsets.all(PulsysSpacing.s1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(PulsysSpacing.s3),
            child: _summary(l10n, reason),
          ),
          if (reason != null) ...[
            const Divider(height: 1),
            EvidenceDisclosure(
              key: const ValueKey('recommendation-sources'),
              heading: Text(
                l10n.reasonsEvidence,
                style: PulsysTypography.label,
              ),
              details: HealthEvaluationEvidence(evaluation: reason),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summary(AppLocalizations l10n, HealthEvaluation? reason) {
    final action = onNeedHelp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: [
        ..._overviewHeader(l10n),
        if (overview.escalation == EscalationLevel.urgent && action != null)
          _HelpAction(onPressed: action),
        if (reason != null)
          _PrimaryReason(
            evaluation: reason,
            overallEscalation: overview.escalation,
          )
        else
          Text(l10n.reasonsNoPrincipal),
        ..._availability(l10n),
        Text(
          l10n.navGuidanceDisclaimer,
          key: const ValueKey('recommendation-disclaimer'),
          style: PulsysTypography.caption,
        ),
      ],
    );
  }

  List<Widget> _overviewHeader(AppLocalizations l10n) => [
    if (overview.isDemo)
      Text(l10n.pulseDemoTag, style: PulsysTypography.identifier),
    if (notice case final previous?)
      Semantics(liveRegion: true, child: Text(previous)),
    Semantics(
      liveRegion: overview.status == EvaluationStatus.alarm,
      child: PulsysStatus(
        tone: BodyStatus.from(overview.status).tone,
        label: l10n.reasonsOverallStatus(
          assessmentLabel(l10n, overview.status),
        ),
      ),
    ),
    Text(
      l10n.historyEscalation(escalationLabel(l10n, overview.escalation)),
      style: PulsysTypography.componentHeading,
    ),
    Text(
      l10n.reasonsEvaluatedAt(utcLabel(overview.evaluatedAtUtc)),
      style: PulsysTypography.caption,
    ),
  ];

  List<Widget> _availability(AppLocalizations l10n) {
    final urgent = overview.escalation == EscalationLevel.urgent;
    final queued = overview.pending != 0 || overview.failed != 0;
    return [
      if (urgent ||
          queued ||
          overview.escalation == EscalationLevel.flagForGround)
        Text(l10n.reasonsGroundUnconfirmed, style: PulsysTypography.label),
      if (queued)
        Text(
          l10n.reasonsQueue(overview.pending, overview.failed),
          style: PulsysTypography.caption,
        ),
    ];
  }
}

class _HelpAction extends StatelessWidget {
  const _HelpAction({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: [
        FilledButton(
          key: const ValueKey('recommendation-action'),
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: colors.error,
            foregroundColor: colors.onError,
          ),
          child: Text(l10n.navNeedHelp),
        ),
        Text(l10n.entryHelpDescription, style: PulsysTypography.caption),
      ],
    );
  }
}

class _PrimaryReason extends StatelessWidget {
  const _PrimaryReason({
    required this.evaluation,
    required this.overallEscalation,
  });

  final HealthEvaluation evaluation;
  final EscalationLevel overallEscalation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final eventId = evaluation.inputEventIds.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: [
        const Divider(),
        Text(
          l10n.navZoneStatus(
            causeLabel(l10n, evaluation.cause),
            healthEvaluationLabel(l10n, evaluation),
          ),
          key: const ValueKey('recommendation-principal-reason'),
          style: PulsysTypography.bodyStrong,
        ),
        if (evaluation.status == EvaluationStatus.alarm)
          Text(evaluation.summary),
        if (evaluation.escalation != overallEscalation)
          Text(
            l10n.historyEscalation(
              escalationLabel(l10n, evaluation.escalation),
            ),
          ),
        if (evaluation.cause is EventCause && eventId != null)
          Text(
            l10n.reasonsAlertEvent(eventId),
            style: PulsysTypography.dataCaption,
          ),
        Text(
          evaluationSourceLabel(l10n, evaluation.sourceKind),
          style: PulsysTypography.caption,
        ),
      ],
    );
  }
}

class _MeasurementSections extends StatelessWidget {
  const _MeasurementSections({required this.overview});

  final HealthOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final alerts = overview.indicators
        .where(
          (item) =>
              item.status == EvaluationStatus.alarm ||
              item.status == EvaluationStatus.change,
        )
        .toList();
    final incomplete = _withStatus(EvaluationStatus.notEvaluated);
    final stable = _withStatus(EvaluationStatus.stable);
    return Column(
      key: const ValueKey('recommendation-measurements'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s3,
      children: [
        if (alerts.isNotEmpty)
          EvaluationSection(title: l10n.reasonsAnomalies, evaluations: alerts),
        if (overview.symptoms.isNotEmpty)
          EvaluationSection(
            title: l10n.reasonsZones,
            evaluations: overview.symptoms,
          ),
        if (incomplete.isNotEmpty)
          EvaluationSection(
            key: const ValueKey('recommendation-incomplete'),
            title: l10n.reasonsIncomplete,
            evaluations: incomplete,
            collapsible: true,
          ),
        if (stable.isNotEmpty)
          EvaluationSection(
            key: const ValueKey('recommendation-stable'),
            title: l10n.statusStable,
            evaluations: stable,
            collapsible: true,
          ),
      ],
    );
  }

  List<HealthEvaluation> _withStatus(EvaluationStatus status) =>
      overview.indicators.where((item) => item.status == status).toList();
}
