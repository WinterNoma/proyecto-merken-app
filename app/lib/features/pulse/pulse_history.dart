import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'pulse_controller.dart';
import 'pulse_feedback.dart';
import 'pulse_format.dart';
import 'pulse_tag_chip.dart';

class PulseCorrectionSelected extends Notification {
  const PulseCorrectionSelected();
}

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
          PulsysSurface(
            child: PulsysStatus(
              tone: PulsysTone.neutral,
              icon: Icons.schedule_outlined,
              label: l10n.pulseHistoryLoading,
            ),
          ),
        if (controller.historyLoadFailed) ...<Widget>[
          PulseRetryNotice(
            key: const ValueKey<String>('pulse-history-retry'),
            message: l10n.pulseHistoryUnavailable,
            action: l10n.pulseHistoryRetry,
            onRetry: controller.refreshHistory,
          ),
          if (history.isNotEmpty) const SizedBox(height: PulsysSpacing.s3),
        ],
        if (history.isEmpty &&
            !controller.historyLoadFailed &&
            !controller.historyLoading)
          _emptyHistory(l10n)
        else
          for (final (index, point) in history.indexed) ...<Widget>[
            if (index != 0) const SizedBox(height: PulsysSpacing.s3),
            _PulseHistoryTile(
              point: point,
              onCorrect: controller.canEdit
                  ? () => _selectCorrection(context, point)
                  : null,
            ),
          ],
      ],
    );
  }

  void _selectCorrection(BuildContext context, PulsePoint point) {
    controller.startCorrection(point);
    const PulseCorrectionSelected().dispatch(context);
  }

  Widget _emptyHistory(AppLocalizations l10n) => PulsysSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PulsysStatus(
          tone: PulsysTone.neutral,
          icon: Icons.remove_circle_outline,
          label: l10n.pulseHistoryEmptyTitle,
        ),
        const SizedBox(height: PulsysSpacing.s1),
        Text(l10n.pulseHistoryEmptyBody, style: PulsysTypography.caption),
      ],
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
    return PulsysSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: PulsysSpacing.s2,
            runSpacing: PulsysSpacing.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text.rich(
                TextSpan(
                  text: point.bpm.format(),
                  children: <InlineSpan>[
                    TextSpan(
                      text: ' ${l10n.pulseBpmUnit}',
                      style: PulsysTypography.dataCaption,
                    ),
                  ],
                ),
                style: PulsysTypography.metric,
              ),
              if (point.isDemo) PulseTagChip(label: l10n.pulseDemoTag),
              if (point.replaces != null)
                PulseTagChip(label: l10n.pulseCorrectedLabel),
            ],
          ),
          const SizedBox(height: PulsysSpacing.s2),
          Text(
            PulseFormat.pointTimestamp(l10n, point),
            style: PulsysTypography.dataCaption,
          ),
          const SizedBox(height: PulsysSpacing.s1),
          Text(
            PulseFormat.recordSource(l10n, point.source),
            style: PulsysTypography.caption,
          ),
          const SizedBox(height: PulsysSpacing.s3),
          OutlinedButton(
            key: ValueKey<String>('pulse-correct-${point.recordId}'),
            onPressed: onCorrect,
            child: Text(l10n.pulseCorrectAction, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}
