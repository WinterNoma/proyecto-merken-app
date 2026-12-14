import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'manual_form_fields.dart';
import 'record_format.dart';

final class RecordFormDraft {
  RecordFormDraft(
    Indicator indicator, {
    BodyZone? initialZone,
    RecordPoint? correction,
  }) : indicator = correction?.value.indicator ?? indicator,
       _correction = correction,
       zone = switch (correction?.value) {
         SymptomValue(:final bodyZone) => bodyZone,
         null => initialZone,
         _ => null,
       },
       quality = switch (correction?.value) {
         SleepValue(:final quality) => quality,
         _ => null,
       } {
    final original = correction?.value;
    primary.text = _primaryValue(original) ?? '';
    if (originalObservationAtUtc == null) {
      time.text = formUtcInput(correction?.measuredAtUtc);
    }
    note.text = correction?.note ?? '';
    switch (original) {
      case BloodPressureValue(:final diastolicMmHg):
        diastolic.text = diastolicMmHg.toString();
      case SleepValue(:final windowStartUtc, :final windowEndUtc):
        sleepStart.text = formUtcInput(windowStartUtc);
        sleepEnd.text = formUtcInput(windowEndUtc);
      case SymptomValue(:final description):
        this.description.text = description ?? '';
      default:
        break;
    }
  }

  final Indicator indicator;
  final RecordPoint? _correction;
  final primary = TextEditingController();
  final diastolic = TextEditingController();
  final time = TextEditingController();
  final note = TextEditingController();
  final sleepStart = TextEditingController();
  final sleepEnd = TextEditingController();
  final description = TextEditingController();
  SleepQuality? quality;
  BodyZone? zone;

  bool get isCorrection => _correction != null;

  DateTime? get originalObservationAtUtc {
    final correction = _correction;
    return correction != null && correction.source.isObservationTime
        ? correction.measuredAtUtc
        : null;
  }

  RecordInput input(String key) => RecordInput(
    key: key,
    value: _value(),
    measuredAtUtc: time.text.trim().isEmpty
        ? originalObservationAtUtc
        : parseFormUtc(time.text),
    note: _keepOriginalText(note.text, _correction?.note),
    replaces: _correction?.recordId,
  );

  RecordValue _value() => switch (indicator) {
    Indicator.heartRate => HeartRateValue(bpm: _decimal(primary)),
    Indicator.bloodPressure => BloodPressureValue(
      systolicMmHg: _decimal(primary),
      diastolicMmHg: _decimal(diastolic),
    ),
    Indicator.bodyTemperature => BodyTemperatureValue(
      celsius: _decimal(primary),
    ),
    Indicator.glucose => GlucoseValue(mgDl: _decimal(primary)),
    Indicator.sleep => SleepValue(
      hours: _decimal(primary),
      quality: quality,
      windowStartUtc: parseFormUtc(sleepStart.text)!,
      windowEndUtc: parseFormUtc(sleepEnd.text)!,
    ),
    Indicator.mood => MoodValue(score: parseFormScore(primary.text)!),
    Indicator.oxygenInBlood => OxygenInBloodValue(
      percentage: _decimal(primary),
    ),
    Indicator.spaceRadiation => SpaceRadiationValue(usvH: _decimal(primary)),
    Indicator.distanceFromEarth => DistanceFromEarthValue(
      km: _decimal(primary),
    ),
    Indicator.nutrition => NutritionValue(kcal: _decimal(primary)),
    Indicator.symptom => SymptomValue(
      bodyZone: zone!,
      score: parseFormScore(primary.text)!,
      description: _keepOriginalText(description.text, _originalDescription),
    ),
  };

  String? get _originalDescription => switch (_correction?.value) {
    SymptomValue(:final description) => description,
    _ => null,
  };

  static double _decimal(TextEditingController input) =>
      parseFormDecimal(input.text)!;

  static String? _keepOriginalText(String text, String? original) =>
      text == original ? original : optionalFormText(text);

  static String? _primaryValue(RecordValue? value) {
    final amount = switch (value) {
      HeartRateValue(:final bpm) => bpm,
      BloodPressureValue(:final systolicMmHg) => systolicMmHg,
      BodyTemperatureValue(:final celsius) => celsius,
      GlucoseValue(:final mgDl) => mgDl,
      SleepValue(:final hours) => hours,
      MoodValue(:final score) => score,
      OxygenInBloodValue(:final percentage) => percentage,
      SpaceRadiationValue(:final usvH) => usvH,
      DistanceFromEarthValue(:final km) => km,
      NutritionValue(:final kcal) => kcal,
      SymptomValue(:final score) => score,
      null => null,
    };
    return amount?.toString();
  }

  String primaryLabel(AppLocalizations l10n) => switch (indicator) {
    Indicator.bloodPressure => l10n.formValueWithUnit(
      l10n.formSystolic,
      indicatorUnit(l10n, indicator),
    ),
    Indicator.mood => l10n.formMoodScore,
    Indicator.symptom => l10n.formSymptomScore,
    _ => l10n.formValueWithUnit(
      indicatorLabel(l10n, indicator),
      indicatorUnit(l10n, indicator),
    ),
  };

