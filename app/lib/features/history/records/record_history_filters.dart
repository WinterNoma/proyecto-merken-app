import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/spacing.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../body/body_presentation.dart';
import 'record_history_controller.dart';

class RecordHistoryFilters extends StatelessWidget {
  const RecordHistoryFilters({super.key, required this.controller});

  final RecordHistoryController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s3,
      children: <Widget>[
        Wrap(
          spacing: PulsysSpacing.s2,
          runSpacing: PulsysSpacing.s1,
          children: <Widget>[
            for (final range in RecordHistoryRange.values)
              ChoiceChip(
                label: Text(_label(l10n, range)),
                selected: controller.range == range,
                onSelected: (_) => controller.selectRange(range),
              ),
          ],
        ),
        if (controller.indicator == Indicator.symptom) _zoneFilter(l10n),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(l10n.recordHistoryShowSuperseded),
          value: controller.includeSuperseded,
          onChanged: (include) =>
              controller.showSuperseded(include: include ?? false),
        ),
      ],
    );
  }

  Widget _zoneFilter(AppLocalizations l10n) => InputDecorator(
    decoration: InputDecoration(
      labelText: l10n.recordHistoryZone,
      border: const OutlineInputBorder(),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<BodyZone>(
        key: const ValueKey<String>('record-history-zone'),
        isExpanded: true,
        value: controller.zone,
        hint: Text(l10n.recordHistoryAllZones),
        items: <DropdownMenuItem<BodyZone>>[
          DropdownMenuItem<BodyZone>(child: Text(l10n.recordHistoryAllZones)),
          for (final zone in BodyZone.values)
            DropdownMenuItem<BodyZone>(
              value: zone,
              child: Text(zone.label(l10n)),
            ),
        ],
        onChanged: controller.selectZone,
      ),
    ),
  );

  String _label(AppLocalizations l10n, RecordHistoryRange range) =>
      switch (range) {
        RecordHistoryRange.all => l10n.recordHistoryAllTime,
        RecordHistoryRange.hours6 => l10n.historyRange6Hours,
        RecordHistoryRange.hours24 => l10n.historyRange24Hours,
        RecordHistoryRange.days7 => l10n.historyRange7Days,
      };
}
