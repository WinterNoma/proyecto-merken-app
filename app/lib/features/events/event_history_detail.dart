import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../body/body_presentation.dart';
import '../records/record_format.dart';

class EventHistoryEntry extends StatelessWidget {
  const EventHistoryEntry({super.key, required this.event});

  final EventPoint event;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final urgent = event.priority == EventPriority.urgent;
    return Padding(
      padding: const EdgeInsets.only(bottom: PulsysSpacing.s2),
      child: PulsysSurface(
        tone: urgent ? PulsysTone.alarm : null,
        onTap: () => _showDetail(context),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: PulsysSpacing.s2,
          children: [
            Icon(
              urgent
                  ? Icons.report_gmailerrorred_outlined
                  : Icons.assignment_outlined,
              size: PulsysSpacing.iconSize,
              color: urgent ? PulsysColors.alarm : PulsysColors.text,
            ),
            Expanded(child: _summary(l10n)),
            const Icon(Icons.chevron_right, size: PulsysSpacing.iconSize),
          ],
        ),
      ),
    );
  }

  Widget _summary(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: PulsysSpacing.s1,
    children: [
      Text(eventLabel(l10n, event.kind), style: PulsysTypography.bodyStrong),
      Text(
        l10n.profileRow(
          l10n.profileReportOccurredAt,
          utcLabel(event.occurredAtUtc),
        ),
        style: PulsysTypography.dataCaption,
      ),
      if (event.isDemo) Text(l10n.pulseDemoTag, style: PulsysTypography.label),
    ],
  );

  Future<void> _showDetail(BuildContext context) => showDialog<void>(
    context: context,
    barrierColor: PulsysColors.scrim,
    builder: (_) => _EventDetailDialog(event: event),
  );
}

class _EventDetailDialog extends StatelessWidget {
  const _EventDetailDialog({required this.event});

  final EventPoint event;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(eventLabel(l10n, event.kind)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: PulsysSpacing.s2,
        children: _details(l10n),
      ),
      actions: [
        OutlinedButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.bodyClose),
        ),
      ],
    );
  }

  List<Widget> _details(AppLocalizations l10n) => [
    if (event.priority == EventPriority.urgent)
      PulsysStatus(
        tone: PulsysTone.alarm,
        icon: Icons.report_gmailerrorred_outlined,
        label: l10n.historyUrgent,
      ),
    if (event.message case final String message when message.isNotEmpty)
      Text(message, style: PulsysTypography.bodyStrong),
    if (event.bodyZone case final BodyZone zone)
      Text(l10n.profileRow(l10n.profileEventsZone, zone.label(l10n))),
    Text(
      l10n.profileRow(l10n.profileEventsCertainty, switch (event.certainty) {
        Certainty.symptom => l10n.profileEventsSymptom,
        Certainty.suspicion => l10n.profileEventsSuspicion,
      }),
    ),
    const Divider(),
    ..._eventMetadata(l10n),
    const Divider(),
    if (event.isDemo) ...[
      Text(l10n.pulseDemoTag, style: PulsysTypography.bodyStrong),
      Text(l10n.profileDemoNotice),
    ],
    PulsysStatus(
      tone: event.state == EventState.failed
          ? PulsysTone.warn
          : PulsysTone.neutral,
      icon: event.state == EventState.localOnly
          ? Icons.smartphone_outlined
          : Icons.cloud_off_outlined,
      label: switch (event.state) {
        EventState.localOnly => l10n.pulseSyncLocalOnly,
        EventState.pending => l10n.profileEventsStatePending,
        EventState.failed => l10n.profileEventsStateFailed,
        EventState.unknown => l10n.profileEventsStateUnknown,
      },
    ),
    if (!event.isDemo)
      Text(l10n.profileEventsGroundUnknown, style: PulsysTypography.caption),
  ];

  List<Widget> _eventMetadata(AppLocalizations l10n) => [
    Text(
      l10n.profileRow(
        l10n.profileReportOccurredAt,
        utcLabel(event.occurredAtUtc),
      ),
      style: PulsysTypography.dataCaption,
    ),
    Text(
      l10n.profileRow(l10n.profileEventsLoggedAt, utcLabel(event.loggedAtUtc)),
      style: PulsysTypography.dataCaption,
    ),
    Text(
      l10n.profileRow(l10n.profileEventsIdentifier, event.eventId),
      style: PulsysTypography.dataCaption,
    ),
  ];
}
