import 'package:material_ui/material_ui.dart';

import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../assistant/health_evaluation_evidence.dart'
    show healthEvaluationLabel;
import '../pulse/pulse_format.dart';
import '../records/record_format.dart';
import 'overview_controller.dart';
import 'status_summary.dart';

enum VitalIndicator {
  pulse,
  pressure,
  oxygen,
  mood,
  temperature,
  glucose,
  sleep,
  nutrition;

  Indicator get indicator => switch (this) {
    VitalIndicator.pulse => Indicator.heartRate,
    VitalIndicator.pressure => Indicator.bloodPressure,
    VitalIndicator.oxygen => Indicator.oxygenInBlood,
    VitalIndicator.mood => Indicator.mood,
    VitalIndicator.temperature => Indicator.bodyTemperature,
    VitalIndicator.glucose => Indicator.glucose,
    VitalIndicator.sleep => Indicator.sleep,
    VitalIndicator.nutrition => Indicator.nutrition,
  };

  String label(AppLocalizations l10n) => switch (this) {
    VitalIndicator.pulse => l10n.pulseScreenTitle,
    VitalIndicator.pressure => l10n.navPressure,
    VitalIndicator.oxygen => l10n.navOxygen,
    VitalIndicator.mood => l10n.navMood,
    VitalIndicator.temperature => l10n.navTemperature,
    VitalIndicator.glucose => l10n.navGlucose,
    VitalIndicator.sleep => l10n.navSleep,
    VitalIndicator.nutrition => l10n.navNutrition,
  };
}

class VitalCard extends StatelessWidget {
  const VitalCard({
    super.key,
    required this.indicator,
    required this.controller,
    required this.onOpen,
    this.compact = false,
  });

  final VitalIndicator indicator;
  final OverviewController controller;
  final VoidCallback onOpen;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final details = indicator == VitalIndicator.pulse
        ? _pulseDetails(l10n)
        : _recordDetails(
            l10n,
            controller,
            indicator.indicator,
            compact: compact,
          );
    return _VitalCardButton(
      name: indicator.label(l10n),
      details: details,
      onOpen: onOpen,
      compact: compact,
    );
  }

  _VitalCardDetails _pulseDetails(AppLocalizations l10n) {
    final reading = controller.latestPulse;
    final readingNotice = overviewResultNotice(
      l10n,
      controller.readings,
      l10n.navReadings,
      previousAtUtc: reading?.measuredAtUtc,
    );
    final evaluation = controller.currentPulseEvaluation;
    final evaluationNotice = overviewResultNotice(
      l10n,
      controller.status,
      l10n.navEvaluation,
      previousAtUtc: controller.snapshot?.evaluatedAtUtc,
    );
    return _VitalCardDetails(
      value: reading == null
          ? readingNotice ?? l10n.statusNoData
          : '${reading.bpm.format()} ${l10n.pulseBpmUnit}',
      readingNotice: reading?.isDemo == true
          ? [l10n.pulseDemoTag, ?readingNotice].join(' · ')
          : reading == null
          ? null
          : readingNotice,
      evaluationLabel: evaluation == null
          ? evaluationNotice ?? l10n.navEvaluationNotForReading
          : PulseFormat.pulseStatus(l10n, evaluation).label,
    );
  }
}

_VitalCardDetails _recordDetails(
  AppLocalizations l10n,
  OverviewController controller,
  Indicator indicator, {
  bool compact = false,
}) {
  final overview = controller.snapshot?.overview;
  if (overview == null) return _VitalCardDetails(value: l10n.statusNoData);

  final evaluation = overview.evaluationFor(indicator);
  final contextReading = overview.contextFor(indicator);
  final reading = evaluation?.latestValue ?? contextReading?.latestValue;
  final value = reading == null
      ? l10n.statusNoData
      : recordLabel(l10n, reading);
  final evaluationLabel = evaluation != null
      ? healthEvaluationLabel(l10n, evaluation)
      : contextReading == null
      ? null
      : l10n.statusContextOnly;
  return _VitalCardDetails(
    value: value,
    readingNotice:
        compact && controller.status is OverviewPrevious<ZoneSnapshot>
        ? l10n.entryPrevious
        : overviewResultNotice(
            l10n,
            controller.status,
            evaluation == null ? l10n.navReadings : l10n.navEvaluation,
            previousAtUtc: overview.evaluatedAtUtc,
          ),
    evaluationLabel: value == evaluationLabel ? null : evaluationLabel,
  );
}

