import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/colors.dart';
import '../../../design/tokens/spacing.dart';
import '../../../design/tokens/typography.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../records/record_format.dart';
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PulsysSpacing.s4),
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
            if (trend.hasDemoReadings)
              Semantics(
                key: const ValueKey<String>('record-history-demo-notice'),
                container: true,
                liveRegion: true,
                label: l10n.historyDemoNotice,
                excludeSemantics: true,
                child: Text(
                  l10n.historyDemoNotice,
                  style: PulsysTypography.caption,
                ),
              ),
            if (trend.sourceCount > trend.points.length)
              Text(
                l10n.recordHistoryTrendSample(
                  trend.points.length,
                  trend.sourceCount,
                ),
              ),
            if (trend.hasSecondary) _PressureLegend(l10n: l10n),
            Text(scale, style: PulsysTypography.dataCaption),
            Semantics(
              image: true,
              label: l10n.recordHistoryPlotDescription,
              child: CustomPaint(
                key: const ValueKey<String>('record-history-plot'),
                painter: RecordHistoryPainter(trend),
                size: const Size(double.infinity, 144),
              ),
            ),
            Text(l10n.historyTimeAxis, style: PulsysTypography.label),
            Text(utcLabel(trend.startUtc), style: PulsysTypography.dataCaption),
            if (trend.startUtc != trend.endUtc)
              Text(
                utcLabel(trend.endUtc),
                style: PulsysTypography.dataCaption,
                textAlign: TextAlign.end,
              ),
          ],
        ),
      ),
    );
  }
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
      _item(l10n.recordHistoryDiastolic, Icons.square, PulsysColors.text),
    ],
  );

  Widget _item(String label, IconData marker, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Icon(marker, size: 10, color: color),
      const SizedBox(width: PulsysSpacing.s2),
      Flexible(child: Text(label, style: PulsysTypography.label)),
    ],
  );
}

class RecordHistoryPainter extends CustomPainter {
  const RecordHistoryPainter(this.trend);

  static const double _markerRadius = 3;
  final RecordHistoryTrend trend;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide <= 2 * _markerRadius) return;
    final plot = (Offset.zero & size).deflate(_markerRadius);
    final guide = Paint()
      ..color = PulsysColors.divider
      ..strokeWidth = PulsysBorders.control;
    canvas.drawLine(plot.centerLeft, plot.centerRight, guide);
    if (trend.minimum != trend.maximum) {
      canvas.drawLine(plot.topLeft, plot.topRight, guide);
      canvas.drawLine(plot.bottomLeft, plot.bottomRight, guide);
    }
    _drawSeries(canvas, plot, secondary: false);
    if (trend.hasSecondary) _drawSeries(canvas, plot, secondary: true);
  }

  void _drawSeries(Canvas canvas, Rect plot, {required bool secondary}) {
    final markers = <Offset>[
      for (final point in trend.points)
        _position(
          plot,
          point.measuredAtUtc,
          secondary
              ? point.values.secondary ?? point.values.primary
              : point.values.primary,
        ),
    ];
    final color = secondary ? PulsysColors.text : PulsysColors.accent;
    if (markers.length > 1) {
      canvas.drawPath(
        Path()..addPolygon(markers, false),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
    }
    final markerPaint = Paint()..color = color;
    for (final marker in markers) {
      if (secondary) {
        canvas.drawRect(
          Rect.fromCircle(center: marker, radius: _markerRadius),
          markerPaint,
        );
      } else {
        canvas.drawCircle(marker, _markerRadius, markerPaint);
      }
    }
  }

  Offset _position(Rect plot, DateTime time, double value) {
    final durationMs = trend.endUtc.difference(trend.startUtc).inMilliseconds;
    final elapsedMs = time.difference(trend.startUtc).inMilliseconds;
    final valueRange = trend.maximum - trend.minimum;
    final x = durationMs == 0 ? 0.5 : elapsedMs / durationMs;
    final y = valueRange == 0 ? 0.5 : (value - trend.minimum) / valueRange;
    return Offset(plot.left + plot.width * x, plot.bottom - plot.height * y);
  }

  @override
  bool shouldRepaint(covariant RecordHistoryPainter oldDelegate) =>
      oldDelegate.trend != trend;
}
