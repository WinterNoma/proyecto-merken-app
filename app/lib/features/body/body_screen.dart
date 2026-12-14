import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/frame.dart';
import '../../design/surface.dart';
import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'body_controller.dart';
import 'body_detail.dart';
import 'body_figure.dart';
import 'body_presentation.dart';
import 'body_stage.dart';

export 'body_stage.dart' show BodyStage;

class BodyScreen extends StatefulWidget {
  const BodyScreen({super.key, required this.api});

  final PulsysApi api;

  @override
  State<BodyScreen> createState() => _BodyScreenState();
}

class _BodyScreenState extends State<BodyScreen> {
  late BodyController _controller;

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  void _loadSession() {
    _controller = BodyController(widget.api);
    unawaited(_controller.load());
  }

  @override
  void didUpdateWidget(BodyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.api, oldWidget.api)) {
      _controller.dispose();
      _loadSession();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PulsysFrame(
      appBar: AppBar(title: Text(l10n.bodyTitle)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => SingleChildScrollView(
            padding: const EdgeInsets.all(PulsysSpacing.s3),
            child: switch (_controller.state) {
              BodyLoading() => Semantics(
                liveRegion: true,
                child: Text(l10n.bodyLoading),
              ),
              BodyLoadError() => PulsysSurface(
                child: Column(
                  spacing: PulsysSpacing.s2,
                  children: <Widget>[
                    Semantics(
                      liveRegion: true,
                      child: Text(l10n.bodyLoadError),
                    ),
                    OutlinedButton(
                      onPressed: _controller.load,
                      child: Text(l10n.bodyRetry),
                    ),
                  ],
                ),
              ),
              final BodyLoaded data => BodyPanel(snapshot: data.snapshot),
            },
          ),
        ),
      ),
    );
  }
}

class BodyPanel extends StatefulWidget {
  const BodyPanel({
    super.key,
    required this.snapshot,
    this.onSymptom,
    this.onZonePressed,
    this.leading,
    this.trailing,
  });

  final ZoneSnapshot snapshot;
  final ValueChanged<BodyZone>? onSymptom;
  final ValueChanged<Offset>? onZonePressed;
  final List<Widget>? leading;
  final List<Widget>? trailing;

  @override
  State<BodyPanel> createState() => _BodyPanelState();
}

class _BodyPanelState extends State<BodyPanel> {
  static const _extraZones = [BodyZone.back, BodyZone.other];

  final _modeControl = GlobalKey();
  DialogRoute<void>? _detail;
  BodyZone? _selected;
  bool _showList = false;

  bool get _withVitals => widget.leading != null || widget.trailing != null;

