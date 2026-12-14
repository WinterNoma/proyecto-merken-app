import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/spacing.dart';
import '../../../design/tokens/typography.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../records/record_format.dart';
import 'crew_labels.dart';
import 'crew_telemetry_controller.dart';

class CrewTelemetry extends StatelessWidget {
  const CrewTelemetry({super.key, required this.controller});

  final CrewTelemetryController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s2,
        children: [
          CrewSectionTitle(l10n.crewTelemetryTitle),
          Text(l10n.crewTelemetryScope(CrewTelemetryController.readingLimit)),
          Text(l10n.crewTelemetryTimeNote),
          _ChainStatus(controller: controller),
          _MetricFilter(controller: controller),
          ..._readingWidgets(l10n),
        ],
      ),
    );
  }

  List<Widget> _readingWidgets(AppLocalizations l10n) =>
      switch (controller.readingsLoad) {
        TelemetryLoad.idle ||
        TelemetryLoad.loading => [CrewNotice(l10n.crewTelemetryLoading)],
        TelemetryLoad.failed => [
          CrewNotice(l10n.crewTelemetryFailed),
          OutlinedButton(
            onPressed: controller.loadReadings,
            child: Text(l10n.crewRetry),
          ),
        ],
        TelemetryLoad.ready when controller.points.isEmpty => [
          CrewNotice(l10n.crewTelemetryEmpty),
        ],
        TelemetryLoad.ready => [
          for (final point in controller.points) _ReadingCard(point: point),
        ],
      };
}

class _ChainStatus extends StatelessWidget {
  const _ChainStatus({required this.controller});

  final CrewTelemetryController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: [
        CrewSectionTitle(l10n.crewChainTitle),
        Text(l10n.crewChainScope),
        ..._checkWidgets(l10n),
      ],
    );
  }

  List<Widget> _checkWidgets(AppLocalizations l10n) {
    final check = controller.check;
    if (check != null) return _result(l10n, check);
    if (controller.checkLoad == TelemetryLoad.failed) {
      return [
        CrewNotice(l10n.crewChainFailed),
        OutlinedButton(
          onPressed: controller.checkChain,
          child: Text(l10n.crewRetry),
        ),
      ];
    }
    return [CrewNotice(l10n.crewChainLoading)];
  }

  List<Widget> _result(AppLocalizations l10n, TelemetryCheck check) {
    final through = check.throughReadingId;
    final firstBad = check.firstBadReadingId;
    if (check.ok && check.checked == 0) {
      return [CrewNotice(l10n.crewChainEmpty)];
    }
    return [
      CrewNotice(check.ok ? l10n.crewChainValid : l10n.crewChainInvalid),
      Text(l10n.crewChainCounts(check.checked, check.seriesChecked)),
      Text(
        through == null
            ? l10n.crewChainLimitUnknown
            : l10n.crewChainThrough(through),
      ),
      if (firstBad != null) Text(l10n.crewChainBad(firstBad)),
    ];
  }
}

typedef _MetricChoice = ({TelemetryMetric? metric});

class _MetricFilter extends StatelessWidget {
  const _MetricFilter({required this.controller});

  final CrewTelemetryController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return OutlinedButton(
      onPressed: () => _choose(context, l10n),
      child: Text(l10n.crewMetricFilter(_label(l10n, controller.metric))),
    );
  }

  Future<void> _choose(BuildContext context, AppLocalizations l10n) async {
    final choice = await showDialog<_MetricChoice>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(l10n.crewMetricFilter(_label(l10n, controller.metric))),
        children: [
          for (final metric in <TelemetryMetric?>[
            null,
            ...TelemetryMetric.values,
          ])
            SimpleDialogOption(
              onPressed: () =>
                  Navigator.of(dialogContext).pop((metric: metric)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: PulsysSpacing.minTarget,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Semantics(
                    selected: metric == controller.metric,
                    child: Text(_label(l10n, metric)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (context.mounted && choice != null) controller.filter(choice.metric);
  }

  String _label(AppLocalizations l10n, TelemetryMetric? metric) =>
      metric == null
      ? l10n.crewAllIndicators
      : telemetryMetricLabel(l10n, metric);
}

class _ReadingCard extends StatelessWidget {
  const _ReadingCard({required this.point});

  final TelemetryPoint point;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PulsysSpacing.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: PulsysSpacing.s1,
          children: [
            Text(
              telemetryMetricLabel(l10n, point.reading.metric),
              style: PulsysTypography.bodyStrong,
            ),
            Text(telemetryReadingLabel(l10n, point.reading)),
            Text(l10n.crewObserved(utcLabel(point.observedAtUtc))),
            Text(l10n.crewReadingId(point.readingId)),
          ],
        ),
      ),
    );
  }
}
