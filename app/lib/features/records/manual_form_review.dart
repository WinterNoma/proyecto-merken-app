import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/indicator_icon.dart';
import '../../design/surface.dart';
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
    final isHelp =
        content is EventContent && content.kind == EventKind.needHelp;
    final isCorrection = content is RecordContent && content.replaces != null;
    final title = switch (action.content) {
      _ when earlier => l10n.formReviewPrior,
      EventContent() => l10n.formReviewEvent,
      RecordContent() => l10n.formReviewRecord,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s3,
      children: [
        ManualFormHeading(title),
        if (earlier)
          Text(l10n.formPriorDraftKept, style: PulsysTypography.body),
        if (isCorrection)
          Text(l10n.pulseCorrectionHeading, style: PulsysTypography.body),
        _reviewedEntry(l10n, action),
        ..._warnings(l10n, action, isCorrection: isCorrection),
        PulsysStatus(
          tone: PulsysTone.neutral,
          label: isHelp ? l10n.formHelpLocalOnly : l10n.formReviewLocal,
          icon: isHelp ? Icons.cloud_off_outlined : Icons.smartphone_outlined,
        ),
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

  Widget _reviewedEntry(AppLocalizations l10n, PreparedAction action) {
    final target = switch (action.target) {
      DemoPulseTarget() => l10n.formDemoDestination,
      LocalPulseTarget(:final astronautId) =>
        astronautId ?? l10n.pulseLocalProfile,
    };
    return PulsysSurface(
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ActionDetails(content: action.content, atUtc: action.atUtc),
          const Divider(height: PulsysSpacing.s5),
          Text(
            l10n.pulseDestinationLabel(target),
            style: PulsysTypography.bodyStrong,
          ),
        ],
      ),
    );
  }

  List<Widget> _warnings(
    AppLocalizations l10n,
    PreparedAction action, {
    required bool isCorrection,
  }) => [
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
  ];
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
      spacing: PulsysSpacing.s3,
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
              if (earlier)
                Text(
                  l10n.pulseSavedLocallyHeading,
                  style: PulsysTypography.bodyStrong,
                ),
              _SavedEntryDetails(receipt: receipt),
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

class _SavedEntryDetails extends StatelessWidget {
  const _SavedEntryDetails({required this.receipt});

  final ManualReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pending = receipt.outboxState == PulseOutboxState.pending;
    return PulsysSurface(
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s2,
        children: [
          if (receipt.isDemo)
            PulsysStatus(
              tone: PulsysTone.neutral,
              label: l10n.pulseDemoTag,
              icon: Icons.science_outlined,
            ),
          _ActionDetails(
            content: receipt.content,
            atUtc: receipt.atUtc,
            source: receipt.source,
          ),
          Text(
            l10n.formReceiptId(receipt.entityId),
            style: PulsysTypography.caption,
          ),
          const Divider(),
          PulsysStatus(
            tone: PulsysTone.neutral,
            label: pending ? l10n.pulseSyncPending : l10n.pulseSyncLocalOnly,
            icon: pending
                ? Icons.cloud_off_outlined
                : Icons.smartphone_outlined,
          ),
        ],
      ),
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
      final RecordContent record => _recordDetails(l10n, record),
      final EventContent event => _eventDetails(l10n, event),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: PulsysSpacing.s2,
      children: [
        ...details,
        Text(_timestamp(l10n), style: PulsysTypography.dataCaption),
      ],
    );
  }

  List<Widget> _recordDetails(AppLocalizations l10n, RecordContent record) {
    final value = record.value;
    final note = record.note;
    return [
      _SummaryHeading(
        icon: IndicatorIcon(value.indicator),
        label: indicatorLabel(l10n, value.indicator),
      ),
      Text(recordLabel(l10n, value), style: PulsysTypography.metric),
      ..._readingDetails(l10n, value),
      if (note != null && note.isNotEmpty) _EntryText(note),
    ];
  }

  List<Widget> _eventDetails(AppLocalizations l10n, EventContent event) => [
    _SummaryHeading(
      icon: Icon(
        event.kind == EventKind.needHelp
            ? Icons.assignment_outlined
            : Icons.chat_bubble_outline,
        size: PulsysSpacing.iconSize,
      ),
      label: eventLabel(l10n, event.kind),
    ),
    if (event.bodyZone case final zone?)
      Text(
        l10n.profileRow(l10n.profileEventsZone, zone.label(l10n)),
        style: PulsysTypography.body,
      ),
    if (event.message case final message? when message.isNotEmpty)
      _EntryText(message),
  ];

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

  List<Widget> _readingDetails(
    AppLocalizations l10n,
    RecordValue value,
  ) => switch (value) {
    SymptomValue(:final bodyZone, :final description) => [
      Text(bodyZone.label(l10n), style: PulsysTypography.body),
      if (description != null && description.isNotEmpty)
        _EntryText(description),
    ],
    SleepValue(:final quality, :final windowStartUtc, :final windowEndUtc) => [
      if (quality != null)
        Text(sleepQualityLabel(l10n, quality), style: PulsysTypography.body),
      Text(
        '${l10n.formSleepStart}\n${utcLabel(windowStartUtc)}',
        style: PulsysTypography.dataCaption,
      ),
      Text(
        '${l10n.formSleepEnd}\n${utcLabel(windowEndUtc)}',
        style: PulsysTypography.dataCaption,
      ),
    ],
    _ => const [],
  };
}

class _EntryText extends StatefulWidget {
  const _EntryText(this.text);

  final String text;

  @override
  State<_EntryText> createState() => _EntryTextState();
}

class _EntryTextState extends State<_EntryText> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(
      maxHeight: PulsysSpacing.s9 + PulsysSpacing.s8,
    ),
    child: Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _scroll,
        primary: false,
        padding: const EdgeInsets.only(right: PulsysSpacing.s3),
        child: Text(widget.text, style: PulsysTypography.body),
      ),
    ),
  );
}

class _SummaryHeading extends StatelessWidget {
  const _SummaryHeading({required this.icon, required this.label});

  final Widget icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    spacing: PulsysSpacing.s2,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(child: icon),
      Expanded(child: Text(label, style: PulsysTypography.componentHeading)),
    ],
  );
}

class _ReviewNotice extends StatelessWidget {
  const _ReviewNotice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => PulsysSurface(
    tone: PulsysTone.warn,
    padding: const EdgeInsets.all(PulsysSpacing.s3),
    child: PulsysStatus(tone: PulsysTone.warn, label: message, icon: icon),
  );
}
