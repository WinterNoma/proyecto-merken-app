import 'package:material_ui/material_ui.dart';

import '../../design/theme.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../assistant/health_evaluation_evidence.dart'
    show healthEvaluationLabel;
import '../pulse/pulse_format.dart';
import '../records/record_format.dart';
import 'overview_controller.dart';
import 'status_summary.dart';

typedef VitalReading = ({String amount, String suffix});

final class VitalStatus {
  const VitalStatus({
    required this.icon,
    required this.label,
    this.tone = PulsysTone.neutral,
    this.shortLabel,
  });

  final IconData icon;
  final String label;
  final PulsysTone tone;
  final String? shortLabel;
}

final class VitalDetails {
  const VitalDetails({
    this.reading,
    this.source,
    this.readingNotice,
    this.assessment,
    this.isDemo = false,
    this.showDemo = false,
  });

  final VitalReading? reading;
  final String? source;
  final VitalStatus? readingNotice;
  final VitalStatus? assessment;
  final bool isDemo;
  final bool showDemo;

  List<VitalStatus> get statuses => <VitalStatus>[?readingNotice, ?assessment];

  String semantics(AppLocalizations l10n, String name) {
    final value = reading;
    return <String>[
      name,
      if (value != null) '${value.amount}${value.suffix}',
      if (isDemo) l10n.pulseDemoTag,
      ...statuses.map((status) => status.label),
      ?source,
    ].join(', ');
  }
}

VitalDetails pulseDetails(
  AppLocalizations l10n,
  OverviewController controller,
) {
  final point = controller.latestPulse;
  final readingNotice = _resultNotice(
    l10n,
    controller.readings,
    previousAtUtc: point?.measuredAtUtc,
  );
  final current = controller.currentPulseEvaluation;
  final assessment = current == null
      ? _pulseAssessmentUnavailable(l10n, controller)
      : _pulseAssessment(l10n, current);
  final demoSnapshot = controller.snapshot?.isDemo == true;
  return VitalDetails(
    reading: point == null
        ? null
        : (amount: point.bpm.format(), suffix: ' ${l10n.pulseBpmUnit}'),
    source: point == null ? null : PulseFormat.recordSource(l10n, point.source),
    readingNotice:
        readingNotice ??
        _missingReading(l10n, assessment, hasReading: point != null),
    assessment: assessment,
    isDemo: point?.isDemo ?? demoSnapshot,
    showDemo: point?.isDemo == true && !demoSnapshot,
  );
}

VitalDetails recordDetails(
  AppLocalizations l10n,
  OverviewController controller,
  Indicator indicator,
) {
  final snapshot = controller.snapshot;
  final overview = snapshot?.overview;
  final evaluation = overview?.evaluationFor(indicator);
  final context = overview?.contextFor(indicator);
  final reading = evaluation?.latestValue ?? context?.latestValue;
  final assessment = _recordAssessment(l10n, evaluation, context);
  final notice = _resultNotice(
    l10n,
    controller.status,
    evaluation: evaluation != null,
    previousAtUtc: overview?.evaluatedAtUtc ?? snapshot?.evaluatedAtUtc,
  );
  return VitalDetails(
    reading: reading == null ? null : _recordReading(l10n, reading),
    readingNotice:
        notice ??
        _missingReading(l10n, assessment, hasReading: reading != null),
    assessment: assessment,
    isDemo: snapshot?.isDemo == true,
  );
}

VitalReading _recordReading(AppLocalizations l10n, RecordValue reading) {
  final amount = recordAmount(reading);
  return (
    amount: amount,
    suffix: recordLabel(l10n, reading).substring(amount.length),
  );
}

VitalStatus? _missingReading(
  AppLocalizations l10n,
  VitalStatus? assessment, {
  required bool hasReading,
}) => !hasReading && assessment?.label != l10n.statusNoData
    ? VitalStatus(icon: Icons.remove_circle_outline, label: l10n.statusNoData)
    : null;

