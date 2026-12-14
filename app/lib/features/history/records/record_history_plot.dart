import 'package:material_ui/material_ui.dart';

import '../../../design/surface.dart';
import '../../../design/tokens/colors.dart';
import '../../../design/tokens/spacing.dart';
import '../../../design/tokens/typography.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../records/record_format.dart';
import '../history_plot_grid.dart';
import '../history_plot_readout.dart';
import 'record_history_trend.dart';

class RecordHistoryPlot extends StatelessWidget {
  const RecordHistoryPlot({
    super.key,
    required this.indicator,
    required this.trend,
  });

  final Indicator indicator;
  final RecordHistoryTrend trend;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final minimum = recordNumber(trend.minimum);
    final maximum = recordNumber(trend.maximum);
    final unit = indicatorUnit(l10n, indicator);
    final scale = minimum == maximum
        ? '$minimum $unit'.trim()
        : l10n.recordHistoryScale(minimum, maximum, unit).trim();
    return PulsysSurface(
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s2,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              l10n.recordHistoryTrend,
              style: PulsysTypography.componentHeading,
            ),
          ),
          if (trend.hasDemoReadings) _demoNotice(l10n),
          if (trend.sourceCount > trend.points.length)
            Text(
              l10n.recordHistoryTrendSample(
                trend.points.length,
                trend.sourceCount,
              ),
              style: PulsysTypography.caption,
            ),
          if (trend.hasSecondary) _PressureLegend(l10n: l10n),
          HistoryPlotReadout(
            scale: scale,
            start: utcLabel(trend.startUtc),
            end: utcLabel(trend.endUtc),
            plot: CustomPaint(
              key: const ValueKey<String>('record-history-plot'),
              painter: RecordHistoryPainter(trend),
              size: const Size(double.infinity, 152),
            ),
          ),
        ],
      ),
    );
  }

  Widget _demoNotice(AppLocalizations l10n) => Semantics(
    key: const ValueKey<String>('record-history-demo-notice'),
    container: true,
    liveRegion: true,
    label: l10n.historyDemoNotice,
    excludeSemantics: true,
    child: Row(
      spacing: PulsysSpacing.s2,
      children: <Widget>[
        const Icon(
          Icons.science_outlined,
          size: PulsysSpacing.iconSize,
          color: PulsysColors.textMuted,
        ),
        Expanded(
          child: Text(l10n.historyDemoNotice, style: PulsysTypography.caption),
        ),
      ],
    ),
  );
}

class _PressureLegend extends StatelessWidget {
  const _PressureLegend({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: PulsysSpacing.s4,
    runSpacing: PulsysSpacing.s2,
    children: <Widget>[
      _item(l10n.recordHistorySystolic, Icons.circle, PulsysColors.accent),
      _item(l10n.recordHistoryDiastolic, Icons.crop_square, PulsysColors.text),
    ],
  );

  Widget _item(String label, IconData marker, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: PulsysSpacing.s2,
    children: <Widget>[
      Icon(marker, size: PulsysSpacing.s3, color: color),
      Flexible(child: Text(label, style: PulsysTypography.label)),
    ],
  );
}

class RecordHistoryPainter extends CustomPainter {
  const RecordHistoryPainter(this.trend);

  final RecordHistoryTrend trend;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = HistoryPlotGrid(
      size,
      start: trend.startUtc,
      end: trend.endUtc,
      minimum: trend.minimum,
      maximum: trend.maximum,
    );
    if (!grid.hasSpace) return;
    grid.paintGuides(canvas);
    if (trend.sourceCount == trend.points.length) {
      _connections(canvas, grid, secondary: false);
      if (trend.hasSecondary) _connections(canvas, grid, secondary: true);
    }
    final primary = Paint()..color = PulsysColors.accent;
    final secondary = Paint()
      ..color = PulsysColors.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final point in trend.points) {
      final at = point.measuredAtUtc;
      canvas.drawCircle(
        grid.position(at, point.values.primary),
        HistoryPlotGrid.pointRadius,
        primary,
      );
      if (point.values.secondary case final value?) {
        canvas.drawRect(
          Rect.fromCircle(
            center: grid.position(at, value),
            radius: HistoryPlotGrid.pointRadius + 1,
          ),
          secondary,
        );
      }
    }
  }

  void _connections(
    Canvas canvas,
    HistoryPlotGrid grid, {
    required bool secondary,
  }) => grid.paintConnections(
    canvas,
    <({DateTime at, double? value, bool isDemo})>[
      for (final point in trend.points)
        (
          at: point.measuredAtUtc,
          value: hasManualHistorySource(point.source)
              ? (secondary ? point.values.secondary : point.values.primary)
              : null,
          isDemo: trend.hasDemoReadings,
        ),
    ],
    secondary ? PulsysColors.text : PulsysColors.accent,
  );

  @override
  bool shouldRepaint(covariant RecordHistoryPainter oldDelegate) =>
      oldDelegate.trend != trend;
}
