import 'package:material_ui/material_ui.dart';

import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';
import '../pulse/pulse_input_values.dart';

String formUtcInput(DateTime? instant) =>
    instant == null ? '' : formatPreciseUtcInput(instant);

DateTime? parseFormUtc(String raw) => parseUtcInput(raw);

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
    final isText = kind == ManualInputKind.text;
    final help = helper;
    return ManualFieldLabel(
      label: label,
      builder: (focusNode) => TextFormField(
        focusNode: focusNode,
        controller: controller,
        style: isText ? PulsysTypography.body : PulsysTypography.dataBody,
        maxLines: isText ? 3 : 1,
        minLines: isText ? 2 : 1,
        autocorrect: isText,
        enableSuggestions: isText,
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
        errorBuilder: (_, error) => Text(error),
        decoration: InputDecoration(
          hint: isTime ? Text(l10n.pulseTimeHint) : null,
          helper: help == null
              ? null
              : Text(help, style: PulsysTypography.caption),
        ),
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
    final items = <DropdownMenuItem<BodyZone>>[
      if (!requiredZone)
        DropdownMenuItem<BodyZone>(
          child: Text(l10n.formNoSelection, style: PulsysTypography.body),
        ),
      for (final zone in BodyZone.values)
        DropdownMenuItem<BodyZone>(
          value: zone,
          child: Text(zone.label(l10n), style: PulsysTypography.body),
        ),
    ];
    return ManualFieldLabel(
      label: requiredZone ? l10n.formZoneRequired : l10n.formZoneOptional,
      builder: (focusNode) => DropdownButtonFormField<BodyZone>(
        focusNode: focusNode,
        initialValue: value,
        isExpanded: true,
        isDense: false,
        itemHeight: null,
        icon: onChanged == null
            ? const Icon(
                Icons.lock_outline,
                color: PulsysColors.textMuted,
                size: PulsysSpacing.iconSize,
              )
            : null,
        items: items,
        onChanged: onChanged,
        validator: (zone) =>
            requiredZone && zone == null ? l10n.formZoneError : null,
        errorBuilder: (_, error) => Text(error),
      ),
    );
  }
}

class ManualFieldLabel extends StatefulWidget {
  const ManualFieldLabel({
    required this.label,
    required this.builder,
    super.key,
  });

  final String label;
  final Widget Function(FocusNode focusNode) builder;

  static FocusNode? focusNodeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_ManualFieldFocus>()?.node;

  @override
  State<ManualFieldLabel> createState() => _ManualFieldLabelState();
}

class _ManualFieldLabelState extends State<ManualFieldLabel> {
  final _node = FocusNode();

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: PulsysSpacing.s1,
    children: [
      ExcludeSemantics(
        child: Text(widget.label, style: PulsysTypography.label),
      ),
      MergeSemantics(
        child: Semantics(
          label: widget.label,
          child: _ManualFieldFocus(node: _node, child: widget.builder(_node)),
        ),
      ),
    ],
  );
}

class _ManualFieldFocus extends InheritedWidget {
  const _ManualFieldFocus({required this.node, required super.child});

  final FocusNode node;

  @override
  bool updateShouldNotify(_ManualFieldFocus oldWidget) =>
      oldWidget.node != node;
}
