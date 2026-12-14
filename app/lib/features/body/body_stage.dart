import 'dart:collection';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/tokens/spacing.dart';

class BodyStage extends StatelessWidget {
  const BodyStage({
    super.key,
    this.leading,
    this.trailing,
    this.fullWidth = false,
    required this.child,
  });

  final List<Widget>? leading;
  final List<Widget>? trailing;
  final bool fullWidth;
  final Widget child;

  static const _cardGap = 5.0;

  @override
  Widget build(BuildContext context) => PulsysSurface(
    padding: const EdgeInsets.all(PulsysSpacing.s1),
    radius: PulsysRadii.panel,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final start = leading ?? const <Widget>[];
        final end = trailing ?? const <Widget>[];
        final width = constraints.maxWidth;
        if (start.isEmpty && end.isEmpty) return child;
        final labelSize = MediaQuery.textScalerOf(context).scale(15);
        if (!fullWidth && width >= 324 && labelSize <= 18) {
          final centerWidth = (144 + (width - 328) * .32).clamp(144.0, 164.0);
          return Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(width: centerWidth, child: child),
              _cardRows(start, end, centerWidth: centerWidth),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            child,
            const SizedBox(height: PulsysSpacing.s2),
            if (width / (labelSize / 15) >= 200)
              _cardRows(start, end, centerWidth: _cardGap)
            else
              _singleColumn(start, end),
          ],
        );
      },
    ),
  );

  Widget _cardRows(
    List<Widget> start,
    List<Widget> end, {
    required double centerWidth,
  }) => Column(
    children: [
      for (var i = 0; i < math.max(start.length, end.length); i++) ...[
        if (i > 0) const SizedBox(height: _cardGap),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: start.elementAtOrNull(i) ?? const SizedBox.shrink(),
              ),
              SizedBox(width: centerWidth),
              Expanded(
                child: end.elementAtOrNull(i) ?? const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ],
    ],
  );

  Widget _singleColumn(List<Widget> start, List<Widget> end) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: _cardGap,
    children: [
      for (var i = 0; i < math.max(start.length, end.length); i++) ...[
        ?start.elementAtOrNull(i),
        ?end.elementAtOrNull(i),
      ],
    ],
  );
}
