import 'package:material_ui/material_ui.dart';

import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';

class CrewActionRow extends StatelessWidget {
  const CrewActionRow({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.detail,
    this.selected,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? detail;
  final bool? selected;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: TextButton(
      onPressed: onPressed,
      style: ButtonStyle(
        alignment: AlignmentDirectional.centerStart,
        minimumSize: const WidgetStatePropertyAll(
          Size(0, PulsysSpacing.minTarget),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(
            horizontal: PulsysSpacing.s3,
            vertical: PulsysSpacing.s2,
          ),
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? PulsysColors.textMuted
              : PulsysColors.text,
        ),
        backgroundColor: selected == true
            ? const WidgetStatePropertyAll(PulsysColors.surfaceRaised)
            : null,
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(PulsysRadii.md)),
          ),
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? const BorderSide(
                  color: PulsysColors.focus,
                  width: PulsysBorders.focus,
                )
              : BorderSide.none,
        ),
      ),
      child: Row(
        spacing: PulsysSpacing.s3,
        children: [
          Icon(icon, size: PulsysSpacing.iconSize),
          Expanded(child: _label()),
          Icon(
            selected == true ? Icons.check_circle_outline : Icons.chevron_right,
            size: PulsysSpacing.iconSize,
          ),
        ],
      ),
    ),
  );

  Widget _label() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: PulsysSpacing.s1,
    children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      if (detail case final String text)
        Text(text, style: PulsysTypography.caption),
    ],
  );
}
