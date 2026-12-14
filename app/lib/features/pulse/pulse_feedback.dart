import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'pulse_controller.dart';
import 'pulse_format.dart';
import 'pulse_tag_chip.dart';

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

    return Padding(
      padding: const EdgeInsets.only(top: PulsysSpacing.s3),
      child: generalError == null
          ? _buildReceipt(l10n, receipt!)
          : _buildError(l10n, generalError),
    );
  }

  Widget _buildError(AppLocalizations l10n, PulseSubmitError generalError) =>
      Semantics(
        liveRegion: true,
        child: PulsysSurface(
          key: const ValueKey<String>('pulse-general-error'),
          tone: PulsysTone.alarm,
          child: PulsysStatus(
            tone: PulsysTone.alarm,
            icon: Icons.error_outline,
            label: PulseFormat.submitErrorText(l10n, generalError),
          ),
        ),
      );

  Widget _buildReceipt(AppLocalizations l10n, PulseReceipt savedReceipt) {
    final syncLabel = savedReceipt.outboxState == PulseOutboxState.pending
        ? l10n.pulseSyncPending
        : l10n.pulseSyncLocalOnly;

    return Semantics(
      liveRegion: true,
      child: PulsysSurface(
        key: const ValueKey<String>('pulse-saved-banner'),
        tone: PulsysTone.ok,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: PulsysSpacing.s2,
              runSpacing: PulsysSpacing.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                PulsysStatus(
                  tone: PulsysTone.ok,
                  icon: Icons.check_circle_outline,
                  label: l10n.pulseSavedLocallyHeading,
                ),
                if (savedReceipt.isDemo) PulseTagChip(label: l10n.pulseDemoTag),
              ],
            ),
            const SizedBox(height: PulsysSpacing.s2),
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
    return _PulseActionNotice(
      key: const ValueKey<String>('pulse-recovery-blocked'),
      tone: PulsysTone.warn,
      icon: Icons.warning_amber_rounded,
      message: message,
      action: rejected ? l10n.formContinueToForm : l10n.pulseRecoveryRetry,
      onRetry: controller.recoverAndRefresh,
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
  Widget build(BuildContext context) => _PulseActionNotice(
    tone: PulsysTone.neutral,
    icon: Icons.info_outline,
    message: message,
    action: action,
    onRetry: onRetry,
  );
}

class _PulseActionNotice extends StatelessWidget {
  const _PulseActionNotice({
    required this.tone,
    required this.icon,
    required this.message,
    required this.action,
    required this.onRetry,
    super.key,
  });

  final PulsysTone tone;
  final IconData icon;
  final String message;
  final String action;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: PulsysSurface(
      tone: tone,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          PulsysStatus(tone: tone, icon: icon, label: message),
          const SizedBox(height: PulsysSpacing.s2),
          OutlinedButton(
            onPressed: () => unawaited(onRetry()),
            child: Text(action, textAlign: TextAlign.center),
          ),
        ],
      ),
    ),
  );
}
