import 'package:material_ui/material_ui.dart';

import 'tokens/colors.dart';

class PulsysFrame extends StatelessWidget {
  const PulsysFrame({super.key, required this.body, this.appBar, this.ambient});

  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? ambient;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ExcludeSemantics(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(painter: _CarbonLight(), isComplex: true),
          ),
        ),
      ),
      if (ambient case final layer?)
        IgnorePointer(child: ExcludeSemantics(child: layer)),
      Scaffold(backgroundColor: Colors.transparent, appBar: appBar, body: body),
    ],
  );
}

class _CarbonLight extends CustomPainter {
  const _CarbonLight();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final screen = Offset.zero & size;
    canvas.drawRect(
      screen,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF15181B),
            PulsysColors.bg,
            Color(0xFF090C10),
            Color(0xFF14181B),
          ],
          stops: [0, .36, .72, 1],
        ).createShader(screen),
    );
    canvas.save();
    canvas.clipRect(screen);
    canvas.scale(size.width, size.height);
    _fold(canvas, const Offset(.27, -.23), .93, .50, -.29);
    _fold(canvas, const Offset(.63, .33), 1.22, .58, -.43);
    _fold(canvas, const Offset(.53, .37), .88, .56, .22);
    _pool(canvas, const Offset(1, .14), .77, .49);
    _pool(canvas, const Offset(.3, .86), .81, .42);
    canvas.restore();
  }

  void _fold(
    Canvas canvas,
    Offset center,
    double width,
    double height,
    double angle,
  ) {
    const transparent = Color(0x00C8D3DE);
    const silk = RadialGradient(
      radius: .5,
      colors: [
        transparent,
        Color(0x044D5961),
        Color(0x11B4BDC5),
        Color(0x15465159),
        transparent,
      ],
      stops: [.72, .81, .88, .93, 1],
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.scale(width * 2, height * 2);
    const unit = Rect.fromLTWH(-.5, -.5, 1, 1);
    canvas.drawRect(unit, Paint()..shader = silk.createShader(unit));
    canvas.restore();
  }

  void _pool(Canvas canvas, Offset center, double width, double height) {
    const glow = RadialGradient(colors: [Color(0x1D89949E), Color(0x007A858F)]);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(width, height);
    const area = Rect.fromLTWH(-1, -1, 2, 2);
    canvas.drawRect(area, Paint()..shader = glow.createShader(area));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CarbonLight oldDelegate) => false;
}
