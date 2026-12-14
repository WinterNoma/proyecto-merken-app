import 'package:material_ui/material_ui.dart';

import '../../design/indicator_icon.dart';
import '../../design/surface.dart';
import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../records/record_format.dart';
import 'overview_controller.dart';

class ContextStrip extends StatelessWidget {
  const ContextStrip({super.key, required this.result, required this.onRecord});

  final OverviewResult<ZoneSnapshot> result;
  final ValueChanged<Indicator> onRecord;

  HealthOverview? get overview => result.value?.overview;
  bool get _previous => result is OverviewPrevious<ZoneSnapshot>;

  String _emptyLabel(AppLocalizations l10n) => switch (result) {
    OverviewLoading<ZoneSnapshot>() => l10n.overviewLoading,
    OverviewFailure<ZoneSnapshot>() => l10n.overviewUnavailable,
    _ => l10n.statusNoData,
  };

  String _announce(AppLocalizations l10n, String name, String value) => [
    name,
    value,
    if (result.value?.isDemo ?? false) l10n.pulseDemoTag,
    if (_previous) l10n.overviewContextPrevious,
  ].join(', ');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!_previous) return _panel(l10n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.overviewContextPrevious,
            style: PulsysTypography.label,
          ),
        ),
        _panel(l10n),
      ],
    );
  }

  Widget _panel(AppLocalizations l10n) {
    final parts = <Widget>[
      _reading(l10n, Indicator.spaceRadiation, l10n.navRadiation),
      _reading(l10n, Indicator.distanceFromEarth, l10n.overviewEarth),
      _sync(l10n),
    ];
    return PulsysSurface(
      radius: PulsysRadii.lg,
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
      child: LayoutBuilder(
        builder: (context, limits) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          if (limits.maxWidth / scale < 314) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: parts,
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final part in parts) ...[
                  if (part != parts.first)
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      indent: 6,
                      endIndent: 6,
                      color: PulsysColors.glassEdge,
                    ),
                  Expanded(child: part),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _reading(AppLocalizations l10n, Indicator indicator, String title) {
    final value = overview?.contextFor(indicator)?.latestValue;
    final label = value == null ? _emptyLabel(l10n) : recordLabel(l10n, value);
    final amount = value == null ? null : recordAmount(value);
    return Semantics(
      label: _announce(l10n, indicatorLabel(l10n, indicator), label),
      button: true,
      excludeSemantics: true,
      onTap: () => onRecord(indicator),
      child: TextButton(
        key: ValueKey('overview-${indicator.name}'),
        onPressed: () => onRecord(indicator),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
          minimumSize: const Size.square(PulsysSpacing.minTarget),
        ),
        child: _ContextValue(
          icon: IndicatorIcon(indicator, size: 17),
          title: title,
          value: amount ?? label,
          unit: amount == null ? null : label.substring(amount.length),
        ),
      ),
    );
  }

  Widget _sync(AppLocalizations l10n) {
    final state = overview;
    final offline =
        state?.lastPushAtUtc == null && state?.lastPullAtUtc == null;
    final label = state == null
        ? _emptyLabel(l10n)
        : [
            if (offline) l10n.entryNoLink,
            if (!offline || state.pending > 0) l10n.entryCount(state.pending),
            if (state.failed > 0) l10n.entryFailed(state.failed),
          ].join(' · ');
    return Semantics(
      excludeSemantics: true,
      label: _announce(l10n, l10n.navSynchronization, label),
      child: _ContextValue(
        icon: const Icon(Icons.sync, size: 17),
        title: l10n.overviewSync,
        value: label,
      ),
    );
  }
}

class _ContextValue extends StatelessWidget {
  const _ContextValue({
    required this.icon,
    required this.title,
    required this.value,
    this.unit,
  });

  final Widget icon;
  final String title;
  final String value;
  final String? unit;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 2,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        spacing: PulsysSpacing.s1,
        children: [
          icon,
          Flexible(child: Text(title, style: PulsysTypography.smallLabel)),
        ],
      ),
      Text.rich(
        TextSpan(
          text: value,
          children: [
            if (unit != null)
              TextSpan(text: unit, style: PulsysTypography.smallLabel),
          ],
        ),
        textAlign: TextAlign.center,
        style: unit == null
            ? PulsysTypography.smallLabel.copyWith(
                color: PulsysColors.secondary,
              )
            : PulsysTypography.bodyStrong,
      ),
    ],
  );
}
