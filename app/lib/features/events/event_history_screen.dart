import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/frame.dart';
import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../records/manual_form_review.dart';
import 'event_history_controller.dart';
import 'event_history_detail.dart';
import 'event_screen.dart';

class EventHistoryScreen extends StatefulWidget {
  const EventHistoryScreen({
    super.key,
    required this.api,
    this.onHistoryChange,
  });

  final PulsysApi api;
  final VoidCallback? onHistoryChange;

  @override
  State<EventHistoryScreen> createState() => _EventHistoryScreenState();
}

class _EventHistoryScreenState extends State<EventHistoryScreen> {
  late EventHistoryController _controller;

  @override
  void initState() {
    super.initState();
    _loadEvents();
  }

  @override
  void didUpdateWidget(EventHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.api, oldWidget.api)) return;
    _controller.dispose();
    _loadEvents();
  }

  void _loadEvents() {
    _controller = EventHistoryController(widget.api);
    unawaited(_controller.refresh());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final events = _controller.events;
    return PulsysFrame(
      appBar: AppBar(title: Text(l10n.wordmark)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(PulsysSpacing.s4),
          children: [
            ManualFormHeading(l10n.profileEventsTitle),
            const SizedBox(height: PulsysSpacing.s3),
            _actions(l10n),
            const SizedBox(height: PulsysSpacing.s3),
            if (_controller.loading)
              PulsysSurface(
                child: Semantics(
                  liveRegion: true,
                  child: Text(l10n.profileEventsLoading),
                ),
              ),
            if (_controller.failed)
              _refreshError(l10n, hasEvents: events != null),
            if (events != null) ..._sections(l10n, events),
          ],
        ),
      ),
    );
  }

  Widget _actions(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: PulsysSpacing.s2,
    children: [
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: PulsysColors.emergency,
          foregroundColor: PulsysColors.onEmergency,
        ),
        onPressed: () => _openForm(EventKind.needHelp),
        icon: const Icon(Icons.report_gmailerrorred_outlined),
        label: Text(l10n.navNeedHelp, textAlign: TextAlign.center),
      ),
      OutlinedButton.icon(
        onPressed: () => _openForm(EventKind.feelingReport),
        icon: const Icon(Icons.edit_note_outlined),
        label: Text(l10n.profileEventsAdd, textAlign: TextAlign.center),
      ),
    ],
  );

  Widget _refreshError(AppLocalizations l10n, {required bool hasEvents}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: PulsysSpacing.s3),
        child: PulsysSurface(
          tone: PulsysTone.warn,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: PulsysSpacing.s3,
            children: [
              Semantics(
                liveRegion: true,
                child: PulsysStatus(
                  tone: PulsysTone.warn,
                  icon: Icons.error_outline,
                  label: hasEvents
                      ? l10n.profileEventsPrevious
                      : l10n.profileEventsUnavailable,
                ),
              ),
              OutlinedButton(
                onPressed: _controller.refresh,
                child: Text(l10n.bodyRetry),
              ),
            ],
          ),
        ),
      );

  List<Widget> _sections(AppLocalizations l10n, List<EventPoint> events) {
    final urgent = events.where(
      (event) => event.priority == EventPriority.urgent,
    );
    final normal = events.where(
      (event) => event.priority == EventPriority.normal,
    );
    return [
      Text(
        l10n.profileEventsLimit(EventHistoryController.limit),
        style: PulsysTypography.caption,
      ),
      const SizedBox(height: PulsysSpacing.s3),
      _heading(l10n.profileEventsUrgent),
      if (urgent.any((event) => !event.isDemo))
        Padding(
          padding: const EdgeInsets.only(bottom: PulsysSpacing.s2),
          child: PulsysStatus(
            tone: PulsysTone.neutral,
            icon: Icons.cloud_off_outlined,
            label: l10n.profileEventsGroundUnknown,
          ),
        ),
      if (urgent.isEmpty) _empty(l10n.profileEventsNoUrgent),
      for (final event in urgent)
        EventHistoryEntry(key: ValueKey(event.eventId), event: event),
      const SizedBox(height: PulsysSpacing.s3),
      _heading(l10n.profileEventsNormal),
      if (normal.isEmpty) _empty(l10n.profileEventsNoNormal),
      for (final event in normal)
        EventHistoryEntry(key: ValueKey(event.eventId), event: event),
    ];
  }

  Widget _empty(String label) =>
      PulsysSurface(child: Text(label, style: PulsysTypography.body));

  Widget _heading(String label) => Padding(
    padding: const EdgeInsets.only(bottom: PulsysSpacing.s2),
    child: Semantics(
      header: true,
      child: Text(label, style: PulsysTypography.componentHeading),
    ),
  );

  Future<void> _openForm(EventKind kind) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => EventScreen(
          api: widget.api,
          kind: kind,
          onHistoryChange: widget.onHistoryChange,
        ),
      ),
    );
    if (mounted) await _controller.refresh();
  }
}
