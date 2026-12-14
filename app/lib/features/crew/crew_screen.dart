import 'dart:async';

import 'package:material_ui/material_ui.dart';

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
  });

  final ImportTarget? initialSelection;
  final ValueChanged<ImportTarget>? onSelected;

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
    _controller = CrewController(widget.api, onSelected: widget.onSelected);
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
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.crewTitle, style: PulsysTypography.componentHeading),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(PulsysSpacing.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: PulsysSpacing.s4,
              children: [
                CrewNotice(l10n.crewDisconnected),
                Text(l10n.crewSyntheticData),
                CrewFeedRoster(controller: _controller),
                CrewArchiveRoster(controller: _controller),
                if (name != null && origin != null)
                  CrewSectionTitle(
                    l10n.crewMemberDetails(name),
                    liveRegion: true,
                  ),
                if (origin != null) Text(crewOriginLabel(l10n, origin)),
                if (feed != null) _FeedContext(member: feed),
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
        Text(l10n.crewSimContextNote),
      ],
    );
  }
}
