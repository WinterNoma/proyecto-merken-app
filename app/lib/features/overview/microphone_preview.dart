import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../design/ambient_field.dart';
import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';

class MicrophonePreview extends StatefulWidget {
  const MicrophonePreview({super.key, required this.motion});

  final AmbientMotion motion;

  @override
  State<MicrophonePreview> createState() => _MicrophonePreviewState();
}

class _MicrophonePreviewState extends State<MicrophonePreview>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final _shape = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
  );
  late final _halo = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4400),
  );
  Timer? _tapHint;
  bool _held = false;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion ||
        !TickerMode.valuesOf(context).enabled ||
        !(ModalRoute.isCurrentOf(context) ?? true)) {
      _reset();
    }
  }

  void _reset() {
    _clearHint();
    widget.motion.release();
    _held = false;
    _shape.reset();
    _halo.reset();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && (_held || _tapHint != null)) {
      setState(_reset);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clearHint();
    widget.motion.release();
    _shape.dispose();
    _halo.dispose();
    super.dispose();
  }

  void _clearHint() {
    _tapHint?.cancel();
    _tapHint = null;
  }

  void _press(TapDownDetails details) {
    _clearHint();
    _tapHint = Timer(const Duration(seconds: 1), () {
      setState(() => _tapHint = null);
    });
    setState(() => _held = true);
    if (_reduceMotion) return;
    widget.motion.press();
    _shape.forward();
    _halo.repeat(reverse: true);
  }

  void _cancel() {
    _clearHint();
    _release();
  }

  void _release() {
    if (!_held) return;
    setState(() => _held = false);
    widget.motion.release();
    _shape.reverse();
    _halo.stop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      key: const ValueKey('mic-preview'),
      label: l10n.overviewMicInfo,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _press,
        onTapUp: (_) => _release(),
        onTapCancel: _cancel,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: PulsysSpacing.s1,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 264),
              child: AnimatedBuilder(
                animation: _shape,
                builder: (context, _) => _Capsule(
                  t: Curves.easeInOut.transform(_shape.value),
                  glow: _halo,
                  label: l10n.entryVoiceUnavailable,
                ),
              ),
            ),
            Text(
              _held || _tapHint != null
                  ? l10n.overviewNoAudio
                  : l10n.overviewMicPreview,
              style: PulsysTypography.smallLabel.copyWith(
                color: PulsysColors.textMuted,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _Capsule extends StatelessWidget {
  const _Capsule({required this.t, required this.glow, required this.label});

  final double t;
  final Animation<double> glow;
  final String label;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    alignment: Alignment.center,
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: CustomPaint(painter: _CapsuleLight(t, glow)),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: PulsysSpacing.s2,
          children: [
            const SizedBox.square(dimension: 43),
            Flexible(
              child: Opacity(
                opacity: (1 - 4 * t).clamp(0.0, 1.0),
                child: Text(label, style: PulsysTypography.label),
              ),
            ),
          ],
        ),
      ),
      Positioned.fill(
        left: 6,
        right: 6,
        child: Align(alignment: Alignment(-1 + t, 0), child: const _MicDisc()),
      ),
    ],
  );
}

class _CapsuleLight extends CustomPainter {
  _CapsuleLight(this.t, this.glow) : super(repaint: glow);

  final double t;
  final Animation<double> glow;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final end = Rect.fromCenter(center: center, width: 55, height: 55);
    final bounds = Rect.lerp(Offset.zero & size, end, t) ?? end;
    final curve = RRect.fromRectAndRadius(
      bounds.deflate(.5),
      const Radius.circular(999),
    );
    canvas.drawRRect(curve, Paint()..shader = _glass.createShader(bounds));
    canvas.drawRRect(
      curve,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = PulsysColors.border,
    );
    if (t <= .6) return;
    final light = Curves.easeInOut.transform(glow.value);
    final intensity = (t - .6) / .4;
    for (final ring in [1, 2]) {
      final alpha = (.59 - ring * .16) * intensity;
      canvas.drawCircle(
        center,
        27 + ring * 3 + math.sin(light * math.pi / 2) * ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = PulsysColors.silver.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(_CapsuleLight oldDelegate) =>
      oldDelegate.t != t || oldDelegate.glow != glow;
}

const _glass = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xDD485059), PulsysColors.glassShade],
);

class _MicDisc extends StatelessWidget {
  const _MicDisc();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFFFFF), PulsysColors.silver, PulsysColors.neutral],
      ),
    ),
    child: SizedBox.square(
      dimension: 43,
      child: Icon(Icons.mic_none_rounded, color: PulsysColors.bg, size: 26),
    ),
  );
}
