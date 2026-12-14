import 'package:material_ui/material_ui.dart';

import '../../design/indicator_icon.dart';
import '../../design/surface.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';
import '../overview/overview_controller.dart';
import '../overview/status_summary.dart';
import '../pulse/pulse_format.dart';
import '../records/record_format.dart';
import 'health_evaluation_evidence.dart';
import 'health_recommendations.dart';
import 'recommendation_reason.dart';
import 'snapshot_evidence.dart';

class RecommendationsScreen extends StatelessWidget {
  const RecommendationsScreen({
    super.key,
    required this.controller,
    this.alertFocus,
    this.onNeedHelp,
  });

  final OverviewController controller;
  final VoidCallback? onNeedHelp;
  final FocusNode? alertFocus;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final snapshot = controller.snapshot;
    final notice = overviewResultNotice(
      l10n,
      controller.status,
      l10n.navEvaluation,
      previousAtUtc:
          snapshot?.overview?.evaluatedAtUtc ?? snapshot?.evaluatedAtUtc,
    );
    return SingleChildScrollView(
      key: const PageStorageKey<String>('recommendations-scroll'),
      padding: const EdgeInsets.all(PulsysSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s3,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.navRecommendations,
              style: PulsysTypography.sectionTitle,
            ),
          ),
          if (snapshot?.overview case final overview?)
            HealthRecommendations(
              overview: overview,
              alertFocus: alertFocus,
              latestPulse: _LatestPulse(controller: controller),
              notice: notice,
              onNeedHelp: onNeedHelp,
            )
          else
            ..._legacyContent(snapshot, notice),
        ],
      ),
    );
  }

  List<Widget> _legacyContent(ZoneSnapshot? snapshot, String? notice) {
    final reason = snapshot == null
        ? null
        : RecommendationReason.fromSnapshot(snapshot);
    final usedPoint =
        reason is PulseRecommendationReason &&
            controller.currentPulseEvaluation != null
        ? controller.latestPulse
        : null;
    return [
      _SnapshotSummary(snapshot: snapshot, reason: reason, notice: notice),
      if (usedPoint == null) _LatestPulse(controller: controller),
      if (snapshot != null && reason != null) ...[
        SnapshotEvidence(
          snapshot: snapshot,
          reason: reason,
          usedPoint: usedPoint,
        ),
        const _UnavailableFeatures(),
      ],
    ];
  }
}

class _SnapshotSummary extends StatelessWidget {
  const _SnapshotSummary({
    required this.snapshot,
    required this.reason,
    required this.notice,
  });

  final ZoneSnapshot? snapshot;
  final RecommendationReason? reason;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final primary = reason;
    return PulsysSurface(
      tone: BodyStatus.from(primary?.status).tone,
      elevated: true,
      radius: PulsysRadii.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s2,
        children: [
          if (snapshot?.isDemo == true)
            Text(l10n.pulseDemoTag, style: PulsysTypography.identifier),
          _reasonSection(l10n),
          if (primary?.status == EvaluationStatus.alarm)
            Semantics(
              key: const ValueKey('recommendation-action'),
              liveRegion: true,
              child: Text(
                l10n.navContactFlightSurgeons,
                style: PulsysTypography.bodyStrong,
              ),
            ),
          if (primary case PulseRecommendationReason(:final evaluation))
            Text(
              l10n.historyEscalation(
                escalationLabel(l10n, evaluation.escalation),
              ),
              style: PulsysTypography.label,
            ),
          Text(
            l10n.navGuidanceDisclaimer,
            key: const ValueKey('recommendation-disclaimer'),
            style: PulsysTypography.caption,
          ),
        ],
      ),
    );
  }

  Widget _reasonSection(AppLocalizations l10n) {
    final status = BodyStatus.from(reason?.status);
    return Column(
      key: const ValueKey('recommendation-reason'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: [
        Text(l10n.navReason, style: PulsysTypography.componentHeading),
        if (notice case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        if (reason case final primary?)
          Row(
            children: [
              Icon(
                status.icon,
                color: status.colors.foreground,
                size: PulsysSpacing.iconSize,
              ),
              const SizedBox(width: PulsysSpacing.s2),
              Expanded(
                child: Text(
                  _reasonLabel(l10n, primary),
                  key: const ValueKey('recommendation-principal-reason'),
                  style: PulsysTypography.bodyStrong.copyWith(
                    color: status.colors.foreground,
                  ),
                ),
              ),
            ],
          ),
        if (snapshot case final current?)
          Text(
            l10n.reasonsEvaluatedAt(utcLabel(current.evaluatedAtUtc)),
            style: PulsysTypography.caption,
          ),
      ],
    );
  }

  String _reasonLabel(AppLocalizations l10n, RecommendationReason reason) =>
      switch (reason) {
        PulseRecommendationReason(:final evaluation) => l10n.navPulseStatus(
          PulseFormat.pulseStatus(l10n, evaluation).label,
        ),
        ZoneRecommendationReason(:final zone) => l10n.navZoneStatus(
          zone.zoneId.label(l10n),
          BodyStatus.from(zone.status).label(l10n),
        ),
      };
}

class _UnavailableFeatures extends StatelessWidget {
  const _UnavailableFeatures();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: [
        for (final (id, label) in [
          ('suggestion', l10n.reasonsSuggestionUnavailable),
          ('leisure', l10n.reasonsLeisureUnavailable),
          ('exercise', l10n.reasonsExerciseUnavailable),
        ])
          Text(
            label,
            key: ValueKey('recommendation-$id'),
            style: PulsysTypography.caption,
          ),
      ],
    );
  }
}

