import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/frame.dart';
import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/spacing.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../pulse/pulse_screen.dart';
import 'manual_form_attempt.dart';
import 'manual_form_fields.dart';
import 'manual_form_review.dart';

typedef FormFieldLabel = String? Function(AppLocalizations l10n, String field);

class ManualFormPage extends StatefulWidget {
  const ManualFormPage({
    required this.api,
    required this.title,
    required this.submitLabel,
    required this.fields,
    required this.prepare,
    required this.fieldLabel,
    this.onHistoryChange,
    super.key,
  });

  final PulsysApi api;
  final String title;
  final String submitLabel;
  final Widget fields;
  final PrepareFormAction prepare;
  final FormFieldLabel fieldLabel;
  final VoidCallback? onHistoryChange;

  @override
  State<ManualFormPage> createState() => _ManualFormPageState();
}

class _ManualFormPageState extends State<ManualFormPage> {
  final _form = GlobalKey<FormState>();
  late final ManualFormAttempt _attempt;
  bool _dirty = false;
  bool _discardDialogOpen = false;
  bool _pulseRouteOpen = false;

  @override
  void initState() {
    super.initState();
    _attempt = ManualFormAttempt(
      widget.api.journal,
      onHistoryChange: widget.onHistoryChange,
    );
    unawaited(_attempt.recover());
  }

  @override
  void dispose() {
    _attempt.dispose();
    super.dispose();
  }

  void _edited() {
    if (!_dirty) {
      setState(() => _dirty = true);
    }
    _attempt.clearError();
  }

  void _submit() {
    final invalid = _form.currentState?.validateGranularly();
    if (invalid == null) return;
    if (invalid.isNotEmpty) {
      _showFirstError(invalid.first);
      return;
    }
    FocusScope.of(context).unfocus();
    unawaited(_attempt.submit(widget.prepare));
  }

