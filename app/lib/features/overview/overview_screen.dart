import 'package:material_ui/material_ui.dart';

import '../../design/tokens/spacing.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_screen.dart';
import '../records/record_format.dart';
import 'overview_controller.dart';
import 'status_summary.dart';
import 'vital_card.dart';

class OverviewScreen extends StatelessWidget {
  const OverviewScreen({
    super.key,
    required this.controller,
    required this.onRecord,
    required this.onSymptom,
    required this.onFeeling,
    required this.onViewAlerts,
  });

  final OverviewController controller;
  final ValueChanged<Indicator> onRecord;
  final ValueChanged<BodyZone> onSymptom;
  final VoidCallback onFeeling;
  final VoidCallback onViewAlerts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final snapshot = controller.snapshot;
    return SingleChildScrollView(
      key: const PageStorageKey<String>('today-scroll'),
      padding: const EdgeInsets.all(PulsysSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _statusSummary(l10n, snapshot),
          if (snapshot != null) const SizedBox(height: PulsysSpacing.s3),
          _bodyWithVitals(l10n, snapshot),
          const SizedBox(height: PulsysSpacing.s4),
          _contextValues(l10n, snapshot?.overview),
          const SizedBox(height: PulsysSpacing.s4),
          _assistantPlaceholder(l10n),
        ],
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
        : StatusSummary(snapshot: snapshot, notice: notice);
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
            onSymptom: onSymptom,
          );
  }

  Widget _vitals(List<VitalIndicator> indicators) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (final indicator in indicators) ...<Widget>[
        VitalCard(
          key: ValueKey<String>('overview-${indicator.name}-card'),
          indicator: indicator,
          compact: true,
          controller: controller,
          onOpen: () => onRecord(indicator.indicator),
        ),
        const SizedBox(height: PulsysSpacing.s3),
      ],
    ],
  );
  Widget _contextValues(
    AppLocalizations l10n,
    HealthOverview? overview,
  ) => Wrap(
    key: const ValueKey<String>('overview-context'),
    spacing: PulsysSpacing.s3,
    runSpacing: PulsysSpacing.s2,
    children: <Widget>[
      for (final indicator in const [
        Indicator.spaceRadiation,
        Indicator.distanceFromEarth,
      ])
        OutlinedButton(
          key: ValueKey('overview-${indicator.name}'),
          onPressed: () => onRecord(indicator),
          child: Text(
            _contextLabel(l10n, indicator, overview?.contextFor(indicator)),
          ),
        ),
      if (overview == null) Text(l10n.navContextValue(l10n.navSynchronization)),
      OutlinedButton(
        key: const ValueKey('overview-symptom'),
        onPressed: () => onRecord(Indicator.symptom),
        child: Text(l10n.entryRecordSymptom),
      ),
      OutlinedButton(
        key: const ValueKey('overview-feeling'),
        onPressed: onFeeling,
        child: Text(l10n.entryFeedback),
      ),
      if (overview != null && overview.alerts.isNotEmpty)
        FilledButton(
          key: const ValueKey('overview-alerts'),
          onPressed: onViewAlerts,
          child: Text(
            '${l10n.entryViewAlerts} · ${l10n.entryAlertCount(overview.alerts.length)}',
          ),
        ),
    ],
  );

  String _contextLabel(
    AppLocalizations l10n,
    Indicator indicator,
    ContextReading? reading,
  ) {
    final label = indicatorLabel(l10n, indicator);
    final value = reading?.latestValue;
    if (value == null) return l10n.navContextValue(label);
    return '$label · ${recordLabel(l10n, value)}';
  }
}

Widget _assistantPlaceholder(AppLocalizations l10n) => Column(
  key: const ValueKey<String>('overview-assistant'),
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: <Widget>[
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        IconButton(
          onPressed: null,
          tooltip: l10n.navHoldToTalk,
          icon: const Icon(Icons.mic_none),
        ),
        const SizedBox(width: PulsysSpacing.s2),
        Expanded(
          child: TextField(
            enabled: false,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: l10n.navAssistantHint,
              helperText: l10n.navComingSoon,
            ),
          ),
        ),
      ],
    ),
  ],
);
