import 'package:material_ui/material_ui.dart';

import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import 'history_layout.dart';

class HistoryPlotReadout extends StatelessWidget {
  const HistoryPlotReadout({
    super.key,
    required this.plot,
    required this.scale,
    required this.start,
    required this.end,
  });

  final CustomPaint plot;
  final String scale;
  final String start;
  final String end;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: <Widget>[
        Text(scale, style: PulsysTypography.dataBody),
        DecoratedBox(
          decoration: BoxDecoration(
            color: PulsysColors.bg,
            borderRadius: const BorderRadius.all(
              Radius.circular(PulsysRadii.md),
            ),
            border: Border.all(color: PulsysColors.divider),
          ),
          child: Semantics(
            image: true,
            label: l10n.recordHistoryPlotDescription,
            child: RepaintBoundary(child: plot),
          ),
        ),
        Text(l10n.historyTimeAxis, style: PulsysTypography.label),
        _TimeBounds(start: start, end: end),
      ],
    );
  }
}

class _TimeBounds extends StatelessWidget {
  const _TimeBounds({required this.start, required this.end});

  final String start;
  final String end;

  @override
  Widget build(BuildContext context) {
    const style = PulsysTypography.dataCaption;
    if (start == end) {
      return Text(start, style: style, textAlign: TextAlign.center);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final first = Text(start, style: style);
        if (!historyFitsColumns(context, constraints.maxWidth, 250)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: PulsysSpacing.s1,
            children: <Widget>[
              first,
              Text(end, style: style),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: PulsysSpacing.s3,
          children: <Widget>[
            Expanded(child: first),
            Expanded(
              child: Text(end, style: style, textAlign: TextAlign.end),
            ),
          ],
        );
      },
    );
  }
}
