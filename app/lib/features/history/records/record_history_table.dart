import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/spacing.dart';
import '../../../design/tokens/typography.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../body/body_presentation.dart';
import '../../records/record_format.dart';
import 'record_history_trend.dart';

String recordHistoryStateLabel(
  AppLocalizations l10n,
  RecordPoint point,
  DateTime nowUtc,
) {
  if (hasFutureRecordTimestamp(point, nowUtc)) {
    return point.source.isObservationTime
        ? l10n.recordHistoryFutureObservation
        : l10n.recordHistoryFuture;
  }
  if (point.effective) return l10n.recordHistoryEffective;
  return point.supersededBy == null
      ? l10n.recordHistoryNonEffective
      : l10n.recordHistorySuperseded;
}

class RecordHistoryTable extends StatelessWidget {
  const RecordHistoryTable({
    super.key,
    required this.points,
    required this.nowUtc,
    required this.onOpen,
  });

  final List<RecordPoint> points;
  final DateTime nowUtc;
  final ValueChanged<RecordPoint> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Semantics(
            header: true,
            child: Text(
              l10n.historyReadings,
              style: PulsysTypography.componentHeading,
            ),
          ),
        ),
        SliverSemantics(
          key: const ValueKey<String>('record-history-table'),
          container: true,
          explicitChildNodes: true,
          role: SemanticsRole.table,
          sliver: SliverMainAxisGroup(
            slivers: <Widget>[
              SliverToBoxAdapter(child: _TableHeading(l10n: l10n)),
              SliverList.builder(
                addSemanticIndexes: false,
                itemCount: points.length,
                itemBuilder: (context, index) => _RecordRow(
                  point: points[index],
                  nowUtc: nowUtc,
                  onOpen: onOpen,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TableHeading extends StatelessWidget {
  const _TableHeading({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(
          PulsysSpacing.s2,
          PulsysSpacing.s2,
          PulsysSpacing.s2,
          0,
        ),
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          role: SemanticsRole.row,
          child: _TableColumns(
            reading: _label(l10n.recordHistoryReading),
            times: _label(l10n.historyTimeAxis),
          ),
        ),
      ),
      const Divider(height: PulsysSpacing.s3),
    ],
  );

  Widget _label(String text) => Semantics(
    container: true,
    role: SemanticsRole.columnHeader,
    child: Text(text, style: PulsysTypography.label),
  );
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({
    required this.point,
    required this.nowUtc,
    required this.onOpen,
  });

  final RecordPoint point;
  final DateTime nowUtc;
  final ValueChanged<RecordPoint> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final zone = recordBodyZone(point);
    final state = recordHistoryStateLabel(l10n, point, nowUtc);
    return Semantics(
      key: ValueKey<String>('record-history-reading-${point.recordId}'),
      container: true,
      explicitChildNodes: true,
      role: SemanticsRole.row,
      child: Column(
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () => onOpen(point),
            child: Padding(
              padding: const EdgeInsets.all(PulsysSpacing.s2),
              child: _TableColumns(
                reading: _cell(<Widget>[
                  _detailsAction(l10n),
                  if (zone != null) Text(zone.label(l10n)),
                  Text(state, style: PulsysTypography.caption),
                  if (point.isDemo)
                    Text(l10n.pulseDemoTag, style: PulsysTypography.label),
                ]),
                times: _cell(<Widget>[
                  Text(
                    recordTimeLabel(l10n, point.source),
                    style: PulsysTypography.label,
                  ),
                  Text(
                    utcLabel(point.measuredAtUtc),
                    style: PulsysTypography.dataCaption,
                  ),
                  Text(
                    l10n.recordHistoryRecorded,
                    style: PulsysTypography.label,
                  ),
                  Text(
                    utcLabel(point.loggedAtUtc),
                    style: PulsysTypography.dataCaption,
                  ),
                ]),
                trailing: true,
              ),
            ),
          ),
          const Divider(height: PulsysSpacing.s3),
        ],
      ),
    );
  }

  Widget _detailsAction(AppLocalizations l10n) => Semantics(
    button: true,
    hint: l10n.recordHistoryViewDetails,
    child: InkWell(
      onTap: () => onOpen(point),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: PulsysSpacing.minTarget),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            recordLabel(l10n, point.value),
            style: PulsysTypography.dataBody,
          ),
        ),
      ),
    ),
  );

  Widget _cell(List<Widget> children) => Semantics(
    container: true,
    role: SemanticsRole.cell,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: PulsysSpacing.s1,
      children: children,
    ),
  );
}

class _TableColumns extends StatelessWidget {
  const _TableColumns({
    required this.reading,
    required this.times,
    this.trailing = false,
  });

  final Widget reading;
  final Widget times;
  final bool trailing;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: PulsysSpacing.s2,
    children: <Widget>[
      Expanded(flex: 2, child: reading),
      Expanded(flex: 3, child: times),
      if (trailing)
        const Icon(Icons.chevron_right, size: PulsysSpacing.iconSize)
      else
        const SizedBox(width: PulsysSpacing.iconSize),
    ],
  );
}
