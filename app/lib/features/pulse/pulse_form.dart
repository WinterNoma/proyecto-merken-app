import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import 'pulse_controller.dart';
import 'pulse_format.dart';

class PulseFormCard extends StatefulWidget {
  const PulseFormCard({
    required this.controller,
    required this.bpmController,
    required this.timeController,
    required this.noteController,
    required this.saveFocusNode,
    super.key,
  });

  final PulseController controller;
  final TextEditingController bpmController;
  final TextEditingController timeController;
  final TextEditingController noteController;
  final FocusNode saveFocusNode;

  @override
  State<PulseFormCard> createState() => _PulseFormCardState();
}

class _PulseFormCardState extends State<PulseFormCard> {
  final _bpm = (key: GlobalKey(), focus: FocusNode());
  final _time = (key: GlobalKey(), focus: FocusNode());
  final _note = (key: GlobalKey(), focus: FocusNode());

  PulseController get controller => widget.controller;

  @override
  void dispose() {
    _bpm.focus.dispose();
    _time.focus.dispose();
    _note.focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final submitted = controller;
    await submitted.submit();
    if (!mounted || controller != submitted || !controller.canEdit) return;

    final invalid = switch (controller) {
      PulseController(bpmError: _?) => _bpm,
      PulseController(measuredAtError: _?) => _time,
      PulseController(noteError: _?) => _note,
      _ => null,
    };
    if (invalid == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final fieldContext = invalid.key.currentContext;
      if (fieldContext == null ||
          controller != submitted ||
          !controller.canEdit) {
        return;
      }
      invalid.focus.requestFocus();
      unawaited(Scrollable.ensureVisible(fieldContext, alignment: 1));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PulsysSurface(
      radius: PulsysRadii.panel,
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              controller.replaces == null
                  ? l10n.pulseFormHeading
                  : l10n.pulseCorrectionHeading,
              style: PulsysTypography.componentHeading,
            ),
          ),
          const SizedBox(height: PulsysSpacing.s3),
          _bpmField(l10n),
          const SizedBox(height: PulsysSpacing.s3),
          if (controller.originalObservationAtUtc case final time?) ...[
            Text(
              PulseFormat.originalObservationTime(l10n, time),
              style: PulsysTypography.dataCaption,
            ),
            const SizedBox(height: PulsysSpacing.s2),
          ],
          _timeField(l10n),
          const SizedBox(height: PulsysSpacing.s3),
          _noteField(l10n),
          const SizedBox(height: PulsysSpacing.s4),
          ..._actions(l10n),
        ],
      ),
    );
  }

  List<Widget> _actions(AppLocalizations l10n) => [
    FilledButton(
      key: const ValueKey<String>('pulse-save-button'),
      focusNode: widget.saveFocusNode,
      onPressed: controller.canSubmit && !_awaitingDestination
          ? () => unawaited(_submit())
          : null,
      child: _saveLabel(l10n),
    ),
    if (controller.replaces != null ||
        controller.phase == PulseFormPhase.saved) ...<Widget>[
      const SizedBox(height: PulsysSpacing.s2),
      OutlinedButton(
        key: const ValueKey<String>('pulse-new-reading-button'),
        onPressed: controller.canStartNewReading
            ? controller.startNewReading
            : null,
        child: Text(l10n.pulseNewReadingAction, textAlign: TextAlign.center),
      ),
    ],
  ];

  bool get _awaitingDestination =>
      controller.diaryIsDemo == null &&
      controller.replaces == null &&
      (controller.historyLoading || !controller.zonesLoadFailed);

  Widget _saveLabel(AppLocalizations l10n) {
    final label = switch (controller.correctionIsDemo) {
      _ when controller.isSubmitting => l10n.pulseSavingAction,
      true => l10n.pulseSaveDemoCorrectionAction,
      _ when _awaitingDestination => l10n.overviewLoading,
      _
          when controller.diaryIsDemo == true &&
              !controller.correctionSourceUnknown =>
        l10n.pulseSaveRealDataAction,
      _ => l10n.pulseSaveAction,
    };
    return IndexedStack(
      alignment: Alignment.center,
      children: [
        Text(label, textAlign: TextAlign.center),
        Text(l10n.pulseSaveRealDataAction, textAlign: TextAlign.center),
        if (controller.replaces != null)
          Text(l10n.pulseSaveDemoCorrectionAction, textAlign: TextAlign.center),
      ],
    );
  }

  Widget _bpmField(AppLocalizations l10n) {
    final error = PulseFormat.bpmErrorText(l10n, controller.bpmError);
    return _PulseField(
      key: _bpm.key,
      label: l10n.pulseBpmLabel,
      hint: error ?? l10n.pulseBpmHint,
      field: TextField(
        key: const ValueKey<String>('pulse-bpm-field'),
        controller: widget.bpmController,
        focusNode: _bpm.focus,
        enabled: controller.canEdit,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.next,
        style: PulsysTypography.metric,
        onChanged: controller.updateBpm,
        decoration: _decoration(
          hint: l10n.pulseBpmHint,
          suffix: l10n.pulseBpmUnit,
          error: error,
        ),
      ),
    );
  }

  Widget _timeField(AppLocalizations l10n) {
    final error = PulseFormat.timeErrorText(l10n, controller.measuredAtError);
    return _PulseField(
      key: _time.key,
      label: switch (controller.originalObservationAtUtc) {
        DateTime() => l10n.formReplacementMeasurementTime,
        null when controller.correctionSourceUnknown => l10n.historyTimeAxis,
        null => l10n.pulseTimeLabel,
      },
      hint: error ?? l10n.pulseTimeHint,
      field: TextField(
        key: const ValueKey<String>('pulse-time-field'),
        controller: widget.timeController,
        focusNode: _time.focus,
        enabled: controller.canEdit,
        textInputAction: TextInputAction.next,
        style: PulsysTypography.dataBody,
        onChanged: controller.updateMeasuredAt,
        decoration: _decoration(
          hint: l10n.pulseTimeHint,
          helper: controller.originalObservationAtUtc == null
              ? l10n.pulseTimeHelper
              : l10n.formKeepObservationTime,
          error: error,
        ),
      ),
    );
  }

  Widget _noteField(AppLocalizations l10n) {
    final error = PulseFormat.noteErrorText(l10n, controller.noteError);
    return _PulseField(
      key: _note.key,
      label: l10n.pulseNoteLabel,
      hint: error ?? l10n.pulseNoteHint,
      field: TextField(
        key: const ValueKey<String>('pulse-note-field'),
        controller: widget.noteController,
        focusNode: _note.focus,
        enabled: controller.canEdit,
        minLines: 1,
        maxLines: 3,
        style: PulsysTypography.body,
        onChanged: controller.updateNote,
        decoration: _decoration(hint: l10n.pulseNoteHint, error: error),
      ),
    );
  }

  InputDecoration _decoration({
    required String hint,
    String? suffix,
    String? helper,
    String? error,
  }) => InputDecoration(
    constraints: const BoxConstraints(minHeight: PulsysSpacing.minTarget),
    hint: ExcludeSemantics(child: Text(hint)),
    maintainHintSize: false,
    suffixText: suffix,
    helper: helper == null ? null : Text(helper),
    error: error == null ? null : Text(error),
  );
}

class _PulseField extends StatelessWidget {
  const _PulseField({
    required this.label,
    required this.hint,
    required this.field,
    super.key,
  });

  final String label;
  final String hint;
  final TextField field;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      ExcludeSemantics(child: Text(label, style: PulsysTypography.label)),
      const SizedBox(height: PulsysSpacing.s1),
      Semantics(label: label, hint: hint, child: field),
    ],
  );
}
