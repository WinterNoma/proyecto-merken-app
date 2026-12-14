import 'package:material_ui/material_ui.dart';

import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';
import '../records/record_format.dart';
import 'health_evaluation_evidence.dart';
import 'recommendation_reason.dart';

class HealthRecommendations extends StatelessWidget {
  const HealthRecommendations({
    super.key,
    required this.overview,
    required this.latestPulse,
    this.notice,
    this.onNeedHelp,
  });

  final HealthOverview overview;
  final Widget latestPulse;
  final String? notice;
  final VoidCallback? onNeedHelp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final principal = overviewReason(overview);
    final urgent = overview.escalation == EscalationLevel.urgent;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s3,
      children: <Widget>[
        _ReasonSummary(
          overview: overview,
          principal: principal,
          notice: notice,
        ),
        if (urgent && onNeedHelp != null)
          FilledButton(
            key: const ValueKey('recommendation-action'),
            onPressed: onNeedHelp,
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            child: Text(l10n.navNeedHelp),
          ),
        if (overview.alerts.isNotEmpty)
          _EvaluationSection(
            title: l10n.reasonsAlerts,
            evaluations: overview.alerts,
          ),
        if (principal != null)
          ExpansionTile(
            key: const ValueKey('recommendation-sources'),
            title: Text(l10n.reasonsEvidence),
            children: <Widget>[HealthEvaluationEvidence(evaluation: principal)],
          ),
        latestPulse,
        _MeasurementSections(overview: overview),
        if (overview.pending != 0 || overview.failed != 0)
          Text(l10n.reasonsQueue(overview.pending, overview.failed)),
      ],
    );
  }
}

class _ReasonSummary extends StatelessWidget {
  const _ReasonSummary({
    required this.overview,
    required this.principal,
    required this.notice,
  });

  final HealthOverview overview;
  final HealthEvaluation? principal;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reason = principal;
    return Column(
      key: const ValueKey('recommendation-reason'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: <Widget>[
        Text(l10n.navReason, style: PulsysTypography.componentHeading),
        if (notice case final previous?) Text(previous),
        if (overview.isDemo)
          Text(l10n.pulseDemoTag, style: PulsysTypography.bodyStrong),
        Text(l10n.reasonsOverallStatus(assessmentLabel(l10n, overview.status))),
        if (reason?.escalation != overview.escalation)
          Text(
            l10n.historyEscalation(escalationLabel(l10n, overview.escalation)),
          ),
        if (reason != null)
          _PrimaryReason(evaluation: reason)
        else
          Text(l10n.reasonsNoPrincipal),
        if (overview.escalation == EscalationLevel.flagForGround)
          Text(l10n.reasonsGroundUnconfirmed),
        Text(utcLabel(overview.evaluatedAtUtc)),
        Text(
          l10n.navGuidanceDisclaimer,
          key: const ValueKey('recommendation-disclaimer'),
          style: PulsysTypography.caption,
        ),
      ],
    );
  }
}

class _PrimaryReason extends StatelessWidget {
  const _PrimaryReason({required this.evaluation});

  final HealthEvaluation evaluation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final eventId = evaluation.inputEventIds.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          _causeAndStatus(l10n, evaluation),
          key: const ValueKey('recommendation-principal-reason'),
          style: PulsysTypography.bodyStrong,
        ),
        Text(
          l10n.historyEscalation(escalationLabel(l10n, evaluation.escalation)),
        ),
        if (evaluation.cause is EventCause && eventId != null)
          Text(l10n.reasonsAlertEvent(eventId)),
        if (evaluation.sourceKind == SourceKind.demoHeuristic)
          Text(l10n.bodyDemoHeuristic),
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
    final anomalies = overview.indicators
        .where(
          (evaluation) =>
              evaluation.status == EvaluationStatus.alarm ||
              evaluation.status == EvaluationStatus.change,
        )
        .toList();
    final incomplete = overview.indicators
        .where(
          (evaluation) => evaluation.status == EvaluationStatus.notEvaluated,
        )
        .toList();
    return Column(
      key: const ValueKey('recommendation-measurements'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s3,
      children: <Widget>[
        if (anomalies.isNotEmpty)
          _EvaluationSection(
            title: l10n.reasonsAnomalies,
            evaluations: anomalies,
          ),
        if (overview.symptoms.isNotEmpty)
          _EvaluationSection(
            title: l10n.reasonsZones,
            evaluations: overview.symptoms,
          ),
        if (incomplete.isNotEmpty)
          ExpansionTile(
            title: Text(l10n.reasonsIncomplete),
            children: <Widget>[
              for (final evaluation in incomplete)
                _EvaluationRow(evaluation: evaluation),
            ],
          ),
      ],
    );
  }
}

class _EvaluationSection extends StatelessWidget {
  const _EvaluationSection({required this.title, required this.evaluations});

  final String title;
  final List<HealthEvaluation> evaluations;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Text(title, style: PulsysTypography.componentHeading),
      for (final evaluation in evaluations)
        _EvaluationRow(evaluation: evaluation),
    ],
  );
}

class _EvaluationRow extends StatelessWidget {
  const _EvaluationRow({required this.evaluation});

  final HealthEvaluation evaluation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cause = evaluation.cause;
    return ExpansionTile(
      key: switch (cause) {
        IndicatorCause(:final indicator) => ValueKey(
          'recommendation-indicator-${indicator.name}',
        ),
        SymptomCause(:final bodyZone) => ValueKey(
          'recommendation-zone-${bodyZone.id(l10n)}',
        ),
        EventCause() => switch (evaluation.inputEventIds.firstOrNull) {
          final id? => ValueKey('recommendation-event-$id'),
          null => null,
        },
      },
      title: Text(_causeAndStatus(l10n, evaluation)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            l10n.historyEscalation(
              escalationLabel(l10n, evaluation.escalation),
            ),
          ),
          if (cause is EventCause) ..._eventNotice(l10n),
          if (evaluation.sourceKind == SourceKind.demoHeuristic)
            Text(l10n.bodyDemoHeuristic),
        ],
      ),
      children: <Widget>[HealthEvaluationEvidence(evaluation: evaluation)],
    );
  }

  List<Widget> _eventNotice(AppLocalizations l10n) => <Widget>[
    if (evaluation.inputEventIds.firstOrNull case final id?)
      Text(l10n.reasonsAlertEvent(id))
    else
      Text(l10n.reasonsNoEvidence),
    if (evaluation.eventOccurredAtUtc case final occurredAt?)
      Text(l10n.reasonsEventAt(utcLabel(occurredAt))),
    Text(l10n.reasonsGroundUnconfirmed),
  ];
}

String _causeAndStatus(AppLocalizations l10n, HealthEvaluation evaluation) =>
    l10n.navZoneStatus(
      causeLabel(l10n, evaluation.cause),
      healthEvaluationLabel(l10n, evaluation),
    );