  void _showFirstError(FormFieldState<Object?> field) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!field.mounted || !field.hasError) return;
      unawaited(Scrollable.ensureVisible(field.context, alignment: .12));
      ManualFieldLabel.focusNodeOf(field.context)?.requestFocus();
    });
  }

  Future<void> _requestBack() async {
    if (_discardDialogOpen || !_attempt.canLeave) {
      return;
    }
    if (_hasUnsavedEdits) {
      _discardDialogOpen = true;
      final discard = await _askToDiscard();
      _discardDialogOpen = false;
      if (!discard || !mounted) {
        return;
      }
    }
    Navigator.of(context).pop<void>();
  }

  bool get _hasUnsavedEdits =>
      _dirty &&
      (_attempt.phase != ManualFormPhase.saved || _attempt.earlierReceipt);

  Future<bool> _askToDiscard() async {
    final l10n = AppLocalizations.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(l10n.formDiscardTitle),
        content: Text(l10n.formDiscardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.formKeepEditing),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.formDiscardDraft),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  void _continueFromReceipt() {
    if (_attempt.earlierReceipt) {
      _attempt.continueAfterReceipt();
    } else {
      Navigator.of(context).pop<void>();
    }
  }

  Future<void> _openPulse() async {
    if (_pulseRouteOpen) {
      return;
    }
    _pulseRouteOpen = true;
    try {
      final api = widget.api;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              PulsePage(api: api, onHistoryChange: widget.onHistoryChange),
        ),
      );
      if (mounted) {
        await _attempt.recover();
      }
    } finally {
      _pulseRouteOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _attempt,
    builder: (context, _) => _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasPreviousRoute = ModalRoute.of<void>(context)?.canPop ?? false;
    return PopScope<void>(
      canPop: _attempt.canLeave && !_hasUnsavedEdits,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_requestBack());
        }
      },
      child: PulsysFrame(
        appBar: AppBar(
          title: Text(l10n.wordmark),
          automaticallyImplyLeading: false,
          leading: hasPreviousRoute
              ? IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: _attempt.canLeave
                      ? () => unawaited(_requestBack())
                      : null,
                  icon: const BackButtonIcon(),
                )
              : null,
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: ValueKey(_attempt.phase),
            primary: false,
            padding: const EdgeInsets.all(PulsysSpacing.s4),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: _contents(l10n),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _contents(AppLocalizations l10n) => switch (_attempt.phase) {
    ManualFormPhase.editing => _editor(l10n),
    ManualFormPhase.review => ManualFormReview(attempt: _attempt),
    ManualFormPhase.saved => ManualFormReceipt(
      receipt: _attempt.receipt!,
      earlier: _attempt.earlierReceipt,
      onContinue: _continueFromReceipt,
    ),
    ManualFormPhase.retrySave => _retryNotice(
      l10n.formUnresolvedSave,
      l10n.formRetrySave,
      _attempt.retrySave,
    ),
    ManualFormPhase.retryDiscard => _retryNotice(
      l10n.formUnresolvedDiscard,
      l10n.formRetryDiscard,
      _attempt.discardReview,
    ),
    ManualFormPhase.recoveryBlocked
        when _attempt.error?.code == ApiErrorCodes.pendingPulse =>
      _retryNotice(l10n.formPendingPulse, l10n.formOpenPulse, _openPulse),
    ManualFormPhase.recoveryBlocked => _retryNotice(
      _recoveryMessage(l10n),
      l10n.pulseRecoveryRetry,
      _attempt.recover,
    ),
    ManualFormPhase.recoveryRejected => _retryNotice(
      l10n.formRecoveryRejected,
      l10n.formContinueToForm,
      _attempt.recover,
    ),
    _ => _status(
      _attempt.phase == ManualFormPhase.checking
          ? l10n.formCheckPending
          : l10n.pulseSavingAction,
    ),
  };

  Widget _editor(AppLocalizations l10n) {
    final error = _attempt.error;
    return Form(
      key: _form,
      onChanged: _edited,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: PulsysSpacing.s3,
        children: [
          ManualFormHeading(widget.title),
          if (error != null)
            _notice(
              _errorMessage(l10n, error),
              tone: PulsysTone.warn,
              icon: Icons.error_outline,
            ),
          widget.fields,
          FilledButton(
            key: const ValueKey<String>('manual-submit'),
            onPressed: _submit,
            child: Text(widget.submitLabel, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }

  Widget _retryNotice(
    String message,
    String label,
    Future<void> Function() retry,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: PulsysSpacing.s3,
    children: [
      ManualFormHeading(widget.title),
      _notice(message, tone: PulsysTone.warn, icon: Icons.error_outline),
      OutlinedButton(
        onPressed: () => unawaited(retry()),
        child: Text(label, textAlign: TextAlign.center),
      ),
    ],
  );

  Widget _status(String message) => PulsysSurface(
    child: Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: PulsysSpacing.s3,
        children: [
          if (_attempt.busy)
            const SizedBox.square(
              dimension: PulsysSpacing.iconSize,
              child: CircularProgressIndicator(
                strokeWidth: PulsysBorders.control,
              ),
            ),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );

  Widget _notice(
    String message, {
    required PulsysTone tone,
    required IconData icon,
  }) => PulsysSurface(
    tone: tone,
    child: Semantics(
      liveRegion: true,
      child: PulsysStatus(tone: tone, label: message, icon: icon),
    ),
  );

  String _errorMessage(AppLocalizations l10n, ApiError error) {
    final field = error.field;
    final label = field == null ? null : widget.fieldLabel(l10n, field);
    return switch (error.code) {
      ApiErrorCodes.actionExpired => l10n.formDestinationChanged,
      ApiErrorCodes.idempotencyConflict => l10n.formConflictingKey,
      ApiErrorCodes.notFound when field == ApiFields.replaces =>
        l10n.formInvalidCorrection,
      ApiErrorCodes.unresolvedRoot => l10n.formInvalidCorrection,
      ApiErrorCodes.invalidValue when label != null => l10n.formInvalidField(
        label,
      ),
      _ when error.isDefinitiveRejection => l10n.formRejected,
      _ => l10n.formPreparingUnavailable,
    };
  }

  String _recoveryMessage(AppLocalizations l10n) =>
      switch (_attempt.error?.code) {
        ApiErrorCodes.unsupportedActionVersion => l10n.formRecoveryNewer,
        _ => l10n.formRecoveryBlocked,
      };
}