class _VitalCardButton extends StatelessWidget {
  const _VitalCardButton({
    super.key,
    required this.name,
    required this.details,
    required this.onOpen,
    this.compact = false,
  });

  final String name;
  final _VitalCardDetails details;
  final VoidCallback onOpen;
  final bool compact;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: <String>[
      name,
      details.value,
      ?details.readingNotice,
      ?details.evaluationLabel,
    ].join(', '),
    excludeSemantics: true,
    onTap: onOpen,
    child: OutlinedButton(
      onPressed: onOpen,
      style: OutlinedButton.styleFrom(
        padding: EdgeInsets.zero,
        alignment: AlignmentDirectional.centerStart,
      ),
      child: _cardContent(),
    ),
  );

  Widget _cardContent() => Padding(
    padding: const EdgeInsets.all(PulsysSpacing.s2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          name,
          style: PulsysTypography.label,
          maxLines: compact ? 1 : null,
          overflow: compact ? TextOverflow.ellipsis : null,
        ),
        if (compact)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(details.value, style: PulsysTypography.dataCaption),
            ),
          )
        else
          Text(details.value, style: PulsysTypography.dataCaption),
        if (details.readingNotice case final notice?)
          Text(
            notice,
            style: PulsysTypography.caption,
            maxLines: compact ? 1 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
          ),
        if (details.evaluationLabel case final label?)
          Text(
            label,
            style: PulsysTypography.caption,
            maxLines: compact ? 1 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
          ),
      ],
    ),
  );
}

class _VitalCardDetails {
  const _VitalCardDetails({
    required this.value,
    this.readingNotice,
    this.evaluationLabel,
  });

  final String value;
  final String? readingNotice;
  final String? evaluationLabel;
}

class IndicatorList extends StatelessWidget {
  const IndicatorList({
    super.key,
    required this.controller,
    required this.onOpenPulse,
    required this.onOpenHistory,
  });

  final OverviewController controller;
  final VoidCallback onOpenPulse;
  final ValueChanged<Indicator> onOpenHistory;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pulse = controller.latestPulse;
    return Column(
      key: const ValueKey<String>('history-indicators'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.historyIndicators, style: PulsysTypography.componentHeading),
        for (final indicator in VitalIndicator.values) ...<Widget>[
          const SizedBox(height: PulsysSpacing.s2),
          VitalCard(
            indicator: indicator,
            key: ValueKey('history-${indicator.name}-card'),
            controller: controller,
            onOpen: indicator == VitalIndicator.pulse
                ? onOpenPulse
                : () => onOpenHistory(indicator.indicator),
          ),
          if (indicator == VitalIndicator.pulse) ...<Widget>[
            if (pulse != null)
              Text(
                PulseFormat.recordSource(l10n, pulse.source),
                style: PulsysTypography.caption,
              ),
            OutlinedButton(
              key: const ValueKey<String>('history-heartRate-detail'),
              onPressed: () => onOpenHistory(Indicator.heartRate),
              child: Text(l10n.pulseHistoryHeading),
            ),
          ],
        ],
        for (final indicator in const <Indicator>[
          Indicator.spaceRadiation,
          Indicator.distanceFromEarth,
        ]) ...<Widget>[
          const SizedBox(height: PulsysSpacing.s2),
          _VitalCardButton(
            key: ValueKey<String>('history-${indicator.name}-detail'),
            name: indicatorLabel(l10n, indicator),
            details: _recordDetails(l10n, controller, indicator),
            onOpen: () => onOpenHistory(indicator),
          ),
        ],
        const SizedBox(height: PulsysSpacing.s2),
        OutlinedButton(
          key: const ValueKey<String>('history-symptom-detail'),
          onPressed: () => onOpenHistory(Indicator.symptom),
          child: Text(indicatorLabel(l10n, Indicator.symptom)),
        ),
      ],
    );
  }
}
