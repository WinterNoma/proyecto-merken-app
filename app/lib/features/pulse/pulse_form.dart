import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import 'pulse_controller.dart';
import 'pulse_format.dart';

class PulseFormCard extends StatelessWidget {
  const PulseFormCard({
    required this.controller,
    required this.bpmController,
    required this.timeController,
    required this.noteController,
    required this.saveFocusNode,
    required this.isDemo,
    super.key,
  });

  final PulseController controller;
  final TextEditingController bpmController;
  final TextEditingController timeController;
  final TextEditingController noteController;
  final FocusNode saveFocusNode;
  final bool isDemo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final submitting = controller.isSubmitting;
    final buttonLabel = submitting
        ? l10n.pulseSavingAction
        : isDemo
        ? l10n.pulseSaveRealDataAction
        : l10n.pulseSaveAction;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PulsysSpacing.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (controller.replaces != null) ...<Widget>[
              Text(l10n.pulseCorrectionHeading, style: PulsysTypography.label),
              const SizedBox(height: PulsysSpacing.s3),
            ],
            _bpmField(l10n),
            const SizedBox(height: PulsysSpacing.s4),
            if (controller.originalObservationAtUtc case final time?) ...[
              Text(PulseFormat.originalObservationTime(l10n, time)),
              const SizedBox(height: PulsysSpacing.s2),
            ],
            _timeField(l10n),
            const SizedBox(height: PulsysSpacing.s4),
            _noteField(l10n),
            const SizedBox(height: PulsysSpacing.s5),
            FilledButton(
              key: const ValueKey<String>('pulse-save-button'),
              focusNode: saveFocusNode,
              onPressed: controller.canSubmit
                  ? () => unawaited(controller.submit())
                  : null,
              child: Text(buttonLabel, textAlign: TextAlign.center),
            ),
            if (controller.replaces != null ||
                controller.phase == PulseFormPhase.saved) ...<Widget>[
              const SizedBox(height: PulsysSpacing.s2),
              OutlinedButton(
                key: const ValueKey<String>('pulse-new-reading-button'),
                onPressed: controller.canStartNewReading
                    ? controller.startNewReading
                    : null,
                child: Text(l10n.pulseNewReadingAction),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bpmField(AppLocalizations l10n) => TextField(
    key: const ValueKey<String>('pulse-bpm-field'),
    controller: bpmController,
    enabled: controller.canEdit,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    textInputAction: TextInputAction.next,
    style: PulsysTypography.dataBody,
    onChanged: controller.updateBpm,
    decoration: InputDecoration(
      labelText: l10n.pulseBpmLabel,
      hintText: l10n.pulseBpmHint,
      suffixText: l10n.pulseBpmUnit,
      errorText: PulseFormat.bpmErrorText(l10n, controller.bpmError),
      errorMaxLines: 3,
    ),
  );

  Widget _timeField(AppLocalizations l10n) => TextField(
    key: const ValueKey<String>('pulse-time-field'),
    controller: timeController,
    enabled: controller.canEdit,
    textInputAction: TextInputAction.next,
    style: PulsysTypography.dataBody,
    onChanged: controller.updateMeasuredAt,
    decoration: InputDecoration(
      labelText: switch (controller.originalObservationAtUtc) {
        DateTime() => l10n.formReplacementMeasurementTime,
        null when controller.correctionSourceUnknown => l10n.historyTimeAxis,
        null => l10n.pulseTimeLabel,
      },
      hintText: l10n.pulseTimeHint,
      helperText: controller.originalObservationAtUtc == null
          ? l10n.pulseTimeHelper
          : l10n.formKeepObservationTime,
      helperMaxLines: 3,
      errorText: PulseFormat.timeErrorText(l10n, controller.measuredAtError),
      errorMaxLines: 3,
    ),
  );

  Widget _noteField(AppLocalizations l10n) => TextField(
    key: const ValueKey<String>('pulse-note-field'),
    controller: noteController,
    enabled: controller.canEdit,
    minLines: 1,
    maxLines: 3,
    style: PulsysTypography.body,
    onChanged: controller.updateNote,
    decoration: InputDecoration(
      labelText: l10n.pulseNoteLabel,
      hintText: l10n.pulseNoteHint,
      errorText: PulseFormat.noteErrorText(l10n, controller.noteError),
      errorMaxLines: 3,
    ),
  );
}
