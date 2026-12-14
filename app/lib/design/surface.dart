import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'tokens/colors.dart';
import 'tokens/spacing.dart';
import 'tokens/typography.dart';

class PulsysRefreshCover extends StatelessWidget {
  const PulsysRefreshCover({
    super.key,
    required this.updating,
    required this.label,
    required this.child,
  });

  final bool updating;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Visibility(
        visible: !updating,
        maintainState: true,
        maintainAnimation: true,
        maintainSize: true,
        child: child,
      ),
      if (updating)
        Center(
          child: Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.all(PulsysSpacing.s3),
              child: Text(label, textAlign: TextAlign.center),
            ),
          ),
        ),
    ],
  );
}

class PulsysSurface extends StatelessWidget {
  const PulsysSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(PulsysSpacing.s4),
    this.radius = 20,
    this.onTap,
    this.tone,
    this.elevated = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final PulsysTone? tone;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final colors = switch (tone) {
      final tone? => PulsysToneColors.forTone(tone),
      null => null,
    };
    final corners = BorderRadius.circular(radius);
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        gradient: _glass(colors),
      ),
      child: CustomPaint(
        foregroundPainter: _Rim(
          radius: radius,
          rule: colors?.foreground,
          interactive: onTap != null,
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
    final action = onTap;
    if (action == null) return panel;
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: PulsysSpacing.minTarget,
        minHeight: PulsysSpacing.minTarget,
      ),
      child: _SurfaceButton(corners: corners, onTap: action, child: panel),
    );
  }

  LinearGradient _glass(PulsysToneColors? colors) {
    final light = elevated ? PulsysColors.glassRaised : PulsysColors.glassLight;
    return LinearGradient(
      begin: const Alignment(-.85, -1),
      end: const Alignment(.9, .85),
      colors: [
        if (colors == null)
          light
        else
          Color.alphaBlend(
            colors.foreground.withValues(alpha: .09),
            colors.background,
          ),
        colors?.background ?? PulsysColors.glassShade,
      ],
    );
  }
}

class _SurfaceButton extends StatefulWidget {
  const _SurfaceButton({
    required this.corners,
    required this.onTap,
    required this.child,
  });

  final BorderRadius corners;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_SurfaceButton> createState() => _SurfaceButtonState();
}

class _SurfaceButtonState extends State<_SurfaceButton> {
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: widget.corners,
        border: _focused || _pressed
            ? Border.all(
                color: _pressed ? PulsysColors.silver : PulsysColors.focus,
                width: PulsysBorders.focus,
              )
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: widget.corners,
          onFocusChange: (value) => setState(() => _focused = value),
          onHighlightChanged: (value) => setState(() => _pressed = value),
          onTap: widget.onTap,
          child: widget.child,
        ),
      ),
    ),
  );
}

class _Rim extends CustomPainter {
  const _Rim({
    required this.radius,
    required this.rule,
    required this.interactive,
  });

  final double radius;
  final Color? rule;
  final bool interactive;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = (Offset.zero & size).deflate(.5);
    final bounds = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final edge = interactive ? PulsysColors.border : PulsysColors.glassEdge;
    final glint = interactive
        ? PulsysColors.neutral
        : PulsysColors.glassReflection;
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [glint, edge, edge],
        stops: const [0, .38, 1],
      ).createShader(rect);
    canvas.drawRRect(bounds, rim);
    if (rule case final ink?) {
      final inset = radius.clamp(0.0, size.height / 4);
      canvas.drawLine(
        Offset(1.5, inset),
        Offset(1.5, size.height - inset),
        Paint()
          ..color = ink
          ..strokeCap = StrokeCap.round
          ..strokeWidth = PulsysBorders.statusRule,
      );
    }
  }

  @override
  bool shouldRepaint(_Rim oldDelegate) =>
      oldDelegate.interactive != interactive ||
      oldDelegate.rule != rule ||
      oldDelegate.radius != radius;
}

class PulsysStatus extends StatelessWidget {
  const PulsysStatus({
    super.key,
    required this.tone,
    required this.label,
    this.icon,
    this.compact = false,
  });

  final PulsysTone tone;
  final String label;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = PulsysToneColors.forTone(tone).foreground;
    final symbol =
        icon ??
        switch (tone) {
          PulsysTone.ok => Icons.check_circle_outline,
          PulsysTone.warn => Icons.warning_amber_rounded,
          PulsysTone.alarm => Icons.report_gmailerrorred_outlined,
          PulsysTone.neutral => Icons.remove_circle_outline,
        };
    final style = compact
        ? PulsysTypography.smallLabel
        : PulsysTypography.label;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: compact ? PulsysSpacing.s1 : PulsysSpacing.s2,
        children: [
          Icon(
            symbol,
            color: color,
            size: compact ? 16 : PulsysSpacing.iconSize,
          ),
          Flexible(
            child: Text(label, style: style.copyWith(color: color)),
          ),
        ],
      ),
    );
  }
}
