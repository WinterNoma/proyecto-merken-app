import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../records/record_format.dart';
import '../records/record_screen.dart';
import 'records/record_history_controller.dart';
import 'records/record_history_detail_screen.dart';
import 'records/record_history_feedback.dart';
import 'records/record_history_filters.dart';
import 'records/record_history_plot.dart';
import 'records/record_history_table.dart';
import 'records/record_history_trend.dart';

class RecordHistoryScreen extends StatefulWidget {
  const RecordHistoryScreen({
    super.key,
    required this.api,
    required this.indicator,
    this.initialZone,
    this.clock,
  });

  final PulsysApi api;
  final Indicator indicator;
  final BodyZone? initialZone;
  final DateTime Function()? clock;

  @override
  State<RecordHistoryScreen> createState() => _RecordHistoryScreenState();
}

class _RecordHistoryScreenState extends State<RecordHistoryScreen> {
  late RecordHistoryController _controller;

  @override
  void initState() {
    super.initState();
    _startController();
  }

  @override
  void didUpdateWidget(covariant RecordHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.api != oldWidget.api ||
        widget.indicator != oldWidget.indicator ||
        widget.initialZone != oldWidget.initialZone ||
        widget.clock != oldWidget.clock) {
      _controller.dispose();
      _startController();
    }
  }

  void _startController() {
    _controller = RecordHistoryController(
      api: widget.api,
      indicator: widget.indicator,
      initialZone: widget.initialZone,
      clock: widget.clock,
    );
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _edit({RecordPoint? correction}) async {
    final zone = correction == null
        ? _controller.zone
        : recordBodyZone(correction);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RecordScreen(
          api: widget.api,
          indicator: widget.indicator,
          initialZone: zone,
          correction: correction,
        ),
      ),
    );
    if (mounted) await _controller.load();
  }

  Future<void> _showDetails(RecordPoint point, DateTime nowUtc) async {
    final controller = _controller;
    final correction = await Navigator.of(context).push<RecordPoint>(
      MaterialPageRoute<RecordPoint>(
        builder: (_) => RecordHistoryDetailScreen(
          api: widget.api,
          point: point,
          nowUtc: nowUtc,
        ),
      ),
    );
    if (mounted && identical(controller, _controller) && correction != null) {
      await _edit(correction: correction);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.recordHistoryTitle)),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => _history(l10n),
            ),
          ),
        ),
      ),
    );
  }

  Widget _history(AppLocalizations l10n) => RefreshIndicator(
    onRefresh: _controller.load,
    child: CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.all(PulsysSpacing.s4),
          sliver: SliverMainAxisGroup(
            slivers: <Widget>[
              SliverToBoxAdapter(child: _header(l10n)),
              ..._results(l10n, _controller.result),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _header(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: PulsysSpacing.s3,
    children: <Widget>[
      Semantics(
        header: true,
        child: Text(
          indicatorLabel(l10n, widget.indicator),
          style: PulsysTypography.sectionTitle,
        ),
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.icon(
          onPressed: _edit,
          icon: const Icon(Icons.add),
          label: Text(l10n.recordHistoryAdd),
        ),
      ),
      RecordHistoryFilters(controller: _controller),
    ],
  );

  List<Widget> _results(AppLocalizations l10n, RecordHistoryResult result) =>
      switch (result) {
        RecordHistoryLoading() => <Widget>[
          SliverToBoxAdapter(
            child: LinearProgressIndicator(
              semanticsLabel: l10n.recordHistoryLoading,
            ),
          ),
        ],
        RecordHistoryFailure() => <Widget>[
          SliverToBoxAdapter(
            child: RecordHistoryFeedback(
              l10n.recordHistoryUnavailable,
              onRetry: _controller.load,
            ),
          ),
        ],
        RecordHistoryReady(:final points) when points.isEmpty => <Widget>[
          SliverToBoxAdapter(
            child: RecordHistoryFeedback(l10n.recordHistoryEmpty),
          ),
        ],
        final RecordHistoryReady ready => _ready(l10n, ready),
      };

  List<Widget> _ready(AppLocalizations l10n, RecordHistoryReady result) {
    final trend = result.trend;
    return <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: PulsysSpacing.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: PulsysSpacing.s2,
            children: <Widget>[
              if (trend != null)
                RecordHistoryPlot(indicator: widget.indicator, trend: trend)
              else
                Text(
                  _controller.chartNeedsZone
                      ? l10n.recordHistoryTrendChooseZone
                      : l10n.recordHistoryTrendEmpty,
                ),
              if (result.points.length == RecordHistoryController.sourceLimit)
                Text(
                  l10n.recordHistoryLimit(RecordHistoryController.sourceLimit),
                ),
            ],
          ),
        ),
      ),
      RecordHistoryTable(
        points: result.points,
        nowUtc: result.nowUtc,
        onOpen: (point) => _showDetails(point, result.nowUtc),
      ),
    ];
  }
}
