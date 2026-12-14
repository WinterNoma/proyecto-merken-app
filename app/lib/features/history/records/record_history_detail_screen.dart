import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/spacing.dart';
import '../../../design/tokens/typography.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../body/body_presentation.dart';
import '../../pulse/pulse_format.dart';
import '../../records/record_format.dart';
import 'record_history_controller.dart';
import 'record_history_feedback.dart';
import 'record_history_table.dart';
import 'record_history_trend.dart';

class RecordHistoryDetailScreen extends StatefulWidget {
  const RecordHistoryDetailScreen({
    super.key,
    required this.api,
    required this.point,
    required this.nowUtc,
  });

  final PulsysApi api;
  final RecordPoint point;
  final DateTime nowUtc;

  @override
  State<RecordHistoryDetailScreen> createState() =>
      _RecordHistoryDetailScreenState();
}

class _RecordHistoryDetailScreenState extends State<RecordHistoryDetailScreen> {
  late Future<_RecordVersions> _versions;
  Future<HealthEvaluation?>? _evaluation;

  @override
  void initState() {
    super.initState();
    _versions = _loadVersions();
    if (_canCorrect(widget.point)) _evaluation = _loadEvaluation();
  }

  bool _canCorrect(RecordPoint point) =>
      point.effective && !hasFutureRecordTimestamp(point, widget.nowUtc);

  Future<_RecordVersions> _loadVersions() async {
    final point = widget.point;
    final series = await widget.api.journal.listRecords(
      RecordQuery(
        indicator: point.value.indicator,
        bodyZone: recordBodyZone(point),
        limit: RecordHistoryController.sourceLimit,
        includeSuperseded: true,
      ),
    );
    final family = series.where((version) => version.rootId == point.rootId);
    final selected = family
        .where((version) => version.recordId == point.recordId)
        .firstOrNull;
    return _RecordVersions(
      selected: selected ?? point,
      others: family
          .where((version) => version.recordId != point.recordId)
          .toList(growable: false),
      atLimit: series.length == RecordHistoryController.sourceLimit,
    );
  }

  Future<HealthEvaluation?> _loadEvaluation() async {
    final overview = (await widget.api.zoneStatus()).overview;
    if (overview == null) return null;
    final zone = recordBodyZone(widget.point);
    if (zone == null) {
      final evaluation = overview.evaluationFor(widget.point.value.indicator);
      return evaluation?.evaluatedRecordId == widget.point.recordId
          ? evaluation
          : null;
    }
    return overview.symptoms.where((evaluation) {
      final cause = evaluation.cause;
      return cause is SymptomCause &&
          cause.bodyZone == zone &&
          evaluation.evaluatedRecordId == widget.point.recordId;
    }).firstOrNull;
  }

  void _retryVersions() {
    final versions = _loadVersions();
    setState(() {
      _versions = versions;
    });
  }

