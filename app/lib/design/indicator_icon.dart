import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../platform/pulsys_api.dart' show Indicator;
import 'tokens/colors.dart';

class IndicatorIcon extends StatelessWidget {
  const IndicatorIcon(
    this.indicator, {
    super.key,
    this.size = 20,
    this.color = PulsysColors.text,
  });

  final Indicator indicator;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _IndicatorPainter(indicator, color),
    ),
  );
}

class _IndicatorPainter extends CustomPainter {
  const _IndicatorPainter(this.indicator, this.color);

  static const double _drawingSize = 24;
  static const Offset _center = Offset(12, 12);

  final Indicator indicator;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final side = size.shortestSide;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(side / _drawingSize);
    switch (indicator) {
      case Indicator.heartRate:
        _drawHeart(canvas, stroke);
      case Indicator.bloodPressure:
        _drawGauge(canvas, stroke);
      case Indicator.bodyTemperature:
        _drawThermometer(canvas, stroke);
      case Indicator.glucose:
        _drawGlucose(canvas, stroke);
      case Indicator.sleep:
        _drawMoon(canvas, stroke);
      case Indicator.mood:
        _drawFace(canvas, stroke);
      case Indicator.oxygenInBlood:
        _drawDrop(canvas, stroke);
      case Indicator.spaceRadiation:
        _drawTrefoil(canvas, stroke);
      case Indicator.distanceFromEarth:
        _drawGlobe(canvas, stroke);
      case Indicator.nutrition:
        _drawUtensils(canvas, stroke);
      case Indicator.symptom:
        _drawSymptomBubble(canvas, stroke);
    }
    canvas.restore();
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(covariant _IndicatorPainter oldDelegate) =>
      indicator != oldDelegate.indicator || color != oldDelegate.color;

  void _drawHeart(Canvas canvas, Paint stroke) {
    final heart = Path()
      ..moveTo(12, 20)
      ..lineTo(4.6, 12.8)
      ..cubicTo(0, 8.2, 6.4, 1.1, 11, 5.4)
      ..lineTo(12, 6.4)
      ..lineTo(13, 5.4)
      ..cubicTo(17.6, 1.1, 24, 8.2, 19.4, 12.8)
      ..close();
    canvas.drawPath(heart, stroke);
  }

  void _drawGauge(Canvas canvas, Paint stroke) {
    const pivot = Offset(12, 13);
    canvas.drawArc(
      Rect.fromCircle(center: pivot, radius: 8.8),
      math.pi * 0.77,
      math.pi * 1.46,
      false,
      stroke,
    );
    canvas.drawLine(pivot, const Offset(16, 8.8), stroke);
    _drawDot(canvas, pivot, 1.3);
  }

  void _drawThermometer(Canvas canvas, Paint stroke) {
    final thermometer = Path()
      ..moveTo(9.8, 14.4)
      ..lineTo(9.8, 5.2)
      ..cubicTo(9.8, 2.3, 14.2, 2.3, 14.2, 5.2)
      ..lineTo(14.2, 14.4)
      ..cubicTo(17.5, 16.6, 16.3, 21, 12, 21)
      ..cubicTo(7.7, 21, 6.5, 16.6, 9.8, 14.4)
      ..close();
    canvas.drawPath(thermometer, stroke);
    const bulb = Offset(12, 17.6);
    canvas.drawLine(const Offset(12, 8), bulb, stroke);
    _drawDot(canvas, bulb, 1.15);
  }

  void _drawDrop(Canvas canvas, Paint stroke) {
    final drop = Path()
      ..moveTo(12, 3)
      ..cubicTo(9, 7.2, 5.2, 11.1, 5.2, 14.4)
      ..cubicTo(5.2, 18.3, 8.2, 21, 12, 21)
      ..cubicTo(15.8, 21, 18.8, 18.3, 18.8, 14.4)
      ..cubicTo(18.8, 11.1, 15, 7.2, 12, 3)
      ..close();
    canvas.drawPath(drop, stroke);
  }

  void _drawGlucose(Canvas canvas, Paint stroke) {
    _drawDrop(canvas, stroke);
    canvas.drawLine(const Offset(9.5, 14.2), const Offset(14.5, 14.2), stroke);
    canvas.drawLine(const Offset(12, 11.7), const Offset(12, 16.7), stroke);
  }

