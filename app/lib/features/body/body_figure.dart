import 'package:material_ui/material_ui.dart';

import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import 'body_geometry.dart';
import 'body_presentation.dart';

const _image = AssetImage('lib/design/images/body.png');
const _targetSize = PulsysSpacing.minTarget;
const _targetRadius = _targetSize / 2;

final class _FigureLayout {
  _FigureLayout(this.width) : image = _imageRect(width);

  final double width;
  final Rect image;

  static Rect _imageRect(double width) {
    final imageWidth = (width - 16).clamp(0.0, 224.0);
    final height = imageWidth / bodyImageSize.aspectRatio;
    return Rect.fromLTWH((width - imageWidth) / 2, 0, imageWidth, height);
  }

  Offset imagePosition(Offset point) =>
      image.topLeft + _scaleToImage(point, image.size);

  bool contains(Offset position) =>
      (Offset.zero & Size(width, image.height)).contains(position);

  Rect target(BodyRegion region) {
    final anchor = imagePosition(region.anchor);
    final middle = width / 2;
    final x = switch (region.zone) {
      BodyZone.neck => middle + _targetSize,
      BodyZone.rightArm || BodyZone.rightHand => anchor.dx.clamp(
        _targetRadius,
        middle - _targetSize,
      ),
      BodyZone.leftArm || BodyZone.leftHand => anchor.dx.clamp(
        middle + _targetSize,
        width - _targetRadius,
      ),
      BodyZone.rightLeg || BodyZone.rightFoot => anchor.dx.clamp(
        _targetRadius,
        middle - _targetRadius,
      ),
      BodyZone.leftLeg || BodyZone.leftFoot => anchor.dx.clamp(
        middle + _targetRadius,
        width - _targetRadius,
      ),
      _ => middle,
    };
    return Rect.fromCenter(
      center: Offset(
        x,
        anchor.dy.clamp(_targetRadius, image.height - _targetRadius),
      ),
      width: _targetSize,
      height: _targetSize,
    );
  }

  BodyZone? zoneAt(Offset position) {
    // A touch on the raster belongs to the anatomy before any larger target.
    final local = position - image.topLeft;
    final native = Offset(
      local.dx * bodyGeometrySize.width / image.width,
      local.dy * bodyGeometrySize.height / image.height,
    );
    if (bodyOutline.contains(native)) {
      for (final region in bodyRegions) {
        if (region.path.contains(native)) return region.zone;
      }
    }
    for (final region in bodyRegions) {
      if (target(region).contains(position)) return region.zone;
    }
    return null;
  }
}

Offset _scaleToImage(Offset point, Size image) => Offset(
  point.dx * image.width / bodyGeometrySize.width,
  point.dy * image.height / bodyGeometrySize.height,
);

class BodyFigure extends StatefulWidget {
  const BodyFigure({
    super.key,
    required this.zones,
    required this.selected,
    required this.onSelect,
  });

  final Map<BodyZone, ZoneState> zones;
  final BodyZone? selected;
  final void Function(BodyZone zone, {Offset? location}) onSelect;

  @override
  State<BodyFigure> createState() => _BodyFigureState();
}

class _BodyFigureState extends State<BodyFigure> {
  BodyZone? _focused;
  BodyZone? _pressedZone;

  void _showFocus(BodyZone zone, bool show) {
    if (show || _focused == zone) {
      setState(() => _focused = show ? zone : null);
    }
  }

  void _releaseTap(_FigureLayout layout, TapUpDetails details) {
    final zone = _pressedZone;
    _cancelTap();
    if (zone != null && layout.contains(details.localPosition)) {
      widget.onSelect(zone, location: details.globalPosition);
    }
  }

