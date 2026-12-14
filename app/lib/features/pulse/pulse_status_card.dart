import 'package:material_ui/material_ui.dart';

import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'pulse_format.dart';

class PulseStatusCard extends StatelessWidget {
  const PulseStatusCard({
    required this.snapshot,
    required this.isStale,
    super.key,
  });

  final bool isStale;

  final ZoneSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final presentation = PulseFormat.pulseStatus(l10n, snapshot.pulse);
    final toneColors = PulsysToneColors.forTone(presentation.tone);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PulsysSpacing.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              isStale ? l10n.pulseStatusLastAvailable : l10n.pulseStatusHeading,
              style: PulsysTypography.caption,
            ),
            const SizedBox(height: PulsysSpacing.s2),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: PulsysSpacing.s2,
                vertical: PulsysSpacing.s1,
              ),
              decoration: BoxDecoration(
                color: toneColors.background,
                borderRadius: BorderRadius.circular(PulsysRadii.sm),
                border: Border.all(
                  color: toneColors.foreground,
                  width: PulsysBorders.control,
                ),
              ),
              child: Wrap(
                spacing: PulsysSpacing.s2,
                runSpacing: PulsysSpacing.s1,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Icon(
                    presentation.icon,
                    size: PulsysSpacing.iconSize,
                    color: toneColors.foreground,
                  ),
                  Text(
                    presentation.label,
                    style: PulsysTypography.label.copyWith(
                      color: toneColors.foreground,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: PulsysSpacing.s2),
            Text(
              l10n.zonesSummaryLabel(
                snapshot.zones
                    .where(
                      (zone) => zone.status != EvaluationStatus.notEvaluated,
                    )
                    .length,
              ),
              style: PulsysTypography.caption,
            ),
          ],
        ),
      ),
    );
  }
}
