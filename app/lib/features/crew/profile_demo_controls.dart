import 'package:material_ui/material_ui.dart';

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
    return Column(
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
          Semantics(liveRegion: true, child: Text(l10n.profileDemoWorking))
        else if (feedback != null)
          Semantics(liveRegion: true, child: Text(feedback)),
        if (overview?.canLoadDemo == false &&
            controller.feedback != DemoFeedback.realDataPresent)
          Text(l10n.profileDemoUnavailable),
        if (overview != null) ...[
          for (final scenario in DemoScenario.values)
            OutlinedButton(
              onPressed: overview.canLoadDemo && !controller.mutatingDemo
                  ? () => _choose(context, overview, scenario: scenario)
                  : null,
              child: Text(_scenarioLabel(l10n, scenario)),
            ),
          if (overview.isDemo)
            OutlinedButton(
              onPressed: controller.mutatingDemo
                  ? null
                  : () => _choose(context, overview),
              child: Text(l10n.profileClearAction),
            ),
        ],
      ],
    );
  }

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
          title: Text(
            replace ? l10n.profileReplaceTitle : l10n.profileClearTitle,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: PulsysSpacing.s2,
            children: [
              Text(target, style: PulsysTypography.bodyStrong),
              if (scenario != null) Text(_scenarioLabel(l10n, scenario)),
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
