import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../events/event_history_screen.dart';
import '../reports/report_screen.dart';
import 'profile_controller.dart';
import 'profile_demo_controls.dart';
import 'profile_identity_card.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.api, this.onOpenCrew});

  final PulsysApi api;
  final Future<void> Function()? onOpenCrew;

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
    _controller = ProfileController(widget.api);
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
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            l10n.profileTitle,
            style: PulsysTypography.componentHeading,
          ),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(PulsysSpacing.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: PulsysSpacing.s4,
              children: [
                _identity(l10n),
                ..._navigation(l10n),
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
      return Semantics(liveRegion: true, child: Text(l10n.profileLoading));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: PulsysSpacing.s2,
      children: [
        Semantics(liveRegion: true, child: Text(l10n.profileUnavailable)),
        OutlinedButton(
          onPressed: _controller.refresh,
          child: Text(l10n.bodyRetry),
        ),
      ],
    );
  }

  List<Widget> _navigation(AppLocalizations l10n) {
    final enabled = !_controller.mutatingDemo;
    return [
      OutlinedButton(
        onPressed: enabled ? _openReport : null,
        child: Text(l10n.profileReportTitle),
      ),
      OutlinedButton(
        onPressed: enabled ? _openEvents : null,
        child: Text(l10n.profileEventsTitle),
      ),
      if (widget.onOpenCrew != null)
        OutlinedButton(
          onPressed: enabled ? _openCrew : null,
          child: Text(l10n.profileOpenCrew),
        ),
    ];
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
        builder: (_) => EventHistoryScreen(api: widget.api),
      ),
    );
    if (mounted) await _controller.refresh();
  }
}
