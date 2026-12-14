import 'package:material_ui/material_ui.dart';

import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';

bool historyFitsColumns(BuildContext context, double width, double baseWidth) {
  const nominalSize = 16.0;
  final textSize = MediaQuery.textScalerOf(context).scale(nominalSize);
  return width >= baseWidth * textSize / nominalSize;
}

class HistoryRangePicker<T> extends StatelessWidget {
  const HistoryRangePicker({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelect,
  });

  final Iterable<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T>? onSelect;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: PulsysSpacing.s2,
    runSpacing: PulsysSpacing.s1,
    children: <Widget>[
      for (final value in values)
        ChoiceChip(
          label: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 27),
            child: Text(
              label(value),
              style: _labelStyle(value),
              textAlign: TextAlign.center,
            ),
          ),
          selected: value == selected,
          padding: const EdgeInsets.symmetric(
            horizontal: PulsysSpacing.s1,
            vertical: PulsysSpacing.s2,
          ),
          showCheckmark: false,
          selectedColor: PulsysColors.accent,
          disabledColor: PulsysColors.surfaceRaised,
          backgroundColor: Colors.transparent,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          visualDensity: VisualDensity.standard,
          shape: const StadiumBorder(),
          side: WidgetStateBorderSide.resolveWith((states) {
            if (states.contains(WidgetState.focused)) {
              return BorderSide(
                color: states.contains(WidgetState.selected)
                    ? PulsysColors.onAccent
                    : PulsysColors.focus,
                width: PulsysBorders.focus,
              );
            }
            return BorderSide(
              color:
                  states.contains(WidgetState.selected) &&
                      !states.contains(WidgetState.disabled)
                  ? PulsysColors.accent
                  : PulsysColors.border,
            );
          }),
          onSelected: onSelect == null ? null : (_) => onSelect?.call(value),
        ),
    ],
  );

  TextStyle _labelStyle(T value) {
    final color = switch ((onSelect != null, value == selected)) {
      (false, _) => PulsysColors.textMuted,
      (true, true) => PulsysColors.onAccent,
      (true, false) => PulsysColors.text,
    };
    return PulsysTypography.label.copyWith(color: color);
  }
}
