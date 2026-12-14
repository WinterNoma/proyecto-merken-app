import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/frame.dart';
import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../events/event_history_screen.dart';
import '../reports/report_screen.dart';
import 'crew_action_row.dart';
import 'profile_controller.dart';
import 'profile_demo_controls.dart';
import 'profile_identity_card.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.api,
    this.onOpenCrew,
    this.onHistoryChange,
  });

  final PulsysApi api;
  final Future<void> Function()? onOpenCrew;
  final VoidCallback? onHistoryChange;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late ProfileController _controller;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void didUpdateWidget(ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.api, oldWidget.api)) return;
    _controller.dispose();
    _loadProfile();
  }

  void _loadProfile() {
    _controller = ProfileController(
      widget.api,
      onHistoryChange: widget.onHistoryChange,
    );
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
    return PopScope(
      canPop: !_controller.mutatingDemo,
      child: PulsysFrame(
        appBar: AppBar(
          title: Text(
            l10n.profileTitle,
            style: PulsysTypography.componentHeading,
          ),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(PulsysSpacing.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: PulsysSpacing.s3,
              children: [
                _identity(l10n),
                _navigation(l10n),
                ProfileDemoControls(controller: _controller),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _identity(AppLocalizations l10n) {
    final overview = _controller.overview;
    if (overview != null) return ProfileIdentityCard(profile: overview.profile);
    if (_controller.loading) {
      return PulsysSurface(
        child: Semantics(
          liveRegion: true,
          child: PulsysStatus(
            tone: PulsysTone.neutral,
            label: l10n.profileLoading,
            icon: Icons.hourglass_empty,
          ),
        ),
      );
    }
    return PulsysSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: PulsysSpacing.s2,
        children: [
          Semantics(liveRegion: true, child: Text(l10n.profileUnavailable)),
          OutlinedButton(
            onPressed: _controller.refresh,
            child: Text(l10n.bodyRetry),
          ),
        ],
      ),
    );
  }

  Widget _navigation(AppLocalizations l10n) {
    final enabled = !_controller.mutatingDemo;
    return PulsysSurface(
      padding: const EdgeInsets.all(PulsysSpacing.s1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CrewActionRow(
            label: l10n.profileReportTitle,
            icon: Icons.description_outlined,
            onPressed: enabled ? _openReport : null,
          ),
          const Divider(height: 1),
          CrewActionRow(
            label: l10n.profileEventsTitle,
            icon: Icons.history,
            onPressed: enabled ? _openEvents : null,
          ),
          if (widget.onOpenCrew != null) ...[
            const Divider(height: 1),
            CrewActionRow(
              label: l10n.profileOpenCrew,
              icon: Icons.groups_outlined,
              onPressed: enabled ? _openCrew : null,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openCrew() async {
    final controller = _controller;
    await widget.onOpenCrew?.call();
    if (mounted && identical(controller, _controller)) {
      await controller.refresh();
    }
  }

  Future<void> _openReport() => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => ReportScreen(api: widget.api)),
  );

  Future<void> _openEvents() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => EventHistoryScreen(
          api: widget.api,
          onHistoryChange: widget.onHistoryChange,
        ),
      ),
    );
    if (mounted) await _controller.refresh();
  }
}
