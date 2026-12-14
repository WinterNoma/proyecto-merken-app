import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'manual_form_page.dart';
import 'record_form.dart';
import 'record_format.dart';

class RecordScreen extends StatefulWidget {
  const RecordScreen({
    required this.api,
    required this.indicator,
    this.initialZone,
    this.correction,
    this.onHistoryChange,
    super.key,
  });

  final PulsysApi api;
  final Indicator indicator;
  final BodyZone? initialZone;
  final RecordPoint? correction;
  final VoidCallback? onHistoryChange;

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  late final _draft = RecordFormDraft(
    widget.indicator,
    initialZone: widget.initialZone,
    correction: widget.correction,
  );

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = indicatorLabel(l10n, _draft.indicator);
    final correction = widget.correction;
    return ManualFormPage(
      api: widget.api,
      onHistoryChange: widget.onHistoryChange,
      title: correction == null
          ? l10n.formRecordTitle(name)
          : l10n.formCorrectionTitle(name),
      submitLabel: correction == null
          ? l10n.pulseSaveAction
          : l10n.pulseCorrectAction,
      fields: correction?.isDemo ?? false
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: PulsysSpacing.s3,
              children: [
                PulsysStatus(
                  tone: PulsysTone.neutral,
                  label: l10n.pulseDemoTag,
                  icon: Icons.science_outlined,
                ),
                RecordForm(draft: _draft),
              ],
            )
          : RecordForm(draft: _draft),
      prepare: (key) => widget.api.journal.prepareRecord(_draft.input(key)),
      fieldLabel: _draft.fieldLabel,
    );
  }
}
