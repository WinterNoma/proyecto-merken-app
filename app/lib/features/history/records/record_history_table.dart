import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/colors.dart';
import '../../../design/tokens/spacing.dart';
import '../../../design/tokens/typography.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../body/body_presentation.dart';
import '../../records/record_format.dart';
import '../history_layout.dart';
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
          child: Padding(
            padding: const EdgeInsets.only(bottom: PulsysSpacing.s2),
            child: Semantics(
              header: true,
              child: Text(
                l10n.historyReadings,
                style: PulsysTypography.componentHeading,
              ),
            ),
          ),
        ),
        DecoratedSliver(
          decoration: BoxDecoration(
            color: PulsysColors.surface.withValues(alpha: 0.9),
            border: Border.all(color: PulsysColors.divider),
            borderRadius: const BorderRadius.all(
              Radius.circular(PulsysRadii.lg),
            ),
          ),
          sliver: _table(),
        ),
      ],
    );
  }

  Widget _table() => SliverSemantics(
    key: const ValueKey<String>('record-history-table'),
    container: true,
    explicitChildNodes: true,
    role: SemanticsRole.table,
    sliver: SliverPadding(
      padding: const EdgeInsets.all(PulsysSpacing.s1),
      sliver: SliverMainAxisGroup(
        slivers: <Widget>[
          const SliverToBoxAdapter(child: _TableHeading()),
          SliverList.builder(
            addSemanticIndexes: false,
            itemCount: points.length,
            itemBuilder: (context, index) {
              final point = points[index];
              return _RecordRow(
                key: ValueKey<String>(point.recordId),
                point: point,
                nowUtc: nowUtc,
                onOpen: onOpen,
                dividerAfter: index + 1 < points.length,
              );
            },
          ),
        ],
      ),
    ),
  );
}

class _TableHeading extends StatelessWidget {
  const _TableHeading();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PulsysSpacing.s3,
            vertical: PulsysSpacing.s2,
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
        const Divider(height: PulsysSpacing.s1),
      ],
    );
  }

  Widget _label(String text) => Semantics(
    container: true,
    role: SemanticsRole.columnHeader,
    child: Text(text, style: PulsysTypography.label),
  );
}

class _RecordRow extends StatefulWidget {
  const _RecordRow({
    super.key,
    required this.point,
    required this.nowUtc,
    required this.onOpen,
    required this.dividerAfter,
  });

  final RecordPoint point;
  final DateTime nowUtc;
  final ValueChanged<RecordPoint> onOpen;
  final bool dividerAfter;

  @override
  State<_RecordRow> createState() => _RecordRowState();
}

class _RecordRowState extends State<_RecordRow> {
  bool _focused = false;

  void _open() => widget.onOpen(widget.point);

  @override
  Widget build(BuildContext context) {
    final point = widget.point;
    return Semantics(
      key: ValueKey<String>('record-history-reading-${point.recordId}'),
      container: true,
      explicitChildNodes: true,
      role: SemanticsRole.row,
      child: Column(
        children: <Widget>[
          _rowAction(context),
          if (widget.dividerAfter) const Divider(height: 1),
        ],
      ),
    );
  }

  Widget _rowAction(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(PulsysRadii.md));
    final l10n = AppLocalizations.of(context);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: _focused
            ? Border.all(color: PulsysColors.focus, width: PulsysBorders.focus)
            : null,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _open,
        child: Padding(
          padding: const EdgeInsets.all(PulsysSpacing.s3),
          child: _TableColumns(
            reading: _reading(l10n, widget.point),
            times: _times(l10n, widget.point),
            trailing: true,
          ),
        ),
      ),
    );
  }

  Widget _reading(AppLocalizations l10n, RecordPoint point) {
    final zone = recordBodyZone(point);
    return _cell(<Widget>[
      _detailsAction(l10n, point),
      if (zone != null) Text(zone.label(l10n), style: PulsysTypography.caption),
      Text(
        recordHistoryStateLabel(l10n, point, widget.nowUtc),
        style: PulsysTypography.caption,
      ),
      if (point.isDemo)
        Text(l10n.pulseDemoTag, style: PulsysTypography.smallLabel),
    ]);
  }

  Widget _detailsAction(AppLocalizations l10n, RecordPoint point) => Semantics(
    button: true,
    hint: l10n.recordHistoryViewDetails,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: const BorderRadius.all(Radius.circular(PulsysRadii.sm)),
        focusColor: PulsysColors.focus.withValues(alpha: 0.12),
        onFocusChange: (focused) => setState(() => _focused = focused),
        onTap: _open,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: PulsysSpacing.minTarget,
            minHeight: PulsysSpacing.minTarget,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              recordLabel(l10n, point.value),
              style: PulsysTypography.dataBody,
            ),
          ),
        ),
      ),
    ),
  );

  Widget _times(AppLocalizations l10n, RecordPoint point) => _cell(<Widget>[
    _stamp(recordTimeLabel(l10n, point.source), point.measuredAtUtc),
    _stamp(l10n.recordHistoryRecorded, point.loggedAtUtc),
  ]);

  Widget _stamp(String label, DateTime at) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(label, style: PulsysTypography.label),
      Text(utcLabel(at), style: PulsysTypography.dataCaption),
    ],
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

  static const _arrow = Icon(
    Icons.chevron_right,
    size: PulsysSpacing.iconSize,
    color: PulsysColors.textMuted,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        historyFitsColumns(context, constraints.maxWidth, 285)
        ? _columns()
        : _stacked(),
  );

  Widget _columns() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: PulsysSpacing.s2,
    children: <Widget>[
      Expanded(flex: 2, child: reading),
      Expanded(flex: 3, child: times),
      if (trailing) _arrow else const SizedBox(width: PulsysSpacing.iconSize),
    ],
  );

  Widget _stacked() => trailing
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: PulsysSpacing.s2,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: PulsysSpacing.s2,
              children: <Widget>[
                Expanded(child: reading),
                _arrow,
              ],
            ),
            times,
          ],
        )
      : Wrap(
          spacing: PulsysSpacing.s4,
          runSpacing: PulsysSpacing.s1,
          children: <Widget>[reading, times],
        );
}
