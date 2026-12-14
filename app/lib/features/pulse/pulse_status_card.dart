import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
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
    return PulsysSurface(
      radius: PulsysRadii.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              isStale ? l10n.pulseStatusLastAvailable : l10n.pulseStatusHeading,
              style: PulsysTypography.label,
            ),
          ),
          const SizedBox(height: PulsysSpacing.s2),
          PulsysStatus(
            tone: presentation.tone,
            icon: presentation.icon,
            label: presentation.label,
          ),
          const SizedBox(height: PulsysSpacing.s1),
          Text(
            l10n.zonesSummaryLabel(
              snapshot.zones
                  .where((zone) => zone.status != EvaluationStatus.notEvaluated)
                  .length,
            ),
            style: PulsysTypography.caption,
          ),
        ],
      ),
    );
  }
}
