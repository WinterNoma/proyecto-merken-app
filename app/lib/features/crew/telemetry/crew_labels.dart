import 'package:material_ui/material_ui.dart' hide ContextAction;

import '../../../design/surface.dart';
import '../../../design/theme.dart';
import '../../../design/tokens/typography.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../records/record_format.dart';

String crewOriginLabel(AppLocalizations l10n, CrewOrigin origin) =>
    switch (origin) {
      CrewOrigin.simulatedFeed => l10n.crewFeedSource,
      CrewOrigin.simulationArchive => l10n.crewArchiveSource,
    };

String crewContextLabel(AppLocalizations l10n, ContextAction? assessment) =>
    switch (assessment) {
      ContextAction.notAssessed => l10n.crewSimContextUnassessed,
      ContextAction.reviewMedical => l10n.crewSimContextMedical,
      ContextAction.immediateProtocol => l10n.crewSimContextImmediate,
      null => l10n.crewSimContextMissing,
    };

String telemetryMetricLabel(AppLocalizations l10n, TelemetryMetric metric) =>
    switch (metric) {
      TelemetryMetric.heartRate => l10n.pulseScreenTitle,
      TelemetryMetric.oxygenInBlood => l10n.crewMetricOxygen,
      TelemetryMetric.bloodPressure => l10n.crewMetricPressure,
      TelemetryMetric.glucose => l10n.navGlucose,
      TelemetryMetric.bodyTemperature => l10n.readingTemperature,
      TelemetryMetric.sleep => l10n.navSleep,
      TelemetryMetric.mood => l10n.navMood,
      TelemetryMetric.hrv => l10n.crewMetricHrv,
      TelemetryMetric.bodyBattery => l10n.crewMetricBattery,
      TelemetryMetric.distanceFromEarth => l10n.crewMetricDistance,
    };

String telemetryReadingLabel(AppLocalizations l10n, TelemetryReading reading) =>
    switch (reading) {
      ScalarReading(:final value, :final unit) when unit.isEmpty =>
        recordNumber(value),
      ScalarReading(:final value, :final unit) => l10n.crewReadingValue(
        recordNumber(value),
        unit,
      ),
      PressureReading(:final systolicMmHg, :final diastolicMmHg) =>
        l10n.crewReadingValue(
          '${recordNumber(systolicMmHg)}/${recordNumber(diastolicMmHg)}',
          l10n.readingPressureUnit,
        ),
      MoodReading(:final label) => label,
    };

class CrewSectionTitle extends StatelessWidget {
  const CrewSectionTitle(this.label, {super.key, this.liveRegion = false});

  final String label;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    liveRegion: liveRegion,
    child: Text(label, style: PulsysTypography.componentHeading),
  );
}

class CrewNotice extends StatelessWidget {
  const CrewNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: PulsysStatus(
      tone: PulsysTone.neutral,
      label: message,
      icon: Icons.info_outline,
    ),
  );
}
