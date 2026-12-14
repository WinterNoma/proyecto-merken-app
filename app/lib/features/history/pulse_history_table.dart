import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'history_layout.dart';

class PulseHistoryTable extends StatelessWidget {
  const PulseHistoryTable({
    super.key,
    required this.points,
    required this.timestamp,
  });

  final List<PulsePoint> points;
  final String Function(DateTime) timestamp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasObservations = points.any(
      (point) => point.source.isObservationTime,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            l10n.historyReadings,
            style: PulsysTypography.componentHeading,
          ),
        ),
        PulsysSurface(
          padding: const EdgeInsets.all(PulsysSpacing.s3),
          child: LayoutBuilder(
            builder: (context, constraints) => _table(
              l10n,
              showTimeKinds: hasObservations,
              compact: !historyFitsColumns(context, constraints.maxWidth, 245),
            ),
          ),
        ),
      ],
    );
  }

  Widget _table(
    AppLocalizations l10n, {
    required bool showTimeKinds,
    required bool compact,
  }) => Semantics(
    key: const ValueKey<String>('history-readings-table'),
    container: true,
    explicitChildNodes: true,
    role: SemanticsRole.table,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _PulseRow(
          compact: compact,
          heading: true,
          time: _heading(
            showTimeKinds ? l10n.historyTimeAxis : l10n.historyMeasuredColumn,
          ),
          pulse: _heading(l10n.historyPulseColumn, endAligned: !compact),
        ),
        for (final point in points.reversed) ...<Widget>[
          const Divider(height: PulsysSpacing.s4),
          _reading(l10n, point, showTimeKinds: showTimeKinds, compact: compact),
        ],
      ],
    ),
  );

  Widget _heading(String title, {bool endAligned = false}) => Semantics(
    container: true,
    role: SemanticsRole.columnHeader,
    child: Text(
      title,
      style: PulsysTypography.label,
      textAlign: endAligned ? TextAlign.end : TextAlign.start,
    ),
  );

  Widget _reading(
    AppLocalizations l10n,
    PulsePoint point, {
    required bool showTimeKinds,
    required bool compact,
  }) {
    final time = timestamp(point.measuredAtUtc);
    final bpm = point.bpm.format();
    final timeLabel = point.source.isObservationTime
        ? l10n.crewObserved('$time UTC')
        : l10n.historyMeasuredLabel(time);
    final alignment = compact ? TextAlign.start : TextAlign.end;
    return _PulseRow(
      rowKey: ValueKey<String>('history-reading-${point.recordId}'),
      compact: compact,
      time: Semantics(
        container: true,
        excludeSemantics: true,
        role: SemanticsRole.cell,
        label: timeLabel,
        child: Text(
          showTimeKinds ? timeLabel : time,
          style: PulsysTypography.dataCaption,
        ),
      ),
      pulse: Semantics(
        container: true,
        excludeSemantics: true,
        role: SemanticsRole.cell,
        label: l10n.historyPulseLabel(bpm),
        value: point.isDemo ? l10n.pulseDemoTag : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '$bpm ${l10n.pulseBpmUnit}',
              style: PulsysTypography.dataBody,
              textAlign: alignment,
            ),
            if (point.isDemo)
              Text(
                l10n.pulseDemoTag,
                style: PulsysTypography.label,
                textAlign: alignment,
              ),
          ],
        ),
      ),
    );
  }
}

class _PulseRow extends StatelessWidget {
  const _PulseRow({
    this.rowKey,
    required this.compact,
    required this.time,
    required this.pulse,
    this.heading = false,
  });

  final Key? rowKey;
  final bool compact;
  final Widget time;
  final Widget pulse;
  final bool heading;

  @override
  Widget build(BuildContext context) => Semantics(
    key: rowKey,
    container: true,
    explicitChildNodes: true,
    role: SemanticsRole.row,
    child: compact ? _stacked() : _columns(),
  );

  Widget _stacked() => heading
      ? Wrap(
          spacing: PulsysSpacing.s4,
          runSpacing: PulsysSpacing.s1,
          children: <Widget>[time, pulse],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: PulsysSpacing.s1,
          children: <Widget>[time, pulse],
        );

  Widget _columns() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: PulsysSpacing.s3,
    children: <Widget>[
      Expanded(flex: 5, child: time),
      Expanded(flex: 3, child: pulse),
    ],
  );
}
