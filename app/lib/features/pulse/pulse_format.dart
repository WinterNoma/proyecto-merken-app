import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../design/theme.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'pulse_controller.dart';
import 'pulse_input_values.dart';

@immutable
final class StatusPresentation {
  const StatusPresentation({
    required this.tone,
    required this.icon,
    required this.label,
  });

  final PulsysTone tone;
  final IconData icon;
  final String label;
}

abstract final class PulseFormat {
  static final DateFormat _utcFormatter = DateFormat('dd MMM yyyy, HH:mm');

  static String utcTimestamp(DateTime instant) {
    return '${_utcFormatter.format(instant.toUtc())} UTC';
  }

  static String pointTimestamp(AppLocalizations l10n, PulsePoint point) {
    final time = _preciseUtcTimestamp(point.measuredAtUtc);
    return point.source.isObservationTime ? l10n.crewObserved(time) : time;
  }

  static String originalObservationTime(AppLocalizations l10n, DateTime time) =>
      l10n.formOriginalObservationTime(_preciseUtcTimestamp(time));

  static String readingSummary(
    AppLocalizations l10n,
    Bpm bpm,
    DateTime time, {
    required RecordSource? source,
    bool preciseTime = false,
  }) => switch (source) {
    null => l10n.pulseReadingSummary(
      bpm.format(),
      l10n.formReceiptTime(_preciseUtcTimestamp(time)),
    ),
    final timeSource when timeSource.isObservationTime =>
      l10n.pulseReadingSummary(
        bpm.format(),
        l10n.crewObserved(_preciseUtcTimestamp(time)),
      ),
    _ => l10n.pulseSavedReceipt(
      bpm.format(),
      preciseTime ? _preciseUtcTimestamp(time) : utcTimestamp(time),
    ),
  };

  static String _preciseUtcTimestamp(DateTime time) =>
      '${formatPreciseUtcInput(time)} UTC';

  static String recordSource(AppLocalizations l10n, RecordSource source) {
    return switch (source) {
      RecordSource.form => l10n.pulseSourceForm,
      RecordSource.text => l10n.pulseSourceText,
      RecordSource.voice => l10n.pulseSourceVoice,
      RecordSource.earth => l10n.pulseSourceEarth,
      RecordSource.garmin => l10n.pulseSourceGarmin,
      RecordSource.simulatedFeed => l10n.pulseSourceSimulatedFeed,
      RecordSource.simulatedFeedCorrection =>
        l10n.pulseSourceSimulatedFeedCorrection,
      RecordSource.simulationArchive => l10n.pulseSourceSimulationArchive,
    };
  }

  static String changeLabel(
    AppLocalizations l10n,
    TrendDirection? direction, {
    required bool persistent,
  }) => [
    l10n.statusChange,
    if (direction == TrendDirection.up) l10n.reasonsAbove,
    if (direction == TrendDirection.down) l10n.reasonsBelow,
    if (persistent) l10n.statusPersistent,
  ].join(' · ');

  static StatusPresentation pulseStatus(
    AppLocalizations l10n,
    PulseEvaluation evaluation,
  ) {
    switch (evaluation.status) {
      case EvaluationStatus.stable:
        return StatusPresentation(
          tone: PulsysTone.ok,
          icon: Icons.check_circle_outline,
          label: l10n.statusStable,
        );
      case EvaluationStatus.change:
        return StatusPresentation(
          tone: PulsysTone.warn,
          icon: Icons.warning_amber_rounded,
          label: changeLabel(
            l10n,
            evaluation.direction,
            persistent: evaluation.persistent,
          ),
        );
      case EvaluationStatus.alarm:
        return StatusPresentation(
          tone: PulsysTone.alarm,
          icon: Icons.error_outline,
          label: l10n.statusAlarm,
        );
      case EvaluationStatus.notEvaluated:
        return switch (evaluation.reason) {
          NotEvaluatedReason.noData => StatusPresentation(
            tone: PulsysTone.neutral,
            icon: Icons.remove_circle_outline,
            label: l10n.statusNoData,
          ),
          NotEvaluatedReason.stale => StatusPresentation(
            tone: PulsysTone.neutral,
            icon: Icons.schedule,
            label: l10n.statusStale,
          ),
          NotEvaluatedReason.tooFewData => StatusPresentation(
            tone: PulsysTone.neutral,
            icon: Icons.bar_chart,
            label: l10n.statusInsufficientHistory(
              evaluation.historyCount,
              evaluation.historyNeeded,
            ),
          ),
          NotEvaluatedReason.notApplicable => StatusPresentation(
            tone: PulsysTone.neutral,
            icon: Icons.info_outline,
            label: l10n.statusContextOnly,
          ),
          null => StatusPresentation(
            tone: PulsysTone.neutral,
            icon: Icons.remove_circle_outline,
            label: l10n.statusNotEvaluated,
          ),
        };
    }
  }

  static String warningMessage(
    AppLocalizations l10n,
    PulseWarning warning, {
    bool measurementTime = true,
  }) {
    return switch (warning.code) {
      PulseWarning.unusualValue => l10n.warningUnusualValue,
      PulseWarning.futureTimestamp when !measurementTime =>
        l10n.warningFutureReadingTime,
      PulseWarning.oldMeasurement when !measurementTime =>
        l10n.warningOldReadingTime,
      PulseWarning.futureTimestamp => l10n.warningFutureTimestamp,
      PulseWarning.oldMeasurement => l10n.warningOldMeasurement,
      _ => l10n.warningFallback(warning.code),
    };
  }

  static String? bpmErrorText(
    AppLocalizations l10n,
    BpmValidationError? error,
  ) {
    return switch (error) {
      BpmValidationError.required => l10n.errorBpmRequired,
      BpmValidationError.invalid => l10n.errorBpmInvalid,
      null => null,
    };
  }

  static String? timeErrorText(
    AppLocalizations l10n,
    TimeValidationError? error,
  ) {
    return switch (error) {
      TimeValidationError.invalidFormat => l10n.errorTimeInvalid,
      null => null,
    };
  }

  static String? noteErrorText(
    AppLocalizations l10n,
    NoteValidationError? error,
  ) {
    return switch (error) {
      NoteValidationError.tooLong => l10n.errorNoteTooLong,
      null => null,
    };
  }

  static String submitErrorText(AppLocalizations l10n, PulseSubmitError error) {
    return switch (error) {
      PulseSubmitError.idempotencyConflict => l10n.errorIdempotencyConflict,
      PulseSubmitError.actionExpired => l10n.errorActionExpired,
      PulseSubmitError.localServiceUnavailable =>
        l10n.errorLocalServiceUnavailable,
      PulseSubmitError.storageBusy => l10n.errorStorageBusy,
      PulseSubmitError.pendingAction => l10n.entryPendingReview,
      PulseSubmitError.notFoundReplaces => l10n.errorNotFoundReplaces,
      PulseSubmitError.genericSave => l10n.errorGenericSave,
    };
  }
}
