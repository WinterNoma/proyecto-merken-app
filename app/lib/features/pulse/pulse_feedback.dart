import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'pulse_controller.dart';
import 'pulse_format.dart';

class PulseFeedbackRegion extends StatelessWidget {
  const PulseFeedbackRegion({required this.controller, super.key});

  final PulseController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final receipt = controller.lastReceipt;
    final generalError = controller.generalError;

    if (receipt == null && generalError == null) {
      return const SizedBox.shrink();
    }

    if (generalError != null) {
      return _buildError(l10n, generalError);
    }
    return _buildReceipt(l10n, receipt!);
  }

  Widget _buildError(AppLocalizations l10n, PulseSubmitError generalError) {
    final colors = PulsysToneColors.forTone(PulsysTone.alarm);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey<String>('pulse-general-error'),
        padding: const EdgeInsets.all(PulsysSpacing.s4),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(PulsysRadii.md),
          border: Border(
            left: BorderSide(
              color: colors.foreground,
              width: PulsysBorders.statusRule,
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.error_outline,
              size: PulsysSpacing.iconSize,
              color: colors.foreground,
            ),
            const SizedBox(width: PulsysSpacing.s3),
            Expanded(
              child: Text(
                PulseFormat.submitErrorText(l10n, generalError),
                style: PulsysTypography.body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReceipt(AppLocalizations l10n, PulseReceipt savedReceipt) {
    final colors = PulsysToneColors.forTone(PulsysTone.ok);
    final syncLabel = savedReceipt.outboxState == PulseOutboxState.pending
        ? l10n.pulseSyncPending
        : l10n.pulseSyncLocalOnly;

    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey<String>('pulse-saved-banner'),
        padding: const EdgeInsets.all(PulsysSpacing.s4),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(PulsysRadii.md),
          border: Border(
            left: BorderSide(
              color: colors.foreground,
              width: PulsysBorders.statusRule,
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.check_circle_outline,
              size: PulsysSpacing.iconSize,
              color: colors.foreground,
            ),
            const SizedBox(width: PulsysSpacing.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.pulseSavedLocallyHeading,
                    style: PulsysTypography.bodyStrong.copyWith(
                      color: colors.foreground,
                    ),
                  ),
                  const SizedBox(height: PulsysSpacing.s1),
                  Text(
                    PulseFormat.readingSummary(
                      l10n,
                      savedReceipt.bpm,
                      savedReceipt.measuredAtUtc,
                      source: savedReceipt.source,
                      preciseTime: savedReceipt.replaces != null,
                    ),
                    style: PulsysTypography.dataBody,
                  ),
                  const SizedBox(height: PulsysSpacing.s1),
                  Text(syncLabel, style: PulsysTypography.caption),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PulseRecoveryNotice extends StatelessWidget {
  const PulseRecoveryNotice({required this.controller, super.key});

  final PulseController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error = controller.recoveryError!;
    final rejected = controller.recoveryRejected;
    final message = switch (error.code) {
      _ when rejected => l10n.pulseRecoveryRejected,
      ApiErrorCodes.pendingAction => l10n.entryPendingReview,
      ApiErrorCodes.unsupportedActionVersion => l10n.pulseRecoveryNewerVersion,
      _ => l10n.pulseRecoveryUnavailable,
    };
    return PulseRetryNotice(
      key: const ValueKey<String>('pulse-recovery-blocked'),
      message: message,
      action: rejected ? l10n.formContinueToForm : l10n.pulseRecoveryRetry,
      onRetry: controller.recoverPendingPulse,
    );
  }
}

class PulseRetryNotice extends StatelessWidget {
  const PulseRetryNotice({
    required this.message,
    required this.action,
    required this.onRetry,
    super.key,
  });

  final String message;
  final String action;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: PulsysSpacing.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(message, style: PulsysTypography.caption),
          OutlinedButton(
            onPressed: () => unawaited(onRetry()),
            child: Text(action),
          ),
        ],
      ),
    ),
  );
}
