import 'package:material_ui/material_ui.dart';

import '../../design/indicator_icon.dart';
import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../records/record_format.dart';
import 'overview_controller.dart';
import 'vital_details.dart';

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
        ? pulseDetails(l10n, controller)
        : recordDetails(l10n, controller, indicator.indicator);
    final name = indicator.label(l10n);
    return _VitalCardButton(
      indicator: indicator.indicator,
      name: name,
      displayName: compact && indicator == VitalIndicator.temperature
          ? l10n.vitalTemperatureShort
          : name,
      details: details,
      onOpen: onOpen,
      compact: compact,
    );
  }
}

class _VitalCardButton extends StatelessWidget {
  const _VitalCardButton({
    super.key,
    required this.indicator,
    required this.name,
    required this.onOpen,
    this.displayName,
    this.details,
    this.compact = false,
  });

  final Indicator indicator;
  final String name;
  final String? displayName;
  final VitalDetails? details;
  final VoidCallback onOpen;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final extraSpace = ((MediaQuery.sizeOf(context).width - 360) / 60).clamp(
      0.0,
      1.0,
    );
    return Semantics(
      button: true,
      label: details?.semantics(l10n, name) ?? name,
      onTap: onOpen,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: compact ? 80 + extraSpace * 18 : PulsysSpacing.minTarget,
        ),
        child: PulsysSurface(
          radius: compact ? 15 : PulsysRadii.lg,
          padding: EdgeInsets.all(
            compact ? 6 + extraSpace * 4 : PulsysSpacing.s3,
          ),
          onTap: onOpen,
          elevated: compact,
          tone: _emphasis,
          child: compact ? _metricContent(l10n) : _historyContent(l10n),
        ),
      ),
    );
  }

  PulsysTone? get _emphasis {
    if (details?.readingNotice != null) return null;
    return switch (details?.assessment?.tone) {
      PulsysTone.warn => PulsysTone.warn,
      PulsysTone.alarm => PulsysTone.alarm,
      _ => null,
    };
  }

  Widget _metricContent(AppLocalizations l10n) => Column(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: PulsysSpacing.s1,
    children: <Widget>[
      Row(
        spacing: PulsysSpacing.s1,
        children: <Widget>[
          IndicatorIcon(indicator, size: 17),
          Expanded(
            child: Text(
              displayName ?? name,
              style: PulsysTypography.smallLabel,
            ),
          ),
        ],
      ),
      _MetricValue(
        reading: details?.reading,
        pressure: indicator == Indicator.bloodPressure,
      ),
      ..._statusWidgets(l10n),
    ],
  );

  Widget _historyContent(AppLocalizations l10n) => Row(
    spacing: PulsysSpacing.s2,
    children: <Widget>[
      IndicatorIcon(indicator),
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: PulsysSpacing.s1,
          children: <Widget>[
            Wrap(
              spacing: PulsysSpacing.s3,
              runSpacing: PulsysSpacing.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(name, style: PulsysTypography.bodyStrong),
                if (details?.reading case final reading?)
                  _MetricValue(reading: reading, history: true),
              ],
            ),
            ..._statusWidgets(l10n),
            if (details?.source case final source?)
              Text(
                l10n.profileRow(l10n.recordHistorySource, source),
                style: PulsysTypography.caption,
              ),
          ],
        ),
      ),
      const Icon(Icons.chevron_right, size: 19, color: PulsysColors.textMuted),
    ],
  );

  List<Widget> _statusWidgets(AppLocalizations l10n) => <Widget>[
    for (final status in details?.statuses ?? const <VitalStatus>[])
      _status(status),
    if (details?.showDemo == true)
      _status(
        VitalStatus(icon: Icons.science_outlined, label: l10n.pulseDemoTag),
      ),
  ];

  Widget _status(VitalStatus status) {
    if (!compact) {
      return PulsysStatus(
        tone: status.tone,
        label: status.label,
        icon: status.icon,
      );
    }
    final color = PulsysToneColors.forTone(status.tone).foreground;
    return Row(
      spacing: 2,
      children: <Widget>[
        Icon(status.icon, size: 12, color: color),
        Flexible(
          child: Text(
            status.shortLabel ?? status.label,
            style: PulsysTypography.smallLabel.copyWith(
              color: color,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricValue extends StatelessWidget {
  const _MetricValue({
    required this.reading,
    this.history = false,
    this.pressure = false,
  });

  final VitalReading? reading;
  final bool history;
  final bool pressure;

  @override
  Widget build(BuildContext context) {
    final value = reading;
    if (value == null) {
      return Text(
        '—',
        style: PulsysTypography.metric.copyWith(color: PulsysColors.textMuted),
      );
    }
    return Text.rich(
      TextSpan(
        // A soft break after the slash keeps each pressure number together.
        text: pressure
            ? value.amount.replaceFirst('/', '/\u200B')
            : value.amount,
        semanticsLabel: pressure ? value.amount : null,
        children: <TextSpan>[
          TextSpan(
            text: value.suffix,
            style: PulsysTypography.smallLabel.copyWith(
              color: PulsysColors.textMuted,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
      style: _valueStyle,
    );
  }

  TextStyle get _valueStyle {
    if (history) return PulsysTypography.dataBody;
    if (pressure) return PulsysTypography.metric.copyWith(fontSize: 21);
    return PulsysTypography.metric;
  }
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
    return Column(
      key: const ValueKey<String>('history-indicators'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: <Widget>[
        Text(l10n.historyIndicators, style: PulsysTypography.componentHeading),
        _row(VitalIndicator.pulse),
        _PulseHistoryLink(
          key: const ValueKey<String>('history-heartRate-detail'),
          onOpen: () => onOpenHistory(Indicator.heartRate),
        ),
        for (final indicator in VitalIndicator.values.skip(1)) _row(indicator),
        for (final indicator in const <Indicator>[
          Indicator.spaceRadiation,
          Indicator.distanceFromEarth,
          Indicator.symptom,
        ])
          _VitalCardButton(
            key: ValueKey<String>('history-${indicator.name}-detail'),
            indicator: indicator,
            name: indicatorLabel(l10n, indicator),
            details: indicator == Indicator.symptom
                ? null
                : recordDetails(l10n, controller, indicator),
            onOpen: () => onOpenHistory(indicator),
          ),
      ],
    );
  }

  Widget _row(VitalIndicator indicator) => VitalCard(
    key: ValueKey<String>('history-${indicator.name}-card'),
    indicator: indicator,
    controller: controller,
    onOpen: indicator == VitalIndicator.pulse
        ? onOpenPulse
        : () => onOpenHistory(indicator.indicator),
  );
}

class _PulseHistoryLink extends StatelessWidget {
  const _PulseHistoryLink({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return OutlinedButton(
      onPressed: onOpen,
      child: Row(
        spacing: PulsysSpacing.s2,
        children: <Widget>[
          const Icon(Icons.history, size: 19),
          Expanded(child: Text(l10n.pulseHistoryHeading)),
          const Icon(Icons.chevron_right, size: 19),
        ],
      ),
    );
  }
}
