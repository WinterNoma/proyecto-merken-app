import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';
import '../pulse/pulse_format.dart';
import '../records/record_format.dart';
import 'overview_controller.dart';

List<Widget> overviewStatusFeedback(
  AppLocalizations l10n,
  OverviewController controller,
) => [
  if (controller.loading &&
      !controller.replacing &&
      controller.snapshot == null)
    Text(l10n.navLoadingStatus),
  if (controller.statusFailed || controller.historyFailed)
    OutlinedButton(
      onPressed: controller.loading ? null : () => unawaited(controller.load()),
      child: Text(l10n.navRetryStatus),
    ),
];

class StatusSummary extends StatelessWidget {
  const StatusSummary({
    super.key,
    required this.snapshot,
    this.notice,
    this.compact = false,
  });

  final bool compact;

  final ZoneSnapshot snapshot;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final overview = snapshot.overview;
    final time = PulseFormat.utcTimestamp(snapshot.evaluatedAtUtc);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: compact ? 2 : PulsysSpacing.s1,
      children: [
        if (compact) _DailyHeading(demo: snapshot.isDemo),
        if (notice case final previous?)
          Semantics(liveRegion: true, child: Text(previous)),
        if (overview != null)
          _OverallStatus(overview: overview, compact: compact)
        else ...[
          PulsysStatus(
            tone: PulseFormat.pulseStatus(l10n, snapshot.pulse).tone,
            label: l10n.navPulseStatus(
              PulseFormat.pulseStatus(l10n, snapshot.pulse).label,
            ),
          ),
          Text(
            [
              l10n.zonesSummaryLabel(
                snapshot.zones
                    .where(
                      (zone) => zone.status != EvaluationStatus.notEvaluated,
                    )
                    .length,
              ),
              time,
              if (snapshot.isDemo && !compact) l10n.pulseDemoTag,
            ].join(' · '),
            style: PulsysTypography.caption,
          ),
        ],
      ],
    );
  }
}

class _DailyHeading extends StatelessWidget {
  const _DailyHeading({required this.demo});

  final bool demo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: PulsysSpacing.s2,
      runSpacing: PulsysSpacing.s1,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.overviewTitle, style: PulsysTypography.sectionTitle),
        ),
        if (demo)
          DecoratedBox(
            decoration: BoxDecoration(
              color: PulsysColors.glassShade,
              border: Border.all(color: PulsysColors.glassReflection),
              borderRadius: BorderRadius.circular(PulsysRadii.sm),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                l10n.overviewSampleData,
                style: PulsysTypography.smallLabel,
              ),
            ),
          ),
      ],
    );
  }
}

class _OverallStatus extends StatelessWidget {
  const _OverallStatus({required this.overview, required this.compact});

  final HealthOverview overview;
  final bool compact;

  bool get _usesHeuristic => overview.indicators
      .followedBy(overview.symptoms)
      .followedBy(overview.alerts)
      .any(
        (item) =>
            item.status != EvaluationStatus.notEvaluated &&
            item.sourceKind == SourceKind.demoHeuristic,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final status = BodyStatus.from(overview.status);
    final evaluated = PulseFormat.utcTimestamp(overview.evaluatedAtUtc);
    final escalation = escalationLabel(l10n, overview.escalation);
    final label = assessmentLabel(l10n, overview.status);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: compact ? 2 : PulsysSpacing.s1,
      children: [
        Wrap(
          spacing: PulsysSpacing.s3,
          runSpacing: PulsysSpacing.s1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              label: l10n.reasonsOverallStatus(label),
              excludeSemantics: true,
              liveRegion: overview.status == EvaluationStatus.alarm,
              child: PulsysStatus(
                tone: status.tone,
                icon: status.icon,
                label: compact ? label : l10n.reasonsOverallStatus(label),
              ),
            ),
            Text(
              compact ? '·  $escalation' : l10n.historyEscalation(escalation),
              style: PulsysTypography.label,
            ),
          ],
        ),
        _caption(l10n.reasonsEvaluatedAt(evaluated)),
        if (overview.isDemo && !compact)
          _caption('${l10n.pulseDemoTag} · ${l10n.profileDemoNotice}'),
        if (_usesHeuristic) _caption(l10n.bodyDemoHeuristic),
        if (!compact || overview.status == EvaluationStatus.alarm)
          _caption(l10n.navGuidanceDisclaimer),
        if (!compact) _caption(_queueLabel(l10n)),
        if (!overview.isDemo && (overview.pending > 0 || overview.failed > 0))
          _caption(l10n.reasonsGroundUnconfirmed),
      ],
    );
  }

  String _queueLabel(AppLocalizations l10n) => <String>[
    l10n.navSynchronization,
    if (overview.lastPushAtUtc == null && overview.lastPullAtUtc == null)
      l10n.entryNoLink,
    l10n.entryCount(overview.pending),
    l10n.entryFailed(overview.failed),
  ].join(' · ');

  Widget _caption(String text) => Text(text, style: PulsysTypography.caption);
}

