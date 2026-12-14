import 'package:material_ui/material_ui.dart';

import '../../design/ambient_field.dart';
import '../../design/tokens/spacing.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_screen.dart';
import 'context_strip.dart';
import 'entry_controls.dart';
import 'overview_controller.dart';
import 'status_summary.dart';
import 'vital_card.dart';

class OverviewScreen extends StatelessWidget {
  const OverviewScreen({
    super.key,
    required this.motion,
    required this.controller,
    required this.onRecord,
    required this.onSymptom,
    required this.onFeeling,
    required this.onViewAlerts,
  });

  final AmbientMotion motion;
  final OverviewController controller;
  final ValueChanged<Indicator> onRecord;
  final ValueChanged<BodyZone> onSymptom;
  final VoidCallback onFeeling;
  final VoidCallback onViewAlerts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final snapshot = controller.snapshot;
    return LayoutBuilder(
      builder: (context, viewport) => SingleChildScrollView(
        key: const PageStorageKey<String>('today-scroll'),
        padding: const EdgeInsets.symmetric(
          horizontal: PulsysSpacing.s3,
          vertical: PulsysSpacing.s1,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 640,
              minHeight: (viewport.maxHeight - 8).clamp(0.0, 760.0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              spacing: viewport.maxHeight < 660
                  ? PulsysSpacing.s1
                  : PulsysSpacing.s2,
              children: <Widget>[
                _statusSummary(l10n, snapshot),
                if (snapshot?.overview case final overview?
                    when overview.alerts.isNotEmpty)
                  _alerts(l10n, overview.alerts.length),
                _bodyWithVitals(l10n, snapshot),
                ContextStrip(
                  key: const ValueKey('overview-context'),
                  result: controller.status,
                  onRecord: onRecord,
                ),
                EntryControls(
                  motion: motion,
                  key: const ValueKey('overview-assistant'),
                  onRecord: onRecord,
                  onFeeling: onFeeling,
                ),
                if (snapshot != null) OverviewNotices(snapshot: snapshot),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusSummary(AppLocalizations l10n, ZoneSnapshot? snapshot) {
    final notice = overviewResultNotice(
      l10n,
      controller.status,
      l10n.navEvaluation,
      previousAtUtc: snapshot?.evaluatedAtUtc,
    );
    return snapshot == null
        ? Text(notice ?? l10n.navLoadingStatus)
        : StatusSummary(snapshot: snapshot, notice: notice, compact: true);
  }

  Widget _bodyWithVitals(AppLocalizations l10n, ZoneSnapshot? snapshot) {
    final leading = _vitals(const <VitalIndicator>[
      VitalIndicator.pulse,
      VitalIndicator.pressure,
      VitalIndicator.oxygen,
      VitalIndicator.mood,
    ]);
    final trailing = _vitals(const <VitalIndicator>[
      VitalIndicator.temperature,
      VitalIndicator.glucose,
      VitalIndicator.sleep,
      VitalIndicator.nutrition,
    ]);
    return snapshot == null
        ? BodyStage(
            leading: leading,
            trailing: trailing,
            child: Text(
              controller.statusFailed ? l10n.bodyLoadError : l10n.bodyLoading,
            ),
          )
        : BodyPanel(
            snapshot: snapshot,
            leading: leading,
            trailing: trailing,
            onZonePressed: motion.selectZone,
            onSymptom: onSymptom,
          );
  }

  List<Widget> _vitals(List<VitalIndicator> indicators) => [
    for (final indicator in indicators)
      VitalCard(
        key: ValueKey<String>('overview-${indicator.name}-card'),
        indicator: indicator,
        compact: true,
        controller: controller,
        onOpen: () => onRecord(indicator.indicator),
      ),
  ];

  Widget _alerts(AppLocalizations l10n, int count) => FilledButton.icon(
    key: const ValueKey('overview-alerts'),
    onPressed: onViewAlerts,
    icon: const Icon(Icons.report_gmailerrorred_outlined),
    label: Text(l10n.entryAlertCount(count)),
  );
}
