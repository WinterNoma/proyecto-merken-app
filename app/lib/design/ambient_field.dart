import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'tokens/colors.dart';

final class AmbientMotion extends ChangeNotifier {
  double _phase = 0;
  double _response = 0;
  double _zoneAge = 2;
  Offset? _zone;
  bool _pressed = false;

  bool get _reacting =>
      _pressed || _response > .01 || _zone != null && _zoneAge < 2;

  void press() => _pressed = true;
  void release() => _pressed = false;
  void selectZone(Offset location) {
    _zone = location;
    _zoneAge = 0;
  }

  void _pause() {
    _pressed = false;
    _response = 0;
    _zone = null;
  }

  void _step(double seconds) {
    final target = _pressed ? 1.0 : 0.0;
    _response += (target - _response) * (1 - math.exp(-seconds * 3));
    _zoneAge = math.min(2, _zoneAge + seconds);
    _phase = (_phase + seconds * (1 + _response * 1.4)) % (200 * math.pi);
    notifyListeners();
  }
}

class AmbientField extends StatefulWidget {
  const AmbientField({super.key, required this.motion, required this.visible});

  final AmbientMotion motion;
  final bool visible;

  @override
  State<AmbientField> createState() => _AmbientFieldState();
}

class _AmbientFieldState extends State<AmbientField>
    with WidgetsBindingObserver {
  static const _interval = Duration(milliseconds: 34);
  static const _restingTicks = 3;
  int _lastFrameTick = 0;
  Timer? _timer;
  bool _foreground =
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool _canAnimate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _canAnimate =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    _syncTimer();
  }

  @override
  void didUpdateWidget(AmbientField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncTimer();
  }

  void _syncTimer() {
    if (!_foreground || !_canAnimate || !widget.visible) {
      _timer?.cancel();
      _timer = null;
      _lastFrameTick = 0;
      widget.motion._pause();
      return;
    }
    _timer ??= Timer.periodic(_interval, _animate);
  }

  void _animate(Timer timer) {
    final elapsedTicks = timer.tick - _lastFrameTick;
    if (!widget.motion._reacting && elapsedTicks < _restingTicks) return;
    _lastFrameTick = timer.tick;
    widget.motion._step(
      elapsedTicks * _interval.inMilliseconds / Duration.millisecondsPerSecond,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _FieldPainter(widget.motion),
      willChange: _timer != null,
    ),
  );
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.motion) : super(repaint: motion);

  final AmbientMotion motion;
  static final _particles = _scatter();

  static List<_Particle> _scatter() {
    final random = math.Random(7921);
    return List.generate(
      56,
      (_) => _Particle(
        x: random.nextDouble(),
        y: random.nextDouble(),
        phase: random.nextDouble() * math.pi * 2,
        radius: .55 + random.nextDouble() * .86,
        speed: (random.nextInt(5) + 4) / 100,
      ),
      growable: false,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final time = motion._phase;
    final held = motion._response;
    final impulse = math.sin(motion._zoneAge * math.pi / 2);
    final target = Offset(size.width / 2, size.height * .81);
    for (final dot in _particles) {
      final angle = dot.phase + time * dot.speed;
      final orbit = Offset(math.cos(angle), math.sin(angle));
      final center = Offset(dot.x * size.width, dot.y * size.height);
      final selection = switch (motion._zone) {
        final zone? =>
          impulse * (1 - (zone - center).distance / 164).clamp(0, 1),
        null => 0.0,
      };
      final position = center + orbit * (14 + 12 * selection);
      final local = 1 - ((target - position).distance / 224).clamp(0.0, 1.0);
      final drift =
          (target - position) * .32 + Offset(orbit.dy, -orbit.dx) * 24;
      final point = position + drift * (held * local);
      final opacity =
          .105 + .036 * orbit.dy + .05 * selection + .18 * held * local;
      paint.color = PulsysColors.silver.withValues(alpha: opacity);
      canvas.drawCircle(point, dot.radius, paint);
    }
  }

  @override
  bool shouldRepaint(_FieldPainter oldDelegate) => oldDelegate.motion != motion;
}

class _Particle {
  const _Particle({
    required this.x,
    required this.y,
    required this.phase,
    required this.radius,
    required this.speed,
  });

  final double x;
  final double y;
  final double phase;
  final double radius;
  final double speed;
}