  void _drawMoon(Canvas canvas, Paint stroke) {
    final crescent = Path()
      ..moveTo(12.9, 3.1)
      ..cubicTo(6.8, 3.2, 3.3, 7.2, 3.3, 12.3)
      ..cubicTo(3.3, 17.4, 7.6, 21, 12.3, 21)
      ..cubicTo(16.4, 21, 19.6, 18.5, 20.8, 15)
      ..cubicTo(16.2, 17.1, 11.1, 13.7, 11.1, 8.7)
      ..cubicTo(11.1, 6.6, 11.7, 4.7, 12.9, 3.1)
      ..close();
    canvas.drawPath(crescent, stroke);
  }

  void _drawFace(Canvas canvas, Paint stroke) {
    canvas.drawCircle(_center, 9, stroke);
    _drawDot(canvas, const Offset(9, 10), 1.05);
    _drawDot(canvas, const Offset(15, 10), 1.05);
    final smile = Path()
      ..moveTo(8.4, 14.4)
      ..quadraticBezierTo(12, 18.5, 15.6, 14.4);
    canvas.drawPath(smile, stroke);
  }

  void _drawTrefoil(Canvas canvas, Paint stroke) {
    _drawDot(canvas, _center, 1.5);

    const halfSweep = math.pi * 0.15;
    final outer = Rect.fromCircle(center: Offset.zero, radius: 9.4);
    final inner = Rect.fromCircle(center: Offset.zero, radius: 4.7);
    final blade = Path()
      ..addArc(outer, math.pi / 2 - halfSweep, 2 * halfSweep)
      ..arcTo(inner, math.pi / 2 + halfSweep, -2 * halfSweep, false)
      ..close();

    canvas.save();
    canvas.translate(_center.dx, _center.dy);
    for (var index = 0; index < 3; index++) {
      canvas.drawPath(blade, stroke);
      canvas.rotate(2 * math.pi / 3);
    }
    canvas.restore();
  }

  void _drawGlobe(Canvas canvas, Paint stroke) {
    canvas.drawCircle(_center, 9, stroke);
    canvas.drawOval(
      Rect.fromCenter(center: _center, width: 8.4, height: 18),
      stroke,
    );
    canvas.drawLine(const Offset(3.6, 8.8), const Offset(20.4, 8.8), stroke);
    canvas.drawLine(const Offset(3.6, 15.2), const Offset(20.4, 15.2), stroke);
  }

  void _drawUtensils(Canvas canvas, Paint stroke) {
    final fork = Path()
      ..moveTo(4.5, 3.5)
      ..lineTo(4.5, 8.3)
      ..cubicTo(4.5, 12.3, 10.9, 12.3, 10.9, 8.3)
      ..lineTo(10.9, 3.5)
      ..moveTo(7.7, 3.5)
      ..lineTo(7.7, 20.5);
    final knife = Path()
      ..moveTo(19.5, 20.5)
      ..lineTo(19.5, 3.5)
      ..quadraticBezierTo(14.8, 5, 14.8, 12.8)
      ..lineTo(19.5, 12.8);
    canvas.drawPath(fork, stroke);
    canvas.drawPath(knife, stroke);
  }

  void _drawSymptomBubble(Canvas canvas, Paint stroke) {
    final bubble = Path()
      ..moveTo(6.4, 4.2)
      ..lineTo(17.6, 4.2)
      ..quadraticBezierTo(21.2, 4.2, 21.2, 7.8)
      ..lineTo(21.2, 13.9)
      ..quadraticBezierTo(21.2, 17.5, 17.6, 17.5)
      ..lineTo(10.1, 17.5)
      ..lineTo(5.8, 20.7)
      ..lineTo(5.8, 17.5)
      ..quadraticBezierTo(2.8, 17.1, 2.8, 13.9)
      ..lineTo(2.8, 7.8)
      ..quadraticBezierTo(2.8, 4.2, 6.4, 4.2)
      ..close();
    final pulse = Path()
      ..moveTo(6.7, 11.1)
      ..lineTo(9.3, 11.1)
      ..lineTo(11, 8.4)
      ..lineTo(13.2, 13.4)
      ..lineTo(14.6, 11.1)
      ..lineTo(17.3, 11.1);
    canvas.drawPath(bubble, stroke);
    canvas.drawPath(pulse, stroke);
  }

  void _drawDot(Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(center, radius, Paint()..color = color);
  }
}
