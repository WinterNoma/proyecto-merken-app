import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'body_presentation.dart';

class BodyDetail extends StatelessWidget {
  const BodyDetail({
    super.key,
    required this.zone,
    required this.state,
    required this.snapshot,
    this.onRecord,
  });

  final BodyZone zone;
  final ZoneState? state;
  final ZoneSnapshot snapshot;
  final VoidCallback? onRecord;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final symptoms = state?.symptoms ?? const <SymptomEvaluation>[];
    return AlertDialog(
      scrollable: true,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: PulsysSpacing.s1,
        children: [
          if (snapshot.isDemo)
            Text(l10n.bodyDemo, style: PulsysTypography.identifier),
          Text(zone.label(l10n)),
        ],
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: PulsysSpacing.s3,
        children: [
          BodyStatusLabel(BodyStatus.from(state?.status)),
          _TimeField(l10n.bodySnapshotTime, snapshot.evaluatedAtUtc),
          if (symptoms.isEmpty) const _MissingEvidence(),
          for (final symptom in symptoms) _SymptomEvidence(symptom),
        ],
      ),
      actions: [
        if (onRecord case final record?)
          FilledButton(
            key: const ValueKey('body-record-symptom'),
            onPressed: record,
            child: Text(l10n.entryRecordSymptom),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.bodyClose),
        ),
      ],
    );
  }
}

class _MissingEvidence extends StatelessWidget {
  const _MissingEvidence();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _EvidenceSection(
      heading: l10n.bodyNoEvidence,
      children: [
        _Field(l10n.bodyReason, l10n.bodyMissing),
        _Field(l10n.bodyEvaluationTime, l10n.bodyMissing),
        _Field(l10n.bodySourceRef, l10n.bodyMissing),
        _Field(l10n.bodyRuleId, l10n.bodyMissing),
      ],
    );
  }
}

class _SymptomEvidence extends StatelessWidget {
  const _SymptomEvidence(this.symptom);

  final SymptomEvaluation symptom;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _EvidenceSection(
      heading: l10n.bodyEvaluation,
      children: [
        BodyStatusLabel(BodyStatus.from(symptom.status)),
        _Field(l10n.bodyReason, switch (symptom.reason) {
          NotEvaluatedReason.noData => l10n.bodyNoData,
          NotEvaluatedReason.stale => l10n.bodyStale,
          NotEvaluatedReason.tooFewData => l10n.bodyTooFewData,
          NotEvaluatedReason.notApplicable => l10n.bodyNotApplicable,
          null => l10n.bodyMissing,
        }),
        _TimeField(l10n.bodyEvaluationTime, symptom.evaluatedAtUtc),
        _Field(l10n.bodySourceKind, switch (symptom.sourceKind) {
          SourceKind.published => l10n.bodyPublished,
          SourceKind.approvedProtocol => l10n.bodyApprovedProtocol,
          SourceKind.demoHeuristic => l10n.bodyDemoHeuristic,
        }),
        _Field(l10n.bodySourceRef, symptom.sourceRef),
        _Field(l10n.bodyRuleId, symptom.ruleId),
        _Field(l10n.bodyRuleVersion, symptom.ruleVersion),
      ],
    );
  }
}

class _EvidenceSection extends StatelessWidget {
  const _EvidenceSection({required this.heading, required this.children});

  final String heading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => PulsysSurface(
    padding: const EdgeInsets.all(PulsysSpacing.s3),
    radius: PulsysRadii.md,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: PulsysSpacing.s2,
      children: [
        Semantics(
          header: true,
          child: Text(heading, style: PulsysTypography.bodyStrong),
        ),
        ...children,
      ],
    ),
  );
}

class _TimeField extends StatelessWidget {
  const _TimeField(this.label, this.instant);

  final String label;
  final DateTime instant;

  @override
  Widget build(BuildContext context) {
    final format = instant.millisecond == 0
        ? 'dd MMM yyyy, HH:mm:ss'
        : 'dd MMM yyyy, HH:mm:ss.SSS';
    final value = DateFormat(
      format,
      AppLocalizations.of(context).localeName,
    ).format(instant);
    return _Field(label, value, style: PulsysTypography.dataBody);
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {this.style = PulsysTypography.body});

  final String label;
  final String? value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final text = value;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: PulsysTypography.caption),
          Text(
            text == null || text.trim().isEmpty
                ? AppLocalizations.of(context).bodyMissing
                : text,
            style: style,
          ),
        ],
      ),
    );
  }
}
