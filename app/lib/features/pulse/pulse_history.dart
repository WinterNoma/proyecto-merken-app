import 'package:material_ui/material_ui.dart';

import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'pulse_controller.dart';
import 'pulse_feedback.dart';
import 'pulse_format.dart';
import 'pulse_tag_chip.dart';

class PulseHistorySection extends StatelessWidget {
  const PulseHistorySection({required this.controller, super.key});

  final PulseController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final history = controller.history;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            controller.historyLoadFailed && history.isNotEmpty
                ? l10n.pulseHistoryLastAvailable
                : l10n.pulseHistoryHeading,
            style: PulsysTypography.componentHeading,
          ),
        ),
        const SizedBox(height: PulsysSpacing.s3),
        if (controller.historyLoading && history.isEmpty)
          Text(l10n.pulseHistoryLoading, style: PulsysTypography.caption),
        if (controller.historyLoadFailed)
          PulseRetryNotice(
            key: const ValueKey<String>('pulse-history-retry'),
            message: l10n.pulseHistoryUnavailable,
            action: l10n.pulseHistoryRetry,
            onRetry: controller.refreshHistory,
          ),
        if (history.isEmpty &&
            !controller.historyLoadFailed &&
            !controller.historyLoading)
          _emptyHistory(l10n)
        else
          for (final point in history) ...<Widget>[
            _PulseHistoryTile(
              point: point,
              onCorrect: controller.canEdit
                  ? () => controller.startCorrection(point)
                  : null,
            ),
            const SizedBox(height: PulsysSpacing.s2),
          ],
      ],
    );
  }

  Widget _emptyHistory(AppLocalizations l10n) => Card(
    child: Padding(
      padding: const EdgeInsets.all(PulsysSpacing.s4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(
            Icons.remove_circle_outline,
            size: PulsysSpacing.iconSize,
            color: PulsysColors.neutral,
          ),
          const SizedBox(width: PulsysSpacing.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.pulseHistoryEmptyTitle,
                  style: PulsysTypography.bodyStrong,
                ),
                const SizedBox(height: PulsysSpacing.s1),
                Text(
                  l10n.pulseHistoryEmptyBody,
                  style: PulsysTypography.caption,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _PulseHistoryTile extends StatelessWidget {
  const _PulseHistoryTile({required this.point, required this.onCorrect});

  final VoidCallback? onCorrect;

  final PulsePoint point;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PulsysSpacing.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: PulsysSpacing.s2,
              runSpacing: PulsysSpacing.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  '${point.bpm.format()} ${l10n.pulseBpmUnit}',
                  style: PulsysTypography.dataBody,
                ),
                if (point.isDemo) PulseTagChip(label: l10n.pulseDemoTag),
                if (point.replaces != null)
                  PulseTagChip(label: l10n.pulseCorrectedLabel),
              ],
            ),
            const SizedBox(height: PulsysSpacing.s1),
            Text(
              PulseFormat.utcTimestamp(point.measuredAtUtc),
              style: PulsysTypography.dataCaption,
            ),
            const SizedBox(height: PulsysSpacing.s1),
            Text(
              PulseFormat.recordSource(l10n, point.source),
              style: PulsysTypography.caption,
            ),

            OutlinedButton(
              key: ValueKey<String>('pulse-correct-${point.recordId}'),
              onPressed: onCorrect,
              child: Text(l10n.pulseCorrectAction),
            ),
          ],
        ),
      ),
    );
  }
}
