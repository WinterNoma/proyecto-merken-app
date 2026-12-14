import 'package:flutter/painting.dart';

import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../platform/pulsys_api.dart' show RecordSource;

bool hasManualHistorySource(RecordSource source) => switch (source) {
  RecordSource.form || RecordSource.text || RecordSource.voice => true,
  _ => false,
};

final class HistoryPlotGrid {
  HistoryPlotGrid(
    Size size, {
    required DateTime start,
    required DateTime end,
    required double minimum,
    required double maximum,
  }) : _bounds = (Offset.zero & size).deflate(PulsysSpacing.s3),
       _start = start,
       _minimum = minimum,
       _durationUs = end.difference(start).inMicroseconds,
       _valueRange = maximum - minimum;

  static const double pointRadius = 3.5;

  final Rect _bounds;
  final DateTime _start;
  final double _minimum;
  final int _durationUs;
  final double _valueRange;

  bool get hasSpace => !_bounds.isEmpty;

  Offset position(DateTime at, double value) {
    final elapsedUs = at.difference(_start).inMicroseconds;
    final x = _durationUs == 0 ? 0.5 : elapsedUs / _durationUs;
    final y = _valueRange == 0 ? 0.5 : (value - _minimum) / _valueRange;
    return Offset(
      _bounds.left + _bounds.width * x,
      _bounds.bottom - _bounds.height * y,
    );
  }

  void paintGuides(Canvas canvas) {
    final guide = Paint()..strokeWidth = PulsysBorders.control;
    guide.color = PulsysColors.textMuted.withValues(alpha: 0.25);
    canvas.drawLine(_bounds.centerLeft, _bounds.centerRight, guide);
    if (_valueRange != 0) {
      canvas.drawLine(_bounds.topLeft, _bounds.topRight, guide);
      canvas.drawLine(_bounds.bottomLeft, _bounds.bottomRight, guide);
    }
    guide.color = PulsysColors.textMuted.withValues(alpha: 0.47);
    if (_durationUs == 0) {
      canvas.drawLine(_bounds.topCenter, _bounds.bottomCenter, guide);
    } else {
      canvas.drawLine(_bounds.topLeft, _bounds.bottomLeft, guide);
      canvas.drawLine(_bounds.topRight, _bounds.bottomRight, guide);
    }
  }

  void paintConnections(
    Canvas canvas,
    Iterable<({DateTime at, double? value, bool isDemo})> samples,
    Color color,
  ) {
    final path = Path();
    ({DateTime at, bool isDemo})? previous;
    var hasSegment = false;
    for (final sample in samples) {
      final value = sample.value;
      if (value == null) {
        previous = null;
        continue;
      }
      final center = position(sample.at, value);
      if (previous != null &&
          previous.isDemo == sample.isDemo &&
          sample.at.isAfter(previous.at)) {
        path.lineTo(center.dx, center.dy);
        hasSegment = true;
      } else {
        path.moveTo(center.dx, center.dy);
      }
      previous = (at: sample.at, isDemo: sample.isDemo);
    }
    if (hasSegment) {
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.76)
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke,
      );
    }
  }
}
