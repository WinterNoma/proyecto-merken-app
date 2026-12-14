import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';
import '../pulse/pulse_input_values.dart';

final _utcFraction = RegExp(
  r'^(.*:\d{2}:\d{2})\.(\d{1,6})Z?$',
  caseSensitive: false,
);

String formUtcInput(DateTime? instant) {
  if (instant == null) {
    return '';
  }
  final utc = instant.toUtc();
  final minutes = formatUtcInput(utc);
  if (utc.second == 0 && utc.millisecond == 0 && utc.microsecond == 0) {
    return minutes;
  }
  final iso = utc.toIso8601String();
  final end = utc.millisecond == 0 && utc.microsecond == 0
      ? 19
      : iso.length - 1;
  return '$minutes${iso.substring(16, end)}';
}

DateTime? parseFormUtc(String raw) {
  final text = raw.trim();
  final fraction = _utcFraction.firstMatch(text);
  if (fraction == null) {
    return parseUtcInput(text);
  }
  final base = parseUtcInput(fraction.group(1)!);
  final microseconds = int.parse(fraction.group(2)!.padRight(6, '0'));
  return base?.add(Duration(microseconds: microseconds));
}

double? parseFormDecimal(String raw) {
  final value = double.tryParse(raw.trim().replaceAll(',', '.'));
  return value != null && value.isFinite ? value : null;
}

int? parseFormScore(String raw) {
  final value = int.tryParse(raw.trim(), radix: 10);
  return value != null && value >= 0 && value <= 10 ? value : null;
}

String? optionalFormText(String text) => text.isEmpty ? null : text;

enum ManualInputKind { text, decimal, score, utcOptional, utcRequired }

class ManualInput extends StatelessWidget {
  const ManualInput({
    required this.label,
    required this.controller,
    this.kind = ManualInputKind.text,
    this.helper,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final ManualInputKind kind;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isTime =
        kind == ManualInputKind.utcOptional ||
        kind == ManualInputKind.utcRequired;
    return TextFormField(
      controller: controller,
      maxLines: kind == ManualInputKind.text ? 3 : 1,
      minLines: 1,
      autocorrect: kind == ManualInputKind.text,
      enableSuggestions: kind == ManualInputKind.text,
      keyboardType: switch (kind) {
        ManualInputKind.decimal => const TextInputType.numberWithOptions(
          decimal: true,
          signed: true,
        ),
        ManualInputKind.score => TextInputType.number,
        ManualInputKind.text => TextInputType.multiline,
        _ => TextInputType.text,
      },
      validator: (value) => _validate(l10n, value ?? ''),
      decoration: InputDecoration(
        labelText: label,
        hintText: isTime ? l10n.pulseTimeHint : null,
        helperText: helper,
        helperMaxLines: 4,
        errorMaxLines: 4,
      ),
    );
  }

  String? _validate(AppLocalizations l10n, String raw) => switch (kind) {
    ManualInputKind.decimal when parseFormDecimal(raw) == null =>
      l10n.formDecimalRequired,
    ManualInputKind.score when parseFormScore(raw) == null =>
      l10n.formScoreRequired,
    ManualInputKind.utcOptional when raw.trim().isEmpty => null,
    ManualInputKind.utcOptional || ManualInputKind.utcRequired
        when parseFormUtc(raw) == null =>
      l10n.formTimeRequired,
    _ => null,
  };
}

class ManualZoneField extends StatelessWidget {
  const ManualZoneField({
    required this.value,
    this.onChanged,
    this.requiredZone = false,
    super.key,
  });

  final BodyZone? value;
  final ValueChanged<BodyZone?>? onChanged;
  final bool requiredZone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DropdownButtonFormField<BodyZone>(
      initialValue: value,
      isExpanded: true,
      itemHeight: null,
      decoration: InputDecoration(
        labelText: requiredZone ? l10n.formZoneRequired : l10n.formZoneOptional,
      ),
      items: <DropdownMenuItem<BodyZone>>[
        if (!requiredZone)
          DropdownMenuItem<BodyZone>(child: Text(l10n.formNoSelection)),
        for (final zone in BodyZone.values)
          DropdownMenuItem<BodyZone>(
            value: zone,
            child: Text(zone.label(l10n)),
          ),
      ],
      onChanged: onChanged,
      validator: (zone) =>
          requiredZone && zone == null ? l10n.formZoneError : null,
    );
  }
}
