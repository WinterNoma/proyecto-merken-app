import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'pulse_format.dart';

Future<bool> showPulseConfirmationDialog({
  required BuildContext context,
  required PreparedPulse prepared,
  required RecordSource? timeSource,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: PulsysColors.scrim,
    builder: (BuildContext dialogContext) {
      return _PulseConfirmationDialog(
        prepared: prepared,
        timeSource: timeSource,
      );
    },
  );
  return result ?? false;
}

class _PulseConfirmationDialog extends StatelessWidget {
  const _PulseConfirmationDialog({
    required this.prepared,
    required this.timeSource,
  });

  final PreparedPulse prepared;
  final RecordSource? timeSource;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final removesDemo = prepared.demoToReplace != null;
    final confirmLabel = removesDemo
        ? l10n.pulseSaveRealDataAction
        : l10n.confirmDialogConfirm;

    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.all(PulsysSpacing.s4),
      title: Text(l10n.confirmDialogTitle),
      content: _details(l10n, removesDemo: removesDemo),
      actionsAlignment: MainAxisAlignment.end,
      actionsOverflowButtonSpacing: PulsysSpacing.s2,
      actionsOverflowDirection: VerticalDirection.down,
      actions: <Widget>[
        OutlinedButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.confirmDialogCancel, textAlign: TextAlign.center),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel, textAlign: TextAlign.center),
        ),
      ],
    );
  }

  Widget _details(AppLocalizations l10n, {required bool removesDemo}) =>
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _reading(l10n),
            if (prepared.warnings.isNotEmpty) ...<Widget>[
              const SizedBox(height: PulsysSpacing.s3),
              Text(
                l10n.confirmDialogWarningsIntro,
                style: PulsysTypography.bodyStrong,
              ),
              for (final warning in prepared.warnings) ...<Widget>[
                const SizedBox(height: PulsysSpacing.s2),
                PulsysStatus(
                  tone: PulsysTone.warn,
                  icon: Icons.warning_amber_rounded,
                  label: PulseFormat.warningMessage(
                    l10n,
                    warning,
                    measurementTime: timeSource?.isObservationTime == false,
                  ),
                ),
              ],
            ],
            if (removesDemo) ...<Widget>[
              const SizedBox(height: PulsysSpacing.s3),
              _demoNotice(l10n),
            ],
            const SizedBox(height: PulsysSpacing.s3),
            Text(l10n.confirmDialogLocalNote, style: PulsysTypography.caption),
          ],
        ),
      );

  Widget _reading(AppLocalizations l10n) => PulsysSurface(
    radius: PulsysRadii.md,
    padding: const EdgeInsets.all(PulsysSpacing.s3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          PulseFormat.readingSummary(
            l10n,
            prepared.bpm,
            prepared.measuredAtUtc,
            source: timeSource,
            preciseTime: prepared.replaces != null,
          ),
          style: PulsysTypography.dataBody,
        ),
        const SizedBox(height: PulsysSpacing.s1),
        Text(_destination(l10n), style: PulsysTypography.caption),
      ],
    ),
  );

  String _destination(AppLocalizations l10n) => switch (prepared.target) {
    LocalPulseTarget(:final astronautId) => l10n.pulseDestinationLabel(
      astronautId ?? l10n.pulseLocalProfile,
    ),
    DemoPulseTarget(demo: DemoTarget(astronautId: final astronautId?)) =>
      l10n.pulseDemoDestination(astronautId),
    DemoPulseTarget() => l10n.pulseDestinationLabel(l10n.pulseDemoTag),
  };

  Widget _demoNotice(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      const Divider(),
      PulsysStatus(
        tone: PulsysTone.warn,
        icon: Icons.warning_amber_rounded,
        label: l10n.confirmDialogDemoTitle,
      ),
      const SizedBox(height: PulsysSpacing.s1),
      Text(l10n.confirmDialogDemoBody, style: PulsysTypography.caption),
    ],
  );
}
