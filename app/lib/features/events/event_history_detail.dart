import 'package:material_ui/material_ui.dart';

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
    final alarm = PulsysToneColors.forTone(PulsysTone.alarm);
    return Padding(
      padding: const EdgeInsets.only(bottom: PulsysSpacing.s2),
      child: OutlinedButton(
        onPressed: () => _showDetail(context),
        child: Row(
          spacing: PulsysSpacing.s2,
          children: [
            if (event.priority == EventPriority.urgent)
              Icon(
                Icons.report_gmailerrorred_outlined,
                color: alarm.foreground,
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    eventLabel(l10n, event.kind),
                    style: PulsysTypography.bodyStrong,
                  ),
                  Text(
                    utcLabel(event.occurredAtUtc),
                    style: PulsysTypography.caption,
                  ),
                  if (event.isDemo) Text(l10n.pulseDemoTag),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }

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
      Text(l10n.historyUrgent, style: PulsysTypography.bodyStrong),
    if (event.message case final String message when message.isNotEmpty)
      Text(message),
    if (event.bodyZone case final BodyZone zone)
      Text(l10n.profileRow(l10n.profileEventsZone, zone.label(l10n))),
    Text(
      l10n.profileRow(l10n.profileEventsCertainty, switch (event.certainty) {
        Certainty.symptom => l10n.profileEventsSymptom,
        Certainty.suspicion => l10n.profileEventsSuspicion,
      }),
    ),
    Text(
      l10n.profileRow(
        l10n.profileReportOccurredAt,
        utcLabel(event.occurredAtUtc),
      ),
    ),
    Text(
      l10n.profileRow(l10n.profileEventsLoggedAt, utcLabel(event.loggedAtUtc)),
    ),
    Text(l10n.profileRow(l10n.profileEventsIdentifier, event.eventId)),
    if (event.isDemo) ...[
      Text(l10n.pulseDemoTag, style: PulsysTypography.bodyStrong),
      Text(l10n.profileDemoNotice),
    ],
    Text(switch (event.state) {
      EventState.localOnly => l10n.pulseSyncLocalOnly,
      EventState.pending => l10n.profileEventsStatePending,
      EventState.failed => l10n.profileEventsStateFailed,
      EventState.unknown => l10n.profileEventsStateUnknown,
    }),
    if (!event.isDemo) Text(l10n.profileEventsGroundUnknown),
  ];
}
