import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';
import '../pulse/pulse_format.dart';
import 'manual_form_attempt.dart';
import 'record_format.dart';

class ManualFormReview extends StatelessWidget {
  const ManualFormReview({required this.attempt, super.key});

  final ManualFormAttempt attempt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final action = attempt.review!;
    final earlier = attempt.earlierReview;
    final content = action.content;
    final isCorrection = content is RecordContent && content.replaces != null;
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
        if (isCorrection) Text(l10n.pulseCorrectionHeading),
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
            message: warning.code == PulseWarning.unusualValue
                ? l10n.formWarningUnusual
                : PulseFormat.warningMessage(
                    l10n,
                    warning,
                    measurementTime: !isCorrection,
                  ),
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
              _ActionDetails(
                content: receipt.content,
                atUtc: receipt.atUtc,
                source: receipt.source,
              ),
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
  const _ActionDetails({
    required this.content,
    required this.atUtc,
    this.source,
  });

  final ActionContent content;
  final DateTime atUtc;
  final RecordSource? source;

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
        Text(_timestamp(l10n)),
      ],
    );
  }

  String _timestamp(AppLocalizations l10n) {
    final time = utcLabel(atUtc);
    return switch ((content, source)) {
      (RecordContent(), final timeSource?) when timeSource.isObservationTime =>
        l10n.crewObserved(time),
      (RecordContent(replaces: String _), RecordSource.form) =>
        l10n.reasonsMeasuredAt(time),
      _ => l10n.formReceiptTime(time),
    };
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
      '${l10n.formSleepStart}\n${utcLabel(windowStartUtc)}',
      '${l10n.formSleepEnd}\n${utcLabel(windowEndUtc)}',
    ],
    _ => const <String>[],
  };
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
