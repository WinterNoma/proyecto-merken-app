import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/frame.dart';
import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'telemetry/crew_controller.dart';
import 'telemetry/crew_import_panel.dart';
import 'telemetry/crew_labels.dart';
import 'telemetry/crew_rosters.dart';
import 'telemetry/crew_telemetry.dart';

class CrewScreen extends StatefulWidget {
  const CrewScreen({
    super.key,
    required this.api,
    this.initialSelection,
    this.onSelected,
    this.onHistoryChange,
  });

  final ImportTarget? initialSelection;
  final ValueChanged<ImportTarget>? onSelected;
  final VoidCallback? onHistoryChange;

  final PulsysApi api;

  @override
  State<CrewScreen> createState() => _CrewScreenState();
}

class _CrewScreenState extends State<CrewScreen> {
  late CrewController _controller;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CrewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.api, oldWidget.api)) return;
    _controller.dispose();
    _load();
  }

  void _load() {
    _controller = CrewController(
      widget.api,
      onSelected: widget.onSelected,
      onHistoryChange: widget.onHistoryChange,
    );
    unawaited(_controller.open(widget.initialSelection));
    unawaited(_controller.readLastReceipt());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => _screen(AppLocalizations.of(context)),
  );

  Widget _screen(AppLocalizations l10n) {
    final feed = _controller.selectedFeedMember;
    final archive = _controller.selectedArchiveMember;
    final name = feed?.name ?? archive?.name;
    final origin = feed == null ? archive?.origin : CrewOrigin.simulatedFeed;
    return PopScope(
      canPop: _controller.phase != CrewImportPhase.confirming,
      child: PulsysFrame(
        appBar: AppBar(
          title: Text(l10n.crewTitle, style: PulsysTypography.componentHeading),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(PulsysSpacing.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: PulsysSpacing.s3,
              children: [
                _connection(l10n),
                CrewFeedRoster(controller: _controller),
                CrewArchiveRoster(controller: _controller),
                if (name != null && origin != null)
                  _CrewDetails(name: name, origin: origin, feed: feed),
                CrewImportPanel(controller: _controller),
                if (feed != null)
                  CrewTelemetry(controller: _controller.telemetry),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _connection(AppLocalizations l10n) => PulsysSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: PulsysSpacing.s2,
      children: [
        Text(l10n.pulseDemoTag, style: PulsysTypography.identifier),
        Semantics(
          liveRegion: true,
          child: PulsysStatus(
            tone: PulsysTone.neutral,
            label: l10n.crewDisconnected,
            icon: Icons.cloud_off_outlined,
          ),
        ),
        Text(l10n.crewSyntheticData, style: PulsysTypography.caption),
      ],
    ),
  );
}

class _CrewDetails extends StatelessWidget {
  const _CrewDetails({required this.name, required this.origin, this.feed});

  final String name;
  final CrewOrigin origin;
  final CrewMember? feed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PulsysSurface(
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: PulsysSpacing.s2,
        children: [
          CrewSectionTitle(l10n.crewMemberDetails(name), liveRegion: true),
          PulsysStatus(
            tone: PulsysTone.neutral,
            label: crewOriginLabel(l10n, origin),
            icon: origin == CrewOrigin.simulatedFeed
                ? Icons.sensors_outlined
                : Icons.inventory_2_outlined,
          ),
          if (feed case final CrewMember member) _FeedContext(member: member),
        ],
      ),
    );
  }
}

class _FeedContext extends StatelessWidget {
  const _FeedContext({required this.member});

  final CrewMember member;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: PulsysSpacing.s2,
      children: [
        Text(member.linked ? l10n.crewSimLinked : l10n.crewSimUnlinked),
        Text(crewContextLabel(l10n, member.assessment)),
        Text(l10n.crewSimContextNote, style: PulsysTypography.caption),
      ],
    );
  }
}
