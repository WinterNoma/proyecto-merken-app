import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';
import '../records/record_format.dart';
import 'health_evaluation_evidence.dart';

class EvaluationSection extends StatelessWidget {
  const EvaluationSection({
    super.key,
    required this.title,
    required this.evaluations,
    this.collapsible = false,
    this.headingFocus,
  });

  final String title;
  final List<HealthEvaluation> evaluations;
  final bool collapsible;
  final FocusNode? headingFocus;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rows = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, evaluation) in evaluations.indexed) ...[
          if (index > 0) const Divider(height: 1),
          _EvaluationRow(
            key: _rowKey(l10n, evaluation),
            evaluation: evaluation,
          ),
        ],
      ],
    );
    return PulsysSurface(
      padding: const EdgeInsets.all(PulsysSpacing.s1),
      child: collapsible
          ? EvidenceDisclosure(
              heading: _Heading(title: title, count: evaluations.length),
              details: rows,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [_heading(), const Divider(height: 1), rows],
            ),
    );
  }

  Widget _heading() {
    final heading = Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.all(PulsysSpacing.s3),
        child: _Heading(title: title, count: evaluations.length),
      ),
    );
    if (headingFocus == null) return heading;
    return Focus(
      focusNode: headingFocus,
      child: Builder(
        builder: (context) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(PulsysRadii.md),
            border: Focus.of(context).hasPrimaryFocus
                ? Border.all(
                    color: PulsysColors.focus,
                    width: PulsysBorders.focus,
                  )
                : null,
          ),
          child: heading,
        ),
      ),
    );
  }

  Key? _rowKey(AppLocalizations l10n, HealthEvaluation evaluation) =>
      switch (evaluation.cause) {
        IndicatorCause(:final indicator) => ValueKey(
          'recommendation-indicator-${indicator.name}',
        ),
        SymptomCause(:final bodyZone) => ValueKey(
          'recommendation-zone-${bodyZone.id(l10n)}',
        ),
        EventCause() => switch (evaluation.inputEventIds.firstOrNull) {
          final id? => ValueKey('recommendation-event-$id'),
          null => null,
        },
      };
}

class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(title, style: PulsysTypography.componentHeading)),
      const SizedBox(width: PulsysSpacing.s2),
      Text('$count', style: PulsysTypography.dataBody),
    ],
  );
}

class _EvaluationRow extends StatelessWidget {
  const _EvaluationRow({super.key, required this.evaluation});

  final HealthEvaluation evaluation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isEvent = evaluation.cause is EventCause;
    return EvidenceDisclosure(
      heading: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s1,
        children: [
          Text(
            causeLabel(l10n, evaluation.cause),
            style: PulsysTypography.bodyStrong,
          ),
          PulsysStatus(
            tone: BodyStatus.from(evaluation.status).tone,
            label: healthEvaluationLabel(l10n, evaluation),
            compact: true,
          ),
          if (evaluation.status == EvaluationStatus.alarm)
            Text(evaluation.summary, style: PulsysTypography.body),
          Text(
            l10n.historyEscalation(
              escalationLabel(l10n, evaluation.escalation),
            ),
            style: PulsysTypography.caption,
          ),
          if (isEvent) ..._eventNotice(l10n),
          if (isEvent || evaluation.escalation == EscalationLevel.flagForGround)
            Text(l10n.reasonsGroundUnconfirmed, style: PulsysTypography.label),
          if (evaluation.sourceKind == SourceKind.demoHeuristic)
            Text(l10n.bodyDemoHeuristic, style: PulsysTypography.caption),
        ],
      ),
      details: HealthEvaluationEvidence(evaluation: evaluation),
    );
  }

  List<Widget> _eventNotice(AppLocalizations l10n) => [
    if (evaluation.eventOccurredAtUtc case final occurredAt?)
      Text(
        l10n.reasonsEventAt(utcLabel(occurredAt)),
        style: PulsysTypography.caption,
      ),
    if (evaluation.inputEventIds.firstOrNull case final id?)
      Text(l10n.reasonsAlertEvent(id), style: PulsysTypography.dataCaption)
    else
      Text(l10n.reasonsNoEvidence, style: PulsysTypography.caption),
  ];
}

class EvidenceDisclosure extends StatefulWidget {
  const EvidenceDisclosure({
    super.key,
    required this.heading,
    required this.details,
  });

  final Widget heading;
  final Widget details;

  @override
  State<EvidenceDisclosure> createState() => _EvidenceDisclosureState();
}

class _EvidenceDisclosureState extends State<EvidenceDisclosure> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextButton(
        onPressed: () => setState(() => _expanded = !_expanded),
        style: _style,
        child: Semantics(
          expanded: _expanded,
          child: Row(
            children: [
              Expanded(child: widget.heading),
              const SizedBox(width: PulsysSpacing.s2),
              Icon(_expanded ? Icons.expand_less : Icons.expand_more),
            ],
          ),
        ),
      ),
      if (_expanded) ...[const Divider(height: 1), widget.details],
    ],
  );

  static final _style =
      TextButton.styleFrom(
        minimumSize: const Size.square(PulsysSpacing.minTarget),
        padding: const EdgeInsets.all(PulsysSpacing.s3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PulsysRadii.md),
        ),
        foregroundColor: PulsysColors.accent,
      ).copyWith(
        side: WidgetStateProperty.resolveWith((states) {
          if (!states.contains(WidgetState.focused)) return BorderSide.none;
          return const BorderSide(
            color: PulsysColors.focus,
            width: PulsysBorders.focus,
          );
        }),
      );
}
