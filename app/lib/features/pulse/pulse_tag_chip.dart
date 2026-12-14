import 'package:material_ui/material_ui.dart';

import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';

class PulseTagChip extends StatelessWidget {
  const PulseTagChip({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: PulsysSpacing.s2,
        vertical: PulsysSpacing.s1,
      ),
      decoration: BoxDecoration(
        color: PulsysColors.surfaceRaised,
        borderRadius: BorderRadius.circular(PulsysRadii.pill),
        border: Border.all(color: PulsysColors.divider),
      ),
      child: Text(label, style: PulsysTypography.smallLabel),
    );
  }
}