  void _retryEvaluation() {
    final evaluation = _loadEvaluation();
    setState(() {
      _evaluation = evaluation;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.recordHistoryDetails)),
      body: SafeArea(
        top: false,
        child: FutureBuilder<_RecordVersions>(
          future: _versions,
          builder: (context, snapshot) => _body(l10n, snapshot),
        ),
      ),
    );
  }

  Widget _body(AppLocalizations l10n, AsyncSnapshot<_RecordVersions> snapshot) {
    final point = snapshot.data?.selected ?? widget.point;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: CustomScrollView(
          slivers: <Widget>[
            SliverPadding(
              padding: const EdgeInsets.all(PulsysSpacing.s4),
              sliver: SliverToBoxAdapter(child: _selected(l10n, point)),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                PulsysSpacing.s4,
                0,
                PulsysSpacing.s4,
                PulsysSpacing.s5,
              ),
              sliver: _otherVersions(l10n, snapshot),
            ),
          ],
        ),
      ),
    );
  }

  Widget _selected(AppLocalizations l10n, RecordPoint point) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: PulsysSpacing.s4,
    children: <Widget>[
      Text(
        indicatorLabel(l10n, point.value.indicator),
        style: PulsysTypography.sectionTitle,
      ),
      if (_canCorrect(point))
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).pop(point),
            label: Text(l10n.pulseCorrectAction),
          ),
        ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(PulsysSpacing.s4),
          child: SelectionArea(
            child: _RecordFacts(point: point, nowUtc: widget.nowUtc),
          ),
        ),
      ),
      if (_canCorrect(point) && _evaluation != null) _evaluationPanel(l10n),
    ],
  );

  Widget _evaluationPanel(AppLocalizations l10n) =>
      FutureBuilder<HealthEvaluation?>(
        future: _evaluation,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox.shrink();
          }
          if (snapshot.hasError) {
            return RecordHistoryFeedback(
              l10n.recordHistoryEvaluationUnavailable,
              onRetry: _retryEvaluation,
            );
          }
          final evaluation = snapshot.data;
          if (evaluation == null) return const SizedBox.shrink();
          return _Fact(
            l10n.recordHistoryEvaluation,
            assessmentLabel(l10n, evaluation.status),
          );
        },
      );

  Widget _otherVersions(
    AppLocalizations l10n,
    AsyncSnapshot<_RecordVersions> snapshot,
  ) {
    final versions = snapshot.data;
    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverToBoxAdapter(child: _versionHeading(l10n, snapshot)),
        if (versions != null)
          SliverList.builder(
            itemCount: versions.others.length,
            itemBuilder: (context, index) =>
                _version(l10n, versions.others[index]),
          ),
      ],
    );
  }

  Widget _versionHeading(
    AppLocalizations l10n,
    AsyncSnapshot<_RecordVersions> snapshot,
  ) {
    final result = snapshot.data;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: PulsysSpacing.s2,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            l10n.recordHistoryVersions,
            style: PulsysTypography.componentHeading,
          ),
        ),
        if (snapshot.connectionState != ConnectionState.done)
          LinearProgressIndicator(semanticsLabel: l10n.recordHistoryLoading)
        else if (snapshot.hasError)
          RecordHistoryFeedback(
            l10n.recordHistoryVersionsUnavailable,
            onRetry: _retryVersions,
          )
        else if (result != null) ...<Widget>[
          if (result.atLimit)
            Text(
              l10n.recordHistoryVersionsLimit(
                RecordHistoryController.sourceLimit,
              ),
            ),
          if (result.others.isEmpty) Text(l10n.recordHistoryVersionEmpty),
        ],
      ],
    );
  }

  Widget _version(AppLocalizations l10n, RecordPoint point) => ExpansionTile(
    key: PageStorageKey<String>('record-history-version-${point.recordId}'),
    title: Text(recordLabel(l10n, point.value)),
    subtitle: Text(recordHistoryStateLabel(l10n, point, widget.nowUtc)),
    childrenPadding: const EdgeInsets.all(PulsysSpacing.s4),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      SelectionArea(
        child: _RecordFacts(point: point, nowUtc: widget.nowUtc),
      ),
    ],
  );
}

final class _RecordVersions {
  const _RecordVersions({
    required this.selected,
    required this.others,
    required this.atLimit,
  });

  final RecordPoint selected;
  final List<RecordPoint> others;
  final bool atLimit;
}

class _RecordFacts extends StatelessWidget {
  const _RecordFacts({required this.point, required this.nowUtc});

  final RecordPoint point;
  final DateTime nowUtc;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = recordHistoryStateLabel(l10n, point, nowUtc);
    final replaces = point.replaces;
    final supersededBy = point.supersededBy;
    final note = point.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: <Widget>[
        Text(recordLabel(l10n, point.value), style: PulsysTypography.dataBody),
        Text(state, style: PulsysTypography.bodyStrong),
        if (point.isDemo)
          Text(l10n.pulseDemoTag, style: PulsysTypography.label),
        _Fact(
          recordTimeLabel(l10n, point.source),
          utcLabel(point.measuredAtUtc),
        ),
        _Fact(l10n.recordHistoryRecorded, utcLabel(point.loggedAtUtc)),
        ..._typedFacts(l10n, point.value),
        _Fact(
          l10n.recordHistorySource,
          PulseFormat.recordSource(l10n, point.source),
        ),
        _Fact(l10n.recordHistoryRecordId, point.recordId),
        _Fact(l10n.recordHistoryRootId, point.rootId),
        if (replaces != null) _Fact(l10n.recordHistoryReplaces, replaces),
        if (supersededBy != null)
          _Fact(l10n.recordHistorySupersededBy, supersededBy),
        if (note != null && note.trim().isNotEmpty)
          _Fact(l10n.recordHistoryNote, note),
      ],
    );
  }

  List<Widget> _typedFacts(AppLocalizations l10n, RecordValue value) =>
      switch (value) {
        SleepValue(
          :final windowStartUtc,
          :final windowEndUtc,
          :final quality,
        ) =>
          <Widget>[
            _Fact(l10n.recordHistorySleepStart, utcLabel(windowStartUtc)),
            _Fact(l10n.recordHistorySleepEnd, utcLabel(windowEndUtc)),
            if (quality != null)
              _Fact(
                l10n.recordHistorySleepQuality,
                sleepQualityLabel(l10n, quality),
              ),
          ],
        SymptomValue(:final bodyZone, :final description) => <Widget>[
          _Fact(l10n.recordHistoryZone, bodyZone.label(l10n)),
          if (description != null && description.trim().isNotEmpty)
            _Fact(l10n.recordHistoryDescription, description),
        ],
        _ => const <Widget>[],
      };
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(label, style: PulsysTypography.label),
      Text(value),
    ],
  );
}