  String? fieldLabel(AppLocalizations l10n, String field) =>
      switch (field.replaceFirst(_valuePrefix, '')) {
        'note' => l10n.pulseNoteLabel,
        ApiFields.measuredAtMs => _timeLabel(l10n),
        'window_start' => l10n.formSleepStart,
        'window_end' => l10n.formSleepEnd,
        'quality' => l10n.formSleepQuality,
        'body_zone' => l10n.formZoneRequired,
        'description' => l10n.formSymptomDescription,
        'diastolic' => _diastolicLabel(l10n),
        'bpm' ||
        'systolic' ||
        'celsius' ||
        'mg_dl' ||
        'hours' ||
        'score' ||
        'percentage' ||
        'usv_h' ||
        'km' ||
        'kcal' => primaryLabel(l10n),
        _ => null,
      };

  static final _valuePrefix = RegExp(r'^value\.');

  String _timeLabel(AppLocalizations l10n) => originalObservationAtUtc == null
      ? l10n.formMeasuredTime
      : l10n.formReplacementMeasurementTime;

  String _diastolicLabel(AppLocalizations l10n) => l10n.formValueWithUnit(
    l10n.formDiastolic,
    indicatorUnit(l10n, indicator),
  );

  void dispose() {
    primary.dispose();
    diastolic.dispose();
    time.dispose();
    note.dispose();
    sleepStart.dispose();
    sleepEnd.dispose();
    description.dispose();
  }
}

class RecordForm extends StatelessWidget {
  const RecordForm({required this.draft, super.key});

  final RecordFormDraft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s3,
      children: [
        PulsysSurface(
          elevated: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: PulsysSpacing.s3,
            children: _readingFields(l10n),
          ),
        ),
        PulsysSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: PulsysSpacing.s3,
            children: _contextFields(l10n),
          ),
        ),
      ],
    );
  }

  List<Widget> _readingFields(AppLocalizations l10n) => [
    if (draft.indicator == Indicator.symptom)
      ManualZoneField(
        key: const ValueKey<String>('record-zone'),
        value: draft.zone,
        requiredZone: true,
        onChanged: draft.isCorrection ? null : (zone) => draft.zone = zone,
      ),
    _primary(l10n),
    if (draft.indicator == Indicator.bloodPressure)
      ManualInput(
        key: const ValueKey<String>('record-diastolic'),
        controller: draft.diastolic,
        label: draft._diastolicLabel(l10n),
        kind: ManualInputKind.decimal,
      ),
    if (draft.indicator == Indicator.sleep) ..._sleepFields(l10n),
    if (draft.indicator == Indicator.symptom)
      ManualInput(
        key: const ValueKey<String>('record-description'),
        controller: draft.description,
        label: l10n.formSymptomDescription,
      ),
  ];

  List<Widget> _contextFields(AppLocalizations l10n) => [
    Semantics(
      header: true,
      child: Text(
        l10n.formTimeAndNote,
        style: PulsysTypography.componentHeading,
      ),
    ),
    if (draft.originalObservationAtUtc case final time?)
      Text(
        l10n.formOriginalObservationTime(utcLabel(time)),
        style: PulsysTypography.body,
      ),
    ManualInput(
      key: const ValueKey<String>('record-time'),
      controller: draft.time,
      label: draft._timeLabel(l10n),
      helper: draft.originalObservationAtUtc == null
          ? l10n.pulseTimeHelper
          : l10n.formKeepObservationTime,
      kind: ManualInputKind.utcOptional,
    ),
    ManualInput(
      key: const ValueKey<String>('record-note'),
      controller: draft.note,
      label: l10n.pulseNoteLabel,
    ),
  ];

  Widget _primary(AppLocalizations l10n) {
    final helper = switch (draft.indicator) {
      Indicator.mood => l10n.formMoodScale,
      Indicator.symptom => l10n.formSymptomScale,
      _ => null,
    };
    return ManualInput(
      key: const ValueKey<String>('record-primary'),
      label: draft.primaryLabel(l10n),
      controller: draft.primary,
      kind: helper == null ? ManualInputKind.decimal : ManualInputKind.score,
      helper: helper,
    );
  }

  List<Widget> _sleepFields(AppLocalizations l10n) => [
    ManualInput(
      key: const ValueKey<String>('record-sleep-start'),
      controller: draft.sleepStart,
      label: l10n.formSleepStart,
      helper: l10n.formTimeFormat,
      kind: ManualInputKind.utcRequired,
    ),
    ManualInput(
      key: const ValueKey<String>('record-sleep-end'),
      controller: draft.sleepEnd,
      label: l10n.formSleepEnd,
      kind: ManualInputKind.utcRequired,
    ),
    ManualFieldLabel(
      label: l10n.formSleepQuality,
      builder: (focusNode) => DropdownButtonFormField<SleepQuality>(
        key: const ValueKey<String>('record-sleep-quality'),
        focusNode: focusNode,
        initialValue: draft.quality,
        isExpanded: true,
        isDense: false,
        itemHeight: null,
        items: [
          DropdownMenuItem<SleepQuality>(child: Text(l10n.formNoSelection)),
          for (final quality in SleepQuality.values)
            DropdownMenuItem<SleepQuality>(
              value: quality,
              child: Text(sleepQualityLabel(l10n, quality)),
            ),
        ],
        onChanged: (quality) => draft.quality = quality,
      ),
    ),
  ];
}
