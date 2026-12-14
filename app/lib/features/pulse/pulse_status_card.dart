import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'pulse_controller.dart';
import 'pulse_format.dart';

class PulseStatusCard extends StatelessWidget {
  const PulseStatusCard({
    required this.snapshot,
    required this.status,
    required this.onRetry,
    super.key,
  });

  final ZoneSnapshot? snapshot;
  final PulseStatusLoad status;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final data = snapshot;
    final stale = status.unavailable && data != null;
    final presentation = data == null
        ? StatusPresentation(
            tone: PulsysTone.neutral,
            icon: status.unavailable ? Icons.info_outline : Icons.schedule,
            label: status.unavailable
                ? l10n.pulseStatusUnavailable
                : l10n.overviewLoading,
          )
        : PulseFormat.pulseStatus(l10n, data.pulse);
    return Semantics(
      liveRegion: status.unavailable,
      child: PulsysSurface(
        radius: PulsysRadii.panel,
        onTap: status == PulseStatusLoad.failed ? onRetry : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: IndexedStack(
                index: stale ? 1 : 0,
                children: [
                  Text(l10n.pulseStatusHeading, style: PulsysTypography.label),
                  Text(
                    l10n.pulseStatusLastAvailable,
                    style: PulsysTypography.label,
                  ),
                ],
              ),
            ),
            const SizedBox(height: PulsysSpacing.s2),
            _StatusValue(presentation),
            const SizedBox(height: PulsysSpacing.s1),
            _StatusDetail(data, status),
          ],
        ),
      ),
    );
  }
}

class _StatusValue extends StatelessWidget {
  const _StatusValue(this.presentation);

  final StatusPresentation presentation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // The localized change label can wrap while the user edits the field below.
    return IndexedStack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        PulsysStatus(
          tone: presentation.tone,
          icon: presentation.icon,
          label: presentation.label,
        ),
        for (final direction in [TrendDirection.up, TrendDirection.down])
          PulsysStatus(
            tone: PulsysTone.warn,
            label: PulseFormat.changeLabel(l10n, direction, persistent: true),
          ),
      ],
    );
  }
}

class _StatusDetail extends StatelessWidget {
  const _StatusDetail(this.snapshot, this.status);

  final ZoneSnapshot? snapshot;
  final PulseStatusLoad status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = snapshot?.zones
        .where((zone) => zone.status != EvaluationStatus.notEvaluated)
        .length;
    return IndexedStack(
      index: switch (status) {
        PulseStatusLoad.failed => 1,
        PulseStatusLoad.retrying => 2,
        _ => 0,
      },
      children: [
        Text(
          count == null ? '' : l10n.zonesSummaryLabel(count),
          style: PulsysTypography.caption,
        ),
        Text(
          l10n.pulseStatusRetry,
          style: PulsysTypography.caption.copyWith(
            decoration: TextDecoration.underline,
          ),
        ),
        Text(l10n.overviewLoading, style: PulsysTypography.caption),
        Text(
          l10n.zonesSummaryLabel(BodyZone.values.length),
          style: PulsysTypography.caption,
        ),
      ],
    );
  }
}