class OverviewNotices extends StatelessWidget {
  const OverviewNotices({super.key, required this.snapshot});

  final ZoneSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = PulsysTypography.smallLabel.copyWith(
      color: PulsysColors.textMuted,
    );
    return Column(
      children: [
        if (snapshot.isDemo)
          Text(
            l10n.profileDemoNotice,
            style: style,
            textAlign: TextAlign.center,
          ),
        if (snapshot.overview?.status != EvaluationStatus.alarm)
          Text(
            l10n.navGuidanceDisclaimer,
            style: style,
            textAlign: TextAlign.center,
          ),
      ],
    );
  }
}

class ProfileSummary extends StatelessWidget {
  const ProfileSummary({super.key, required this.snapshot, this.notice});

  final ZoneSnapshot snapshot;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PulsysSurface(
      child: Column(
        spacing: PulsysSpacing.s2,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            l10n.pulseLocalProfile,
            style: PulsysTypography.componentHeading,
          ),
          StatusSummary(snapshot: snapshot, notice: notice),
          if (snapshot.overview == null) ...<Widget>[
            Text(
              l10n.historyEscalation(
                escalationLabel(l10n, snapshot.pulse.escalation),
              ),
            ),
            Text(l10n.historySyncUnavailable),
          ],
        ],
      ),
    );
  }
}

String? overviewResultNotice<T>(
  AppLocalizations l10n,
  OverviewResult<T> result,
  String label, {
  DateTime? previousAtUtc,
}) => switch (result) {
  OverviewCurrent<T>() => null,
  OverviewPrevious<T>(:final loadedAtUtc) => l10n.navPreviousResult(
    label,
    PulseFormat.utcTimestamp(previousAtUtc ?? loadedAtUtc),
  ),
  OverviewFailure<T>() => l10n.navResultFailed(label),
  OverviewLoading<T>() => l10n.navResultLoading(label),
};

String evaluationSource(
  AppLocalizations l10n, {
  required SourceKind kind,
  String? reference,
  required String ruleId,
  required String version,
}) => <String>[
  switch (kind) {
    SourceKind.published => l10n.bodyPublished,
    SourceKind.approvedProtocol => l10n.bodyApprovedProtocol,
    SourceKind.demoHeuristic => l10n.bodyDemoHeuristic,
  },
  reference ?? l10n.bodyMissing,
  ruleId,
  version,
].join(' · ');

class PersistentPulseAlert extends StatelessWidget {
  const PersistentPulseAlert({super.key, required this.controller});
  final OverviewController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pulse = controller.snapshot!.pulse;
    final notice = overviewResultNotice(
      l10n,
      controller.status,
      l10n.navEvaluation,
      previousAtUtc: controller.snapshot!.evaluatedAtUtc,
    );
    final status = PulseFormat.pulseStatus(l10n, pulse);
    return PulsysSurface(
      tone: status.tone,
      key: const ValueKey('history-alerts'),
      child: Column(
        spacing: PulsysSpacing.s1,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(l10n.historyPersistentAlert, style: PulsysTypography.bodyStrong),
          if (notice != null) Text(notice),
          PulsysStatus(
            label: status.label,
            tone: status.tone,
            icon: status.icon,
          ),
          Text(PulseFormat.utcTimestamp(pulse.evaluatedAtUtc)),
          Text(
            evaluationSource(
              l10n,
              kind: pulse.sourceKind,
              reference: pulse.sourceRef,
              ruleId: pulse.ruleId,
              version: pulse.ruleVersion,
            ),
          ),
        ],
      ),
    );
  }
}
