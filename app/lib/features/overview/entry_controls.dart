import 'package:material_ui/material_ui.dart';

import '../../design/ambient_field.dart';
import '../../design/indicator_icon.dart';
import '../../design/surface.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../records/record_format.dart';
import 'microphone_preview.dart';

class EntryControls extends StatelessWidget {
  const EntryControls({
    super.key,
    required this.onRecord,
    required this.onFeeling,
    required this.motion,
  });

  final ValueChanged<Indicator> onRecord;
  final VoidCallback onFeeling;
  final AmbientMotion motion;

  Future<void> _chooseForm(BuildContext context) async {
    final choice = await showModalBottomSheet<Indicator>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _EntryChoices(),
    );
    if (context.mounted && choice != null) onRecord(choice);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final feeling = _EntryAction(
      key: const ValueKey('overview-feeling'),
      name: l10n.entryFeedback,
      label: l10n.overviewFeeling,
      icon: Icons.sentiment_satisfied_alt_outlined,
      onTap: onFeeling,
    );
    final type = _EntryAction(
      key: const ValueKey('overview-type'),
      name: l10n.overviewType,
      label: l10n.entryType,
      icon: Icons.edit_outlined,
      onTap: () => _chooseForm(context),
    );
    final mic = MicrophonePreview(motion: motion);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (MediaQuery.textScalerOf(context).scale(15) > 18 ||
            constraints.maxWidth < 320) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: PulsysSpacing.s2,
            children: [
              mic,
              Row(
                children: [
                  Expanded(child: feeling),
                  Expanded(child: type),
                ],
              ),
            ],
          );
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: PulsysSpacing.s2,
          children: [
            SizedBox(width: 62, child: feeling),
            Flexible(child: mic),
            SizedBox(width: 62, child: type),
          ],
        );
      },
    );
  }
}

class _EntryAction extends StatelessWidget {
  const _EntryAction({
    super.key,
    required this.name,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String name;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    excludeSemantics: true,
    label: name,
    onTap: onTap,
    child: TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size.square(PulsysSpacing.minTarget),
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: PulsysSpacing.s1,
        children: [
          Icon(icon, size: 20),
          Text(label, style: PulsysTypography.smallLabel),
        ],
      ),
    ),
  );
}

class _EntryChoices extends StatelessWidget {
  const _EntryChoices();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: FractionallySizedBox(
        heightFactor: .83,
        child: ListView(
          padding: const EdgeInsets.all(PulsysSpacing.s4),
          children: [
            Semantics(
              header: true,
              child: Text(l10n.entryPick, style: PulsysTypography.sectionTitle),
            ),
            const SizedBox(height: PulsysSpacing.s1),
            Text(l10n.overviewTypeHint, style: PulsysTypography.caption),
            _form(context, Indicator.symptom),
            for (final indicator in Indicator.values)
              if (indicator != Indicator.symptom) _form(context, indicator),
          ],
        ),
      ),
    );
  }

  Widget _form(BuildContext context, Indicator indicator) {
    final l10n = AppLocalizations.of(context);
    final symptom = indicator == Indicator.symptom;
    return Padding(
      padding: const EdgeInsets.only(top: PulsysSpacing.s2),
      child: PulsysSurface(
        key: ValueKey(symptom ? 'overview-symptom' : 'entry-${indicator.name}'),
        onTap: () => Navigator.pop(context, indicator),
        child: Row(
          spacing: PulsysSpacing.s3,
          children: [
            IndicatorIcon(indicator),
            Expanded(
              child: Text(
                symptom
                    ? l10n.entryRecordSymptom
                    : indicatorLabel(l10n, indicator),
                style: PulsysTypography.label,
              ),
            ),
            const Icon(Icons.chevron_right, size: 18),
          ],
        ),
      ),
    );
  }
}
