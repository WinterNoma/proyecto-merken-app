import 'package:material_ui/material_ui.dart';

import '../../design/tokens/spacing.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../records/manual_form_fields.dart';
import '../records/manual_form_page.dart';
import '../records/record_format.dart';

class EventScreen extends StatefulWidget {
  const EventScreen({required this.api, required this.kind, super.key});

  final PulsysApi api;
  final EventKind kind;

  @override
  State<EventScreen> createState() => _EventScreenState();
}

class _EventScreenState extends State<EventScreen> {
  final _message = TextEditingController();
  final _time = TextEditingController();
  BodyZone? _zone;

  @override
  void dispose() {
    _message.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ManualFormPage(
      api: widget.api,
      title: eventLabel(l10n, widget.kind),
      submitLabel: l10n.formReviewEvent,
      fields: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s4,
        children: [
          ManualInput(
            key: const ValueKey<String>('event-message'),
            controller: _message,
            label: l10n.formEventMessage,
          ),
          ManualZoneField(
            key: const ValueKey<String>('event-zone'),
            value: _zone,
            onChanged: (zone) => _zone = zone,
          ),
          ManualInput(
            key: const ValueKey<String>('event-time'),
            controller: _time,
            label: l10n.formEventTime,
            helper: l10n.pulseTimeHelper,
            kind: ManualInputKind.utcOptional,
          ),
        ],
      ),
      prepare: _prepare,
      fieldLabel: _fieldLabel,
    );
  }

  Future<PreparedAction> _prepare(String key) =>
      widget.api.journal.prepareEvent(
        EventInput(
          key: key,
          kind: widget.kind,
          message: optionalFormText(_message.text),
          bodyZone: _zone,
          occurredAtUtc: parseFormUtc(_time.text),
        ),
      );

  String? _fieldLabel(AppLocalizations l10n, String field) => switch (field) {
    'message' => l10n.formEventMessage,
    'body_zone' => l10n.formZoneOptional,
    'occurred_at_ms' => l10n.formEventTime,
    _ => null,
  };
}
