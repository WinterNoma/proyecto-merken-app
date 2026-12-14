import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'history_controller.dart';
import 'history_layout.dart';
import 'history_plot_readout.dart';
import 'pulse_history_table.dart';
import 'pulse_trend.dart';
import 'pulse_trend_painter.dart';
import 'records/record_history_feedback.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.api,
    this.beforeTrend,
    this.afterTrend,
    this.onOpenDemo,
    this.refreshToken = 0,
    this.recheckToken = 0,
    this.clock,
    this.initialRange = HistoryRange.hours24,
  });

  final PulsysApi api;
  final Widget? beforeTrend;
  final Widget? afterTrend;
  final VoidCallback? onOpenDemo;
  final int refreshToken;
  final int recheckToken;
  final DateTime Function()? clock;
  final HistoryRange initialRange;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late HistoryController _controller;

  @override
  void initState() {
    super.initState();
    _openHistory();
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.api != oldWidget.api || widget.clock != oldWidget.clock) {
      _controller.dispose();
      _openHistory();
    } else if (widget.refreshToken != oldWidget.refreshToken) {
      unawaited(_controller.load());
    } else if (widget.recheckToken != oldWidget.recheckToken) {
      unawaited(_controller.recheckWindow());
    }
  }

  void _openHistory() {
    _controller = HistoryController(
      api: widget.api,
      clock: widget.clock,
      range: widget.initialRange,
    );
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      key: const PageStorageKey<String>('history-scroll'),
      padding: const EdgeInsets.all(PulsysSpacing.s4),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  l10n.navHistory,
                  style: PulsysTypography.sectionTitle,
                ),
              ),
              if (widget.beforeTrend case final before?) ...<Widget>[
                const SizedBox(height: PulsysSpacing.s3),
                before,
              ],
              const SizedBox(height: PulsysSpacing.s3),
              _trendPanel(l10n),
              if (widget.afterTrend case final after?) ...<Widget>[
                const SizedBox(height: PulsysSpacing.s3),
                after,
              ],
              _demoAvailability(l10n),
            ],
          ),
        ),
      ),
    );
  }

  Widget _trendPanel(AppLocalizations l10n) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final state = _controller.state;
      if (state case HistoryLoading(previous: final previous?)) {
        return Stack(
          children: [
            Visibility(
              visible: false,
              maintainState: true,
              maintainAnimation: true,
              maintainSize: true,
              child: _trendSections(l10n, HistoryReady(previous)),
            ),
            RecordHistoryFeedback(l10n.pulseHistoryLoading, loading: true),
          ],
        );
      }
      return _trendSections(l10n, state);
    },
  );

  Widget _trendSections(AppLocalizations l10n, HistoryState state) {
    final timestamp = _PulseTimestamp(l10n.localeName).format;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s4,
      children: <Widget>[
        PulsysSurface(
          elevated: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: PulsysSpacing.s3,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  l10n.historyTrendTitle,
                  style: PulsysTypography.componentHeading,
                ),
              ),
              _rangePicker(l10n),
              _trendContent(l10n, state, timestamp),
            ],
          ),
        ),
        if (state case HistoryReady(:final trend))
          PulseHistoryTable(points: trend.points, timestamp: timestamp),
      ],
    );
  }

  Widget _rangePicker(AppLocalizations l10n) =>
      HistoryRangePicker<HistoryRange>(
        values: HistoryRange.values,
        selected: _controller.range,
        label: (range) => _rangeLabel(l10n, range),
        onSelect: _controller.state is HistoryLoading
            ? null
            : _controller.selectRange,
      );

  Widget _trendContent(
    AppLocalizations l10n,
    HistoryState state,
    String Function(DateTime) timestamp,
  ) => switch (state) {
    HistoryLoading() => RecordHistoryFeedback(
      l10n.pulseHistoryLoading,
      loading: true,
    ),
    HistoryEmpty() => RecordHistoryFeedback(l10n.pulseHistoryEmptyBody),
    HistoryRangeEmpty() => RecordHistoryFeedback(
      l10n.historyRangeEmpty(_rangeLabel(l10n, _controller.range)),
    ),
    HistoryLoadFailure() => RecordHistoryFeedback(
      l10n.historyUnavailable,
      onRetry: () => unawaited(_controller.load()),
    ),
    HistoryReady(:final trend) => _PulseTrendChart(
      trend: trend,
      start: timestamp(trend.startUtc),
      end: timestamp(trend.endUtc),
    ),
  };

  Widget _demoAvailability(AppLocalizations l10n) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => _controller.canOfferDemo
        ? Padding(
            key: const ValueKey('history-demo-availability'),
            padding: const EdgeInsets.only(top: PulsysSpacing.s4),
            child: OutlinedButton(
              onPressed: widget.onOpenDemo,
              child: Text(l10n.historyOpenDemo),
            ),
          )
        : const SizedBox.shrink(),
  );
}

String _rangeLabel(AppLocalizations l10n, HistoryRange range) =>
    switch (range) {
      HistoryRange.hours6 => l10n.historyRange6Hours,
      HistoryRange.hours24 => l10n.historyRange24Hours,
      HistoryRange.days7 => l10n.historyRange7Days,
    };

class _PulseTrendChart extends StatelessWidget {
  const _PulseTrendChart({
    required this.trend,
    required this.start,
    required this.end,
  });

  final PulseTrend trend;
  final String start;
  final String end;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final minimum = trend.minimumBpm.format();
    final maximum = trend.maximumBpm.format();
    final scale = minimum == maximum
        ? '$minimum ${l10n.pulseBpmUnit}'
        : l10n.historyPlotRange(minimum, maximum);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: <Widget>[
        if (trend.hasDemoReadings)
          PulsysStatus(
            tone: PulsysTone.neutral,
            label: l10n.historyDemoNotice,
            icon: Icons.science_outlined,
            compact: true,
          ),
        if (trend.points.length < trend.sourceCount)
          Text(
            l10n.historySampleSummary(trend.points.length, trend.sourceCount),
            style: PulsysTypography.caption,
          ),
        HistoryPlotReadout(
          scale: scale,
          start: start,
          end: end,
          plot: CustomPaint(
            key: const ValueKey<String>('history-trend-plot'),
            size: const Size(double.infinity, 152),
            painter: PulseTrendPainter(trend: trend),
          ),
        ),
      ],
    );
  }
}

final class _PulseTimestamp {
  _PulseTimestamp(String locale)
    : _seconds = DateFormat('dd MMM yyyy, HH:mm:ss', locale),
      _milliseconds = DateFormat('dd MMM yyyy, HH:mm:ss.SSS', locale);

  final DateFormat _seconds;
  final DateFormat _milliseconds;

  String format(DateTime instant) {
    final utc = instant.toUtc();
    if (utc.microsecond != 0) {
      return '${_milliseconds.format(utc)}${utc.microsecond.toString().padLeft(3, '0')}';
    }
    return (utc.millisecond == 0 ? _seconds : _milliseconds).format(utc);
  }
}
