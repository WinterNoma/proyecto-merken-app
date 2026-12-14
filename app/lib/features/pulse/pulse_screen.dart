import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/frame.dart';
import '../../design/indicator_icon.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'pulse_confirmation_dialog.dart';
import 'pulse_controller.dart';
import 'pulse_feedback.dart';
import 'pulse_form.dart';
import 'pulse_history.dart';
import 'pulse_status_card.dart';
import 'pulse_tag_chip.dart';

class PulsePage extends StatefulWidget {
  const PulsePage({required this.api, this.onHistoryChange, super.key});

  final PulsysApi api;
  final VoidCallback? onHistoryChange;

  @override
  State<PulsePage> createState() => _PulsePageState();
}

class _PulsePageState extends State<PulsePage> {
  late final PulseController _controller;

  @override
  void initState() {
    super.initState();
    _controller = PulseController(
      api: widget.api,
      onHistoryChange: widget.onHistoryChange,
    );
    unawaited(_controller.recoverAndRefresh());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PulseScreen(controller: _controller);
  }
}

class PulseScreen extends StatefulWidget {
  const PulseScreen({required this.controller, super.key});

  final PulseController controller;

  @override
  State<PulseScreen> createState() => _PulseScreenState();
}

// Back can arrive in the same frame as Save, before a PopScope rebuild.
final class _PulseExit extends PopEntry<void> {
  @override
  final ValueNotifier<bool> canPopNotifier = ValueNotifier(false);
}

class _PulseScreenState extends State<PulseScreen> {
  final _exit = _PulseExit();
  ModalRoute<dynamic>? _route;
  final TextEditingController _bpmController = TextEditingController();
  final TextEditingController _timeController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  final FocusNode _saveFocusNode = FocusNode();
  final GlobalKey _formKey = GlobalKey();
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _onControllerChanged();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (identical(route, _route)) return;
    _route?.unregisterPopEntry(_exit);
    _route = route;
    route?.registerPopEntry(_exit);
  }

  @override
  void didUpdateWidget(covariant PulseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _onControllerChanged();
    }
  }

  @override
  void dispose() {
    _route?.unregisterPopEntry(_exit);
    _exit.canPopNotifier.dispose();
    widget.controller.removeListener(_onControllerChanged);
    _bpmController.dispose();
    _timeController.dispose();
    _noteController.dispose();
    _saveFocusNode.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    _exit.canPopNotifier.value = widget.controller.canLeaveForm;
    _syncText(_bpmController, widget.controller.bpmText);
    _syncText(_timeController, widget.controller.measuredAtText);
    _syncText(_noteController, widget.controller.noteText);
    if (widget.controller.pendingConfirmation != null &&
        !_dialogOpen &&
        mounted) {
      _dialogOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_openConfirmations());
        }
      });
    }
  }

  void _syncText(TextEditingController field, String text) {
    if (field.text != text) {
      field.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  Future<void> _openConfirmations() async {
    try {
      while (true) {
        if (!mounted) {
          return;
        }
        final prepared = widget.controller.pendingConfirmation;
        if (prepared == null) {
          break;
        }
        final confirmed = await showPulseConfirmationDialog(
          context: context,
          prepared: prepared,
          timeSource: widget.controller.reviewTimeSource(prepared),
        );
        if (!mounted) {
          return;
        }
        if (confirmed) {
          await widget.controller.confirmPending();
        } else {
          await widget.controller.cancelConfirmation();
        }
      }
    } finally {
      _dialogOpen = false;
      if (mounted) {
        _saveFocusNode.requestFocus();
      }
    }
  }

  bool _revealCorrection(PulseCorrectionSelected notification) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final formContext = _formKey.currentContext;
      if (formContext != null) {
        unawaited(Scrollable.ensureVisible(formContext));
      }
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildScreen(l10n),
    );
  }

  Widget _buildScreen(AppLocalizations l10n) {
    final controller = widget.controller;
    final snapshot = controller.zoneSnapshot;
    final isDemo = snapshot?.isDemo ?? false;

    return PulsysFrame(
      appBar: AppBar(
        title: Text(l10n.wordmark),
        actions: <Widget>[
          if (isDemo)
            Padding(
              padding: const EdgeInsets.only(right: PulsysSpacing.s4),
              child: PulseTagChip(label: l10n.pulseDemoTag),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            PulsysSpacing.s4,
            PulsysSpacing.s4,
            PulsysSpacing.s4,
            PulsysSpacing.s5,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: _buildContents(l10n, snapshot),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContents(AppLocalizations l10n, ZoneSnapshot? snapshot) {
    final controller = widget.controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _PulseHeading(l10n: l10n),
        const SizedBox(height: PulsysSpacing.s3),
        if (controller.recoveryError != null) ...<Widget>[
          PulseRecoveryNotice(controller: controller),
          const SizedBox(height: PulsysSpacing.s3),
        ],
        if (snapshot != null) ...<Widget>[
          PulseStatusCard(
            snapshot: snapshot,
            isStale: controller.zonesLoadFailed,
          ),
          const SizedBox(height: PulsysSpacing.s3),
        ],
        if (controller.zonesLoadFailed) ...<Widget>[
          PulseRetryNotice(
            key: const ValueKey<String>('pulse-status-retry'),
            message: l10n.pulseStatusUnavailable,
            action: l10n.pulseStatusRetry,
            onRetry: controller.refreshZones,
          ),
          const SizedBox(height: PulsysSpacing.s3),
        ],
        PulseFormCard(
          key: _formKey,
          controller: controller,
          bpmController: _bpmController,
          timeController: _timeController,
          noteController: _noteController,
          saveFocusNode: _saveFocusNode,
          isDemo: snapshot?.isDemo ?? false,
        ),
        PulseFeedbackRegion(controller: controller),
        const SizedBox(height: PulsysSpacing.s4),
        NotificationListener<PulseCorrectionSelected>(
          onNotification: _revealCorrection,
          child: PulseHistorySection(controller: controller),
        ),
      ],
    );
  }
}

class _PulseHeading extends StatelessWidget {
  const _PulseHeading({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Row(
        children: <Widget>[
          const IndicatorIcon(Indicator.heartRate, size: 26),
          const SizedBox(width: PulsysSpacing.s3),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                l10n.pulseScreenTitle,
                style: PulsysTypography.sectionTitle,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: PulsysSpacing.s1),
      Text(l10n.pulseSectionSubtitle, style: PulsysTypography.caption),
    ],
  );
}
