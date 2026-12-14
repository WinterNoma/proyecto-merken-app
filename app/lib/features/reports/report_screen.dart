import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/frame.dart';
import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../records/record_format.dart';
import 'report_controller.dart';
import 'report_preview.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.api});

  final PulsysApi api;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late ReportController _controller;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  @override
  void didUpdateWidget(ReportScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.api, oldWidget.api)) return;
    _controller.dispose();
    _loadReport();
  }

  void _loadReport() {
    _controller = ReportController(widget.api);
    unawaited(_controller.loadPreview());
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
      canPop: !_controller.busy,
      child: PulsysFrame(
        appBar: AppBar(
          title: Text(
            l10n.profileReportTitle,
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
                _exportControls(l10n),
                if (_controller.receipt case final ExportReceipt receipt)
                  _ReportExportReceipt(
                    receipt: receipt,
                    copyControls: _copyControls(l10n),
                  ),
                _preview(l10n),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _exportControls(AppLocalizations l10n) {
    final exporting = _controller.exporting;
    final failure = switch (_controller.failure) {
      ReportExportFailure.general => l10n.profileReportExportFailed,
      ReportExportFailure.telemetryLimit => l10n.profileReportTelemetryTooLarge,
      null => null,
    };
    return PulsysSurface(
      radius: PulsysRadii.panel,
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s2,
        children: [
          Text(
            l10n.profileReportExportBody,
            style: PulsysTypography.bodyStrong,
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(l10n.profileReportTelemetry),
            value: _controller.includeTelemetry,
            onChanged: _controller.busy
                ? null
                : (value) => _controller.selectContents(
                    includeTelemetry: value == true,
                  ),
          ),
          FilledButton.icon(
            onPressed: _controller.busy ? null : _controller.export,
            icon: Icon(
              exporting ? Icons.hourglass_empty : Icons.file_download_outlined,
            ),
            label: Text(
              exporting
                  ? l10n.profileReportExporting
                  : l10n.profileReportExport,
            ),
          ),
          if (failure != null) _reportNotice(failure, Icons.error_outline),
        ],
      ),
    );
  }

  Widget _copyControls(AppLocalizations l10n) {
    final localFiles = Theme.of(context).platform == TargetPlatform.iOS;
    final message = switch (_controller.copy) {
      ReportCopyStatus.idle => null,
      ReportCopyStatus.copying => l10n.reportSavingCopy,
      ReportCopyStatus.saved =>
        localFiles ? l10n.reportCopySavedIos : l10n.reportCopySaved,
      ReportCopyStatus.cancelled => l10n.reportCopyCancelled,
      ReportCopyStatus.failed => l10n.reportCopyFailed,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: [
        Text(
          localFiles ? l10n.reportCopyWarningIos : l10n.reportCopyWarning,
          style: PulsysTypography.caption,
        ),
        OutlinedButton.icon(
          onPressed: _controller.busy ? null : _controller.saveCopy,
          icon: const Icon(Icons.copy_outlined),
          label: Text(
            localFiles ? l10n.reportSaveCopyIos : l10n.reportSaveCopy,
          ),
        ),
        if (message != null) Semantics(liveRegion: true, child: Text(message)),
      ],
    );
  }

  Widget _preview(AppLocalizations l10n) {
    final overview = _controller.preview;
    if (overview != null) return ReportPreview(overview: overview);
    if (_controller.loading) {
      return PulsysSurface(
        child: _reportNotice(l10n.profileReportLoading, Icons.hourglass_empty),
      );
    }
    return PulsysSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: PulsysSpacing.s2,
        children: [
          _reportNotice(l10n.profileReportUnavailable, Icons.info_outline),
          OutlinedButton(
            onPressed: _controller.loadPreview,
            child: Text(l10n.bodyRetry),
          ),
        ],
      ),
    );
  }
}

class _ReportExportReceipt extends StatelessWidget {
  const _ReportExportReceipt({
    required this.receipt,
    required this.copyControls,
  });

  final ExportReceipt receipt;
  final Widget copyControls;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PulsysSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s2,
        children: [
          _reportNotice(l10n.profileReportExported, Icons.check_circle_outline),
          SelectableText(receipt.path, style: PulsysTypography.dataCaption),
          Text(
            l10n.profileRow(
              l10n.profileReportExportedAt,
              utcLabel(receipt.generatedAtUtc),
            ),
            style: PulsysTypography.caption,
          ),
          Text(l10n.profileReportExportSize(receipt.bytes)),
          Text(
            l10n.profileReportExportCounts(
              receipt.records,
              receipt.events,
              receipt.evaluations,
              receipt.telemetry,
            ),
          ),
          const Divider(),
          copyControls,
        ],
      ),
    );
  }
}

Widget _reportNotice(String label, IconData icon) => Semantics(
  container: true,
  liveRegion: true,
  child: PulsysStatus(tone: PulsysTone.neutral, label: label, icon: icon),
);