  @override
  void didUpdateWidget(BodyPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.snapshot.isDemo != oldWidget.snapshot.isDemo) {
      _discardDetail();
      _selected = null;
    }
  }

  void _discardDetail() {
    final route = _detail;
    _detail = null;
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) {
          route.navigator?.removeRoute(route);
        }
      });
    }
  }

  @override
  void dispose() {
    _discardDetail();
    super.dispose();
  }

  void _toggleView() {
    setState(() => _showList = !_showList);
    if (_withVitals) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_modeControl.currentContext case final control?) {
          unawaited(
            Scrollable.ensureVisible(
              control,
              alignmentPolicy: _showList
                  ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
                  : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            ),
          );
        }
      });
    }
  }

  Future<void> _select(
    BodyZone zone,
    BodyLoaded data, {
    Offset? location,
  }) async {
    if (_detail != null) return;
    setState(() => _selected = zone);
    final route = DialogRoute<void>(
      context: context,
      builder: (dialogContext) => BodyDetail(
        zone: zone,
        state: data.zones[zone],
        snapshot: data.snapshot,
        onRecord: widget.onSymptom == null
            ? null
            : () {
                Navigator.of(dialogContext).pop();
                if (mounted) widget.onSymptom?.call(zone);
              },
      ),
    );
    _detail = route;
    await Navigator.of(context).push(route);
    if (!mounted || !identical(_detail, route)) return;
    _detail = null;
    if (location != null && ModalRoute.of(context)?.isCurrent == true) {
      widget.onZonePressed?.call(location);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final data = BodyLoaded(widget.snapshot);
    void select(BodyZone zone, {Offset? location}) =>
        unawaited(_select(zone, data, location: location));
    final legend = _ZoneLegend(zones: data.zones);
    final heading = Semantics(
      header: true,
      child: Text(
        _showList ? l10n.bodyList : l10n.bodyFront,
        style: PulsysTypography.componentHeading,
      ),
    );
    final figure = BodyFigure(
      zones: data.zones,
      selected: _selected,
      onSelect: select,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: [
        if (!_withVitals) ...[
          if (data.snapshot.isDemo)
            Text(l10n.bodyDemo, style: PulsysTypography.identifier),
          _modeButton(l10n),
          heading,
        ],
        BodyStage(
          key: const ValueKey<String>('body-stage'),
          leading: widget.leading,
          trailing: widget.trailing,
          fullWidth: _showList,
          child: _showList
              ? _zoneList(data, select, l10n, heading, legend)
              : (_withVitals ? _compactFigure(l10n, figure) : figure),
        ),
        if (!_showList) ...[
          for (final zone in _extraZones)
            if (!_withVitals ||
                data.zones[zone]?.status == EvaluationStatus.alarm)
              _zoneButton(zone, 'figure', data, select, l10n),
          if (!_withVitals) PulsysSurface(child: legend),
        ],
      ],
    );
  }

  Widget _modeButton(AppLocalizations l10n) {
    if (!_withVitals) {
      return OutlinedButton(
        key: _modeControl,
        onPressed: _toggleView,
        child: Text(_showList ? l10n.bodyShowFigure : l10n.bodyShowList),
      );
    }
    return TextButton(
      key: _modeControl,
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(
          Size.square(PulsysSpacing.minTarget),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(
            horizontal: PulsysSpacing.s2,
            vertical: PulsysSpacing.s1,
          ),
        ),
        textStyle: const WidgetStatePropertyAll(PulsysTypography.label),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? const BorderSide(
                  color: PulsysColors.focus,
                  width: PulsysBorders.focus,
                )
              : BorderSide.none,
        ),
      ),
      onPressed: _toggleView,
      child: Text(_showList ? l10n.bodyShowFigure : l10n.recordHistoryAllZones),
    );
  }

  Widget _compactFigure(AppLocalizations l10n, Widget figure) => Column(
    spacing: PulsysSpacing.s1,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        label: l10n.bodyFront,
        container: true,
        explicitChildNodes: true,
        child: figure,
      ),
      Center(child: _modeButton(l10n)),
    ],
  );

  Widget _zoneList(
    BodyLoaded data,
    ValueChanged<BodyZone> select,
    AppLocalizations l10n,
    Widget heading,
    Widget legend,
  ) => Padding(
    padding: const EdgeInsets.all(PulsysSpacing.s2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: [
        if (_withVitals) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _modeButton(l10n),
          ),
          heading,
        ],
        legend,
        for (final zone in BodyZone.values)
          _zoneButton(zone, 'list', data, select, l10n),
      ],
    ),
  );

  Widget _zoneButton(
    BodyZone zone,
    String view,
    BodyLoaded data,
    ValueChanged<BodyZone> select,
    AppLocalizations l10n,
  ) => BodyZoneButton(
    key: ValueKey('$view-${zone.id(l10n)}'),
    zone: zone,
    status: BodyStatus.from(data.zones[zone]?.status),
    selected: _selected == zone,
    onSelect: select,
  );
}

class _ZoneLegend extends StatelessWidget {
  const _ZoneLegend({required this.zones});

  final Map<BodyZone, ZoneState> zones;

  @override
  Widget build(BuildContext context) {
    final statuses = {
      for (final zone in BodyZone.values) BodyStatus.from(zones[zone]?.status),
    };
    return Column(
      key: const ValueKey('body-status-legend'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s1,
      children: [
        Semantics(
          header: true,
          child: Text(
            AppLocalizations.of(context).bodyLegendTitle,
            style: PulsysTypography.label,
          ),
        ),
        Wrap(
          spacing: PulsysSpacing.s4,
          runSpacing: PulsysSpacing.s1,
          children: [
            for (final status in BodyStatus.values)
              if (statuses.contains(status)) BodyStatusLabel(status),
          ],
        ),
      ],
    );
  }
}
