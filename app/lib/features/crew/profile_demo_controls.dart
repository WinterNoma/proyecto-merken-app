import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'profile_controller.dart';

class ProfileDemoControls extends StatelessWidget {
  const ProfileDemoControls({super.key, required this.controller});

  final ProfileController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final overview = controller.overview;
    final feedback = _feedbackMessage(l10n);
    return PulsysSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s2,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.profileScenarios,
              style: PulsysTypography.componentHeading,
            ),
          ),
          if (controller.mutatingDemo)
            _status(l10n.profileDemoWorking, Icons.hourglass_empty)
          else if (feedback != null)
            _status(feedback, _feedbackIcon),
          if (overview?.canLoadDemo == false &&
              controller.feedback != DemoFeedback.realDataPresent)
            _status(l10n.profileDemoUnavailable, Icons.lock_outline),
          if (overview != null) ..._actions(context, l10n, overview),
        ],
      ),
    );
  }

  List<Widget> _actions(
    BuildContext context,
    AppLocalizations l10n,
    HealthOverview overview,
  ) => [
    for (final scenario in DemoScenario.values)
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          alignment: AlignmentDirectional.centerStart,
        ),
        onPressed: overview.canLoadDemo && !controller.mutatingDemo
            ? () => _choose(context, overview, scenario: scenario)
            : null,
        child: _actionLabel(
          _scenarioLabel(l10n, scenario),
          _scenarioIcon(scenario),
        ),
      ),
    if (overview.isDemo) ...[
      const Divider(height: PulsysSpacing.s2),
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          alignment: AlignmentDirectional.centerStart,
        ),
        onPressed: controller.mutatingDemo
            ? null
            : () => _choose(context, overview),
        child: _actionLabel(l10n.profileClearAction, Icons.delete_outline),
      ),
    ],
  ];

  Widget _actionLabel(String label, IconData icon) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: PulsysSpacing.s2,
    children: [
      Icon(icon, size: PulsysSpacing.iconSize),
      Flexible(child: Text(label)),
    ],
  );

  Widget _status(String label, IconData icon) => Semantics(
    liveRegion: true,
    child: PulsysStatus(tone: PulsysTone.neutral, label: label, icon: icon),
  );

  IconData get _feedbackIcon => switch (controller.feedback) {
    DemoFeedback.loaded || DemoFeedback.removed => Icons.check_circle_outline,
    DemoFeedback.realDataPresent => Icons.lock_outline,
    DemoFeedback.loadFailed ||
    DemoFeedback.clearFailed ||
    null => Icons.info_outline,
  };

  Future<void> _choose(
    BuildContext context,
    HealthOverview overview, {
    DemoScenario? scenario,
  }) async {
    if (overview.isDemo) {
      final confirmed = await _confirmDemo(
        context,
        overview,
        scenario: scenario,
      );
      if (!confirmed || !context.mounted) return;
    }
    if (scenario == null) {
      await controller.clearDemo();
    } else {
      await controller.loadDemo(scenario);
    }
  }

  String? _feedbackMessage(AppLocalizations l10n) =>
      switch (controller.feedback) {
        DemoFeedback.loaded => l10n.profileDemoLoaded,
        DemoFeedback.removed => l10n.profileDemoRemoved,
        DemoFeedback.realDataPresent => l10n.profileDemoUnavailable,
        DemoFeedback.loadFailed => l10n.profileDemoLoadFailed,
        DemoFeedback.clearFailed => l10n.profileDemoClearFailed,
        null => null,
      };
}

Future<bool> _confirmDemo(
  BuildContext context,
  HealthOverview overview, {
  DemoScenario? scenario,
}) async {
  final l10n = AppLocalizations.of(context);
  final identity = overview.profile.identity;
  final target =
      identity?.displayName ?? identity?.astronautId ?? l10n.pulseDemoTag;
  final replace = scenario != null;
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        barrierColor: PulsysColors.scrim,
        builder: (context) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.all(PulsysSpacing.s4),
          actionsOverflowAlignment: OverflowBarAlignment.end,
          actionsOverflowButtonSpacing: PulsysSpacing.s2,
          title: Text(
            replace ? l10n.profileReplaceTitle : l10n.profileClearTitle,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: PulsysSpacing.s2,
            children: [
              PulsysStatus(
                tone: PulsysTone.neutral,
                icon: Icons.person_outline,
                label: target,
              ),
              if (scenario != null)
                Text(
                  _scenarioLabel(l10n, scenario),
                  style: PulsysTypography.bodyStrong,
                ),
              const Divider(height: PulsysSpacing.s2),
              Text(replace ? l10n.profileReplaceBody : l10n.profileClearBody),
            ],
          ),
          actions: [
            OutlinedButton(
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.confirmDialogCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                replace ? l10n.profileReplaceAction : l10n.profileClearAction,
              ),
            ),
          ],
        ),
      ) ??
      false;
}

String _scenarioLabel(AppLocalizations l10n, DemoScenario scenario) =>
    switch (scenario) {
      DemoScenario.routine => l10n.profileRoutine,
      DemoScenario.persistentChange => l10n.profilePersistentChange,
      DemoScenario.alarmEvent => l10n.profileAlarmEvent,
    };

IconData _scenarioIcon(DemoScenario scenario) => switch (scenario) {
  DemoScenario.routine => Icons.calendar_today_outlined,
  DemoScenario.persistentChange => Icons.timeline,
  DemoScenario.alarmEvent => Icons.notifications_active_outlined,
};
