import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/colors.dart';
import '../../../design/tokens/spacing.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../records/record_format.dart';
import 'crew_controller.dart';
import 'crew_labels.dart';

class CrewImportPanel extends StatelessWidget {
  const CrewImportPanel({super.key, required this.controller});

  final CrewController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final feedback = _feedback(l10n);
    final receipt = controller.receipt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: [
        if (controller.selection != null) ..._controls(context, l10n),
        if (feedback != null) CrewNotice(feedback),
        ..._receiptControls(l10n),
        if (receipt != null) ..._receipt(l10n, receipt),
      ],
    );
  }

  List<Widget> _controls(BuildContext context, AppLocalizations l10n) {
    final status = _status(l10n);
    return [
      if (status != null) CrewNotice(status),
      if (controller.canLoadDemo == null && controller.phase == null)
        OutlinedButton(
          onPressed: controller.checkingImport
              ? null
              : controller.readImportStatus,
          child: Text(l10n.crewRetry),
        ),
      OutlinedButton(
        onPressed: controller.canPreview ? () => _review(context) : null,
        child: Text(l10n.crewImportReview),
      ),
    ];
  }

  String? _status(AppLocalizations l10n) => switch (controller.phase) {
    CrewImportPhase.preparing => l10n.crewImportBusy,
    CrewImportPhase.reviewing || CrewImportPhase.checkingReceipt => null,
    CrewImportPhase.confirming => l10n.crewImportConfirming,
    null when controller.checkingImport => l10n.crewImportGateLoading,
    null when controller.canLoadDemo == null => l10n.crewImportGateFailed,
    null when controller.canLoadDemo == false => l10n.crewImportBlocked,
    null => null,
  };

  String? _feedback(AppLocalizations l10n) => switch (controller.feedback) {
    CrewImportFeedback.previewFailed => l10n.crewImportPreviewFailed,
    CrewImportFeedback.confirmFailed => l10n.crewImportFailed,
    CrewImportFeedback.gateChanged => l10n.crewImportGateChanged,
    CrewImportFeedback.cancelled => l10n.crewImportCancelled,
    CrewImportFeedback.receiptUncertain => l10n.crewImportOutcomeUnknown,
    CrewImportFeedback.receiptMissing => l10n.crewImportNoReceipt,
    CrewImportFeedback.pendingPulse => l10n.crewImportPendingPulse,
    CrewImportFeedback.pendingAction => l10n.crewImportPendingAction,
    null => null,
  };

  List<Widget> _receiptControls(AppLocalizations l10n) => [
    if (controller.readingReceipt && controller.receipt == null)
      CrewNotice(l10n.crewImportCheckingReceipt),
    if (controller.lastReceiptFailed)
      CrewNotice(l10n.crewImportReceiptUnavailable),
    if (controller.canRecoverReceipt || controller.lastReceiptFailed)
      OutlinedButton(
        onPressed: controller.canRecoverReceipt
            ? controller.recoverImportReceipt
            : controller.readLastReceipt,
        child: Text(l10n.crewImportCheckReceipt),
      ),
  ];

  List<Widget> _receipt(AppLocalizations l10n, ImportReceipt receipt) => [
    CrewNotice(
      l10n.crewImportDone(receipt.imported, receipt.name, receipt.excluded),
    ),
    Text(l10n.crewImportReceiptSource(crewOriginLabel(l10n, receipt.origin))),
  ];

  Future<void> _review(BuildContext context) async {
    final preview = await controller.prepareImport();
    if (preview == null) return;
    if (!context.mounted) {
      controller.cancelImport(preview);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: PulsysColors.scrim,
      builder: (context) => _ImportDialog(preview: preview),
    );
    if (confirmed == true && context.mounted) {
      await controller.confirmImport(preview);
    } else {
      controller.cancelImport(preview);
    }
  }
}

class _ImportDialog extends StatelessWidget {
  const _ImportDialog({required this.preview});

  final ImportPreview preview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final origin = importOrigin(preview.target);
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.crewImportPreviewTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: PulsysSpacing.s2,
        children: [
          Text(l10n.crewImportPreviewMember(preview.name)),
          Text(l10n.crewImportPreviewSource(crewOriginLabel(l10n, origin))),
          Text(l10n.crewImportCounts(preview.accepted, preview.excluded)),
          Text(
            l10n.crewImportCoverage(
              utcLabel(preview.fromUtc),
              utcLabel(preview.toUtc),
            ),
          ),
          if (origin == CrewOrigin.simulatedFeed) ...[
            Text(l10n.crewImportFeedWindow),
            Text(l10n.crewImportFeedTime),
          ],
          Text(
            preview.replacesDemo
                ? l10n.crewImportReplacement
                : l10n.crewImportWrite,
          ),
        ],
      ),
      actions: [
        OutlinedButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.crewImportCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            preview.replacesDemo
                ? l10n.crewImportReplace
                : l10n.crewImportCommit,
          ),
        ),
      ],
    );
  }
}
