import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/spacing.dart';
import '../../../design/tokens/typography.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../body/body_presentation.dart';
import '../../pulse/pulse_format.dart';
import '../../records/record_format.dart';
import '../history_layout.dart';

class RecordHistoryFacts extends StatelessWidget {
  const RecordHistoryFacts({super.key, required this.point});

  final RecordPoint point;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final replaces = point.replaces;
    final supersededBy = point.supersededBy;
    final note = point.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s3,
      children: <Widget>[
        _times(l10n),
        ..._typedFacts(l10n, point.value),
        _Fact(
          l10n.recordHistorySource,
          PulseFormat.recordSource(l10n, point.source),
        ),
        const Divider(height: PulsysSpacing.s1),
        _Fact(l10n.recordHistoryRecordId, point.recordId, data: true),
        _Fact(l10n.recordHistoryRootId, point.rootId, data: true),
        if (replaces != null)
          _Fact(l10n.recordHistoryReplaces, replaces, data: true),
        if (supersededBy != null)
          _Fact(l10n.recordHistorySupersededBy, supersededBy, data: true),
        if (note != null && note.trim().isNotEmpty)
          _Fact(l10n.recordHistoryNote, note),
      ],
    );
  }

  Widget _times(AppLocalizations l10n) => LayoutBuilder(
    builder: (context, constraints) {
      final time = _Fact(
        recordTimeLabel(l10n, point.source),
        utcLabel(point.measuredAtUtc),
        data: true,
      );
      final recorded = _Fact(
        l10n.recordHistoryRecorded,
        utcLabel(point.loggedAtUtc),
        data: true,
      );
      if (historyFitsColumns(context, constraints.maxWidth, 450)) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: PulsysSpacing.s4,
          children: <Widget>[
            Expanded(child: time),
            Expanded(child: recorded),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s3,
        children: <Widget>[time, recorded],
      );
    },
  );

  List<Widget> _typedFacts(
    AppLocalizations l10n,
    RecordValue value,
  ) => switch (value) {
    SleepValue(:final windowStartUtc, :final windowEndUtc, :final quality) =>
      <Widget>[
        _Fact(
          l10n.recordHistorySleepStart,
          utcLabel(windowStartUtc),
          data: true,
        ),
        _Fact(l10n.recordHistorySleepEnd, utcLabel(windowEndUtc), data: true),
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
  const _Fact(this.label, this.value, {this.data = false});

  final String label;
  final String value;
  final bool data;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(label, style: PulsysTypography.label),
      Text(
        value,
        style: data ? PulsysTypography.dataCaption : PulsysTypography.body,
      ),
    ],
  );
}
