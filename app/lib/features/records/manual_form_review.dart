import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';
import 'manual_form_attempt.dart';
import 'manual_form_fields.dart';
import 'record_format.dart';

class ManualFormReview extends StatelessWidget {
  const ManualFormReview({required this.attempt, super.key});

  final ManualFormAttempt attempt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final action = attempt.review!;
    final earlier = attempt.earlierReview;
    final title = switch (action.content) {
      _ when earlier => l10n.formReviewPrior,
      EventContent() => l10n.formReviewEvent,
      RecordContent() => l10n.formReviewRecord,
    };
    final target = switch (action.target) {
      DemoPulseTarget() => l10n.formDemoDestination,
      LocalPulseTarget(:final astronautId) =>
        astronautId ?? l10n.pulseLocalProfile,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s4,
      children: [
        ManualFormHeading(title),
        if (earlier) Text(l10n.formPriorDraftKept),
        if (action.content case RecordContent(replaces: String _))
          Text(l10n.pulseCorrectionHeading),
        _ActionDetails(content: action.content, atUtc: action.atUtc),
        Text(
          l10n.pulseDestinationLabel(target),
          style: PulsysTypography.bodyStrong,
        ),
        if (action.demoToReplace != null)
          _ReviewNotice(
            icon: Icons.science_outlined,
            message: l10n.confirmDialogDemoBody,
          ),
        for (final warning in action.warnings)
          _ReviewNotice(
            icon: Icons.warning_amber_rounded,
            message: _warningText(l10n, warning),
          ),
        Text(l10n.formReviewLocal),
        FilledButton(
          key: const ValueKey<String>('manual-confirm'),
          onPressed: () => unawaited(attempt.approve()),
          child: Text(l10n.confirmDialogConfirm, textAlign: TextAlign.center),
        ),
        OutlinedButton(
          key: const ValueKey<String>('manual-discard-review'),
          onPressed: () => unawaited(attempt.discardReview()),
          child: Text(
            earlier ? l10n.formDiscardPending : l10n.formBackToEditing,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  String _warningText(AppLocalizations l10n, PulseWarning warning) =>
      switch (warning.code) {
        PulseWarning.unusualValue => l10n.formWarningUnusual,
        PulseWarning.futureTimestamp => l10n.warningFutureTimestamp,
        PulseWarning.oldMeasurement => l10n.warningOldMeasurement,
        _ => l10n.warningFallback(warning.code),
      };
}

class ManualFormReceipt extends StatelessWidget {
  const ManualFormReceipt({
    required this.receipt,
    required this.earlier,
    required this.onContinue,
    super.key,
  });

  final ManualReceipt receipt;
  final bool earlier;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      key: const ValueKey<String>('manual-receipt'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s4,
      children: [
        Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: PulsysSpacing.s3,
            children: [
              ManualFormHeading(
                earlier ? l10n.formPriorReceipt : l10n.pulseSavedLocallyHeading,
              ),
              if (earlier) Text(l10n.pulseSavedLocallyHeading),
              if (receipt.isDemo) Text(l10n.pulseDemoTag),
              _ActionDetails(content: receipt.content, atUtc: receipt.atUtc),
              Text(l10n.formReceiptId(receipt.entityId)),
              Text(
                receipt.outboxState == PulseOutboxState.pending
                    ? l10n.pulseSyncPending
                    : l10n.pulseSyncLocalOnly,
              ),
            ],
          ),
        ),
        FilledButton(
          onPressed: onContinue,
          child: Text(
            earlier ? l10n.formContinueToForm : l10n.formDone,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

class ManualFormHeading extends StatelessWidget {
  const ManualFormHeading(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(title, style: PulsysTypography.sectionTitle),
  );
}

class _ActionDetails extends StatelessWidget {
  const _ActionDetails({required this.content, required this.atUtc});

  final ActionContent content;
  final DateTime atUtc;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final details = switch (content) {
      RecordContent(:final value, :final note) => [
        indicatorLabel(l10n, value.indicator),
        recordLabel(l10n, value),
        ..._recordDetails(l10n, value),
        if (note != null && note.isNotEmpty) note,
      ],
      EventContent(:final kind, :final message, :final bodyZone) => [
        eventLabel(l10n, kind),
        if (bodyZone != null) bodyZone.label(l10n),
        if (message != null && message.isNotEmpty) message,
      ],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: PulsysSpacing.s2,
      children: [
        for (final line in details) Text(line),
        Text(l10n.formReceiptTime(_entryTime(atUtc))),
      ],
    );
  }

  List<String> _recordDetails(
    AppLocalizations l10n,
    RecordValue value,
  ) => switch (value) {
    SymptomValue(:final bodyZone, :final description) => [
      bodyZone.label(l10n),
      if (description != null && description.isNotEmpty) description,
    ],
    SleepValue(:final quality, :final windowStartUtc, :final windowEndUtc) => [
      if (quality != null) sleepQualityLabel(l10n, quality),
      '${l10n.formSleepStart}\n${_entryTime(windowStartUtc)}',
      '${l10n.formSleepEnd}\n${_entryTime(windowEndUtc)}',
    ],
    _ => const <String>[],
  };

  String _entryTime(DateTime instant) =>
      instant.millisecond == 0 && instant.microsecond == 0
      ? utcLabel(instant)
      : '${formUtcInput(instant)} UTC';
}

class _ReviewNotice extends StatelessWidget {
  const _ReviewNotice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = PulsysToneColors.forTone(PulsysTone.warn);
    return ColoredBox(
      color: colors.background,
      child: Padding(
        padding: const EdgeInsets.all(PulsysSpacing.s3),
        child: Row(
          spacing: PulsysSpacing.s2,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: colors.foreground),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}
