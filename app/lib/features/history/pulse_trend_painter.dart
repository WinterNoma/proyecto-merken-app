import 'package:flutter/widgets.dart';

import '../../design/tokens/colors.dart';
import 'history_plot_grid.dart';
import 'pulse_trend.dart';

class PulseTrendPainter extends CustomPainter {
  const PulseTrendPainter({required this.trend});

  final PulseTrend trend;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = HistoryPlotGrid(
      size,
      start: trend.startUtc,
      end: trend.endUtc,
      minimum: trend.minimumBpm.value,
      maximum: trend.maximumBpm.value,
    );
    if (!grid.hasSpace) return;
    grid.paintGuides(canvas);
    if (trend.sourceCount == trend.points.length) {
      grid.paintConnections(
        canvas,
        <({DateTime at, double? value, bool isDemo})>[
          for (final point in trend.points)
            (
              at: point.measuredAtUtc,
              value: hasManualHistorySource(point.source)
                  ? point.bpm.value
                  : null,
              isDemo: point.isDemo,
            ),
        ],
        PulsysColors.accent,
      );
    }
    final marker = Paint()..color = PulsysColors.accent;
    for (final point in trend.points) {
      canvas.drawCircle(
        grid.position(point.measuredAtUtc, point.bpm.value),
        HistoryPlotGrid.pointRadius,
        marker,
      );
    }
  }

  @override
  bool shouldRepaint(covariant PulseTrendPainter oldDelegate) =>
      oldDelegate.trend != trend;
}
