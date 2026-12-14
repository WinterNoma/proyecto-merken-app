import '../../platform/pulsys_api.dart';
import 'pulse_input_values.dart';

enum BpmValidationError { required, invalid }

enum TimeValidationError { invalidFormat }

enum NoteValidationError { tooLong }

const int maxPulseNoteLength = 2000;

typedef PulseFormValidation = ({
  PulseInput? input,
  BpmValidationError? bpmError,
  TimeValidationError? measuredAtError,
  NoteValidationError? noteError,
});

PulseFormValidation validatePulseForm({
  required String key,
  required String bpmText,
  required String measuredAtText,
  required String noteText,
  DateTime? preservedMeasuredAtUtc,
  String? replaces,
}) {
  final trimmedBpm = bpmText.trim();
  final bpm = _parseBpm(trimmedBpm);
  final bpmError = bpm == null
      ? (trimmedBpm.isEmpty
            ? BpmValidationError.required
            : BpmValidationError.invalid)
      : null;
  final measuredAtUtc = preservedMeasuredAtUtc ?? parseUtcInput(measuredAtText);
  final measuredAtError =
      measuredAtText.trim().isNotEmpty && measuredAtUtc == null
      ? TimeValidationError.invalidFormat
      : null;
  final note = noteText.trim();
  final noteError = note.runes.length > maxPulseNoteLength
      ? NoteValidationError.tooLong
      : null;

  final input = bpm == null || measuredAtError != null || noteError != null
      ? null
      : PulseInput(
          key: key,
          bpm: bpm,
          measuredAtUtc: measuredAtUtc,
          note: note.isEmpty ? null : note,
          replaces: replaces,
        );
  return (
    input: input,
    bpmError: bpmError,
    measuredAtError: measuredAtError,
    noteError: noteError,
  );
}

Bpm? _parseBpm(String trimmed) {
  final normalized = trimmed.contains(',') && !trimmed.contains('.')
      ? trimmed.replaceFirst(',', '.')
      : trimmed;
  final parsed = double.tryParse(normalized);
  return parsed == null ? null : Bpm.tryFrom(parsed);
}