VitalStatus _pulseAssessmentUnavailable(
  AppLocalizations l10n,
  OverviewController controller,
) =>
    _resultNotice(
      l10n,
      controller.status,
      evaluation: true,
      previousAtUtc: controller.snapshot?.evaluatedAtUtc,
    ) ??
    VitalStatus(
      icon: Icons.info_outline,
      label: l10n.navEvaluationNotForReading,
      shortLabel: l10n.vitalEvaluationUnmatched,
    );

VitalStatus _pulseAssessment(
  AppLocalizations l10n,
  PulseEvaluation evaluation,
) {
  final status = PulseFormat.pulseStatus(l10n, evaluation);
  return VitalStatus(
    icon: status.icon,
    label: status.label,
    tone: status.tone,
    shortLabel: _shortAssessment(
      l10n,
      evaluation.status,
      evaluation.reason,
      evaluation.historyCount,
      evaluation.historyNeeded,
    ),
  );
}

VitalStatus? _recordAssessment(
  AppLocalizations l10n,
  HealthEvaluation? evaluation,
  ContextReading? context,
) {
  if (evaluation == null) {
    return context == null
        ? null
        : VitalStatus(
            icon: Icons.info_outline,
            label: l10n.statusContextOnly,
            shortLabel: l10n.vitalContextShort,
          );
  }
  final (tone, icon) = switch (evaluation.status) {
    EvaluationStatus.stable => (PulsysTone.ok, Icons.check_circle_outline),
    EvaluationStatus.change => (PulsysTone.warn, Icons.warning_amber_rounded),
    EvaluationStatus.alarm => (PulsysTone.alarm, Icons.error_outline),
    EvaluationStatus.notEvaluated => (
      PulsysTone.neutral,
      _notEvaluatedIcon(evaluation.reason),
    ),
  };
  return VitalStatus(
    icon: icon,
    label: healthEvaluationLabel(l10n, evaluation),
    tone: tone,
    shortLabel: _shortAssessment(
      l10n,
      evaluation.status,
      evaluation.reason,
      evaluation.historyCount,
      evaluation.historyNeeded,
    ),
  );
}

String? _shortAssessment(
  AppLocalizations l10n,
  EvaluationStatus status,
  NotEvaluatedReason? reason,
  int historyCount,
  int historyNeeded,
) => switch ((status, reason)) {
  (EvaluationStatus.notEvaluated, NotEvaluatedReason.tooFewData) =>
    l10n.vitalHistoryShort(historyCount, historyNeeded),
  (EvaluationStatus.notEvaluated, NotEvaluatedReason.notApplicable) =>
    l10n.vitalContextShort,
  _ => null,
};

IconData _notEvaluatedIcon(NotEvaluatedReason? reason) => switch (reason) {
  NotEvaluatedReason.stale => Icons.schedule,
  NotEvaluatedReason.tooFewData => Icons.bar_chart,
  NotEvaluatedReason.notApplicable => Icons.info_outline,
  NotEvaluatedReason.noData || null => Icons.remove_circle_outline,
};

VitalStatus? _resultNotice<T>(
  AppLocalizations l10n,
  OverviewResult<T> result, {
  bool evaluation = false,
  DateTime? previousAtUtc,
}) {
  final label = overviewResultNotice(
    l10n,
    result,
    evaluation ? l10n.navEvaluation : l10n.navReadings,
    previousAtUtc: previousAtUtc,
  );
  if (label == null) return null;
  final (icon, shortLabel) = switch (result) {
    OverviewPrevious<T>() => (
      Icons.history,
      evaluation ? l10n.vitalEvaluationPrevious : l10n.vitalReadingsPrevious,
    ),
    OverviewFailure<T>() => (
      Icons.sync_problem,
      evaluation ? l10n.vitalEvaluationFailed : l10n.vitalReadingsFailed,
    ),
    OverviewLoading<T>() || OverviewCurrent<T>() => (
      Icons.schedule,
      evaluation ? l10n.vitalEvaluationLoading : l10n.vitalReadingsLoading,
    ),
  };
  return VitalStatus(icon: icon, label: label, shortLabel: shortLabel);
}