class _LatestPulse extends StatelessWidget {
  const _LatestPulse({required this.controller});
  final OverviewController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final point = controller.latestPulse;
    final notice = overviewResultNotice(
      l10n,
      controller.readings,
      l10n.navReadings,
      previousAtUtc: point?.measuredAtUtc,
    );
    return PulsysSurface(
      key: const ValueKey('recommendation-latest-pulse'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s2,
        children: [
          Row(
            children: [
              const IndicatorIcon(Indicator.heartRate),
              const SizedBox(width: PulsysSpacing.s2),
              Expanded(
                child: Text(
                  l10n.navLatestPulse,
                  style: PulsysTypography.componentHeading,
                ),
              ),
            ],
          ),
          if (notice != null) Semantics(liveRegion: true, child: Text(notice)),
          if (point != null)
            ..._reading(l10n, point)
          else if (notice == null)
            Text(l10n.statusNoData, style: PulsysTypography.caption),
        ],
      ),
    );
  }

  List<Widget> _reading(AppLocalizations l10n, PulsePoint point) {
    final overview = controller.snapshot?.overview;
    final evaluation = overview?.evaluationFor(Indicator.heartRate);
    final current =
        controller.status is OverviewCurrent<ZoneSnapshot> &&
        controller.readings is OverviewCurrent<List<PulsePoint>>;
    final evaluated = overview == null
        ? controller.currentPulseEvaluation != null
        : current && evaluation?.evaluatedRecordId == point.recordId;
    final time = utcLabel(point.measuredAtUtc);
    return [
      Wrap(
        spacing: PulsysSpacing.s3,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${point.bpm.format()} ${l10n.pulseBpmUnit}',
            style: PulsysTypography.metric,
          ),
          if (point.isDemo)
            Text(l10n.pulseDemoTag, style: PulsysTypography.identifier),
        ],
      ),
      if (!evaluated)
        Text(l10n.navEvaluationNotForReading, style: PulsysTypography.label)
      else if (evaluation != null)
        PulsysStatus(
          tone: BodyStatus.from(evaluation.status).tone,
          label: healthEvaluationLabel(l10n, evaluation),
          compact: true,
        ),
      const Divider(height: 1),
      Text(
        point.source.isObservationTime
            ? l10n.crewObserved(time)
            : l10n.reasonsMeasuredAt(time),
        style: PulsysTypography.caption,
      ),
      Text(
        PulseFormat.recordSource(l10n, point.source),
        style: PulsysTypography.label,
      ),
      Text(
        l10n.reasonsLatestRecord(point.recordId),
        style: PulsysTypography.dataCaption,
      ),
    ];
  }
}