  void _cancelTap() => _pressedZone = null;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(144.0, 256.0);
        final layout = _FigureLayout(width);
        return Center(
          child: SizedBox(
            key: const ValueKey('body-figure-targets'),
            width: width,
            height: layout.image.height,
            child: GestureDetector(
              excludeFromSemantics: true,
              behavior: HitTestBehavior.opaque,
              onTapDown: (tap) =>
                  _pressedZone = layout.zoneAt(tap.localPosition),
              onTapUp: (tap) => _releaseTap(layout, tap),
              onTapCancel: _cancelTap,
              child: Stack(
                children: [
                  Positioned.fromRect(
                    rect: layout.image,
                    child: _FigureImage(
                      zones: widget.zones,
                      selected: widget.selected,
                      focused: _focused,
                    ),
                  ),
                  ..._sideLabels(l10n),
                  for (final region in bodyRegions)
                    ..._zone(region, layout, l10n),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _zone(
    BodyRegion region,
    _FigureLayout layout,
    AppLocalizations l10n,
  ) {
    final zone = region.zone;
    final status = BodyStatus.from(widget.zones[zone]?.status);
    final selected = widget.selected == zone;
    final focused = _focused == zone;
    return [
      if (status.evaluated || focused || selected)
        Positioned.fromRect(
          key: ValueKey(('mark', zone)),
          rect: Rect.fromCenter(
            center: layout.imagePosition(region.anchor),
            width: 24,
            height: 24,
          ),
          child: IgnorePointer(
            child: _ZoneMark(
              status: status,
              selected: selected,
              focused: focused,
            ),
          ),
        ),
      Positioned.fromRect(
        key: ValueKey(zone),
        rect: layout.target(region),
        child: _ZoneTarget(
          key: ValueKey('figure-${zone.id(l10n)}'),
          label: '${zone.label(l10n)}, ${status.label(l10n)}',
          selected: selected,
          onFocusHighlight: (show) => _showFocus(zone, show),
          onSelect: () => widget.onSelect(zone),
        ),
      ),
    ];
  }
}

List<Widget> _sideLabels(AppLocalizations l10n) => [
  Positioned(
    top: PulsysSpacing.s1,
    left: PulsysSpacing.s2,
    child: Text(
      l10n.navBodyRightMarker,
      semanticsLabel: l10n.navBodyRightLabel,
      style: PulsysTypography.caption,
    ),
  ),
  Positioned(
    top: PulsysSpacing.s1,
    right: PulsysSpacing.s2,
    child: Text(
      l10n.navBodyLeftMarker,
      semanticsLabel: l10n.navBodyLeftLabel,
      style: PulsysTypography.caption,
    ),
  ),
];

class _FigureImage extends StatelessWidget {
  const _FigureImage({
    required this.zones,
    required this.selected,
    required this.focused,
  });

  final Map<BodyZone, ZoneState> zones;
  final BodyZone? selected;
  final BodyZone? focused;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const Image(
        key: ValueKey('body-canvas'),
        image: _image,
        excludeFromSemantics: true,
        filterQuality: FilterQuality.medium,
      ),
      for (final region in bodyRegions)
        if (_ink(region.zone) case final ink?)
          IgnorePointer(
            child: ClipPath(
              clipper: _RegionClipper(region),
              child: Image(
                image: _image,
                color: ink,
                colorBlendMode: BlendMode.srcIn,
                excludeFromSemantics: true,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
    ],
  );

  Color? _ink(BodyZone zone) {
    final status = BodyStatus.from(zones[zone]?.status);
    final active = zone == selected || zone == focused;
    if (!status.evaluated) {
      return active ? PulsysColors.focus.withValues(alpha: .22) : null;
    }
    return status.colors.foreground.withValues(
      alpha: active ? .44 : (status == BodyStatus.alarm ? .36 : .24),
    );
  }
}

class _RegionClipper extends CustomClipper<Path> {
  const _RegionClipper(this.region);

  final BodyRegion region;

  @override
  Path getClip(Size size) => Path()
    ..addPolygon([
      for (final point in region.vertices) _scaleToImage(point, size),
    ], true);

  @override
  bool shouldReclip(_RegionClipper oldClipper) => oldClipper.region != region;
}

class _ZoneMark extends StatelessWidget {
  const _ZoneMark({
    required this.status,
    required this.selected,
    required this.focused,
  });

  final BodyStatus status;
  final bool selected;
  final bool focused;

  @override
  Widget build(BuildContext context) => Center(
    child: ExcludeSemantics(
      child: Container(
        width: focused || selected ? 24 : 20,
        height: focused || selected ? 24 : 20,
        decoration: BoxDecoration(
          color: status.evaluated
              ? status.colors.background
              : PulsysColors.surface,
          shape: BoxShape.circle,
          border: focused || selected
              ? Border.all(
                  color: PulsysColors.focus,
                  width: PulsysBorders.focus,
                )
              : null,
        ),
        child: Icon(
          status.evaluated ? status.icon : Icons.circle,
          size: status.evaluated ? 15 : 5,
          color: status.evaluated
              ? status.colors.foreground
              : PulsysColors.focus,
        ),
      ),
    ),
  );
}

class _ZoneTarget extends StatefulWidget {
  const _ZoneTarget({
    super.key,
    required this.label,
    required this.selected,
    required this.onFocusHighlight,
    required this.onSelect,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onFocusHighlight;
  final VoidCallback onSelect;

  @override
  State<_ZoneTarget> createState() => _ZoneTargetState();
}

class _ZoneTargetState extends State<_ZoneTarget> {
  bool _hasFocus = false;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    focusable: true,
    focused: _hasFocus,
    selected: widget.selected,
    label: widget.label,
    onTap: widget.onSelect,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      child: ExcludeSemantics(
        child: FocusableActionDetector(
          onShowFocusHighlight: widget.onFocusHighlight,
          onFocusChange: (focused) => setState(() => _hasFocus = focused),
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => widget.onSelect(),
            ),
          },
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );
}
