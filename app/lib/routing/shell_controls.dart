import 'package:material_ui/material_ui.dart';

import '../design/surface.dart';
import '../design/tokens/colors.dart';
import '../design/tokens/spacing.dart';
import '../design/tokens/typography.dart';
import '../l10n/generated/app_localizations.dart';

enum AppPage { history, today, recommendations }

class AppPageSlot extends StatefulWidget {
  const AppPageSlot({
    super.key,
    required this.active,
    required this.updating,
    required this.child,
  });

  final bool active;
  final bool updating;
  final Widget child;

  @override
  State<AppPageSlot> createState() => _AppPageSlotState();
}

class _AppPageSlotState extends State<AppPageSlot>
    with AutomaticKeepAliveClientMixin<AppPageSlot> {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ExcludeFocus(
      excluding: !widget.active,
      child: ExcludeSemantics(
        excluding: !widget.active,
        child: TickerMode(
          enabled: widget.active,
          child: PulsysRefreshCover(
            updating: widget.updating,
            label: AppLocalizations.of(context).navLoadingStatus,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class AppHeader extends StatelessWidget {
  const AppHeader({
    super.key,
    required this.onHome,
    required this.onProfile,
    required this.onHelp,
    required this.displayName,
    required this.isDemo,
  });

  final VoidCallback onHome;
  final VoidCallback onProfile;
  final VoidCallback onHelp;
  final String? displayName;
  final bool isDemo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final logo = TextButton(
      key: const ValueKey('nav-home'),
      onPressed: onHome,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: PulsysSpacing.s1),
      ),
      child: Text(l10n.wordmark, style: PulsysTypography.wordmark),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final text = MediaQuery.textScalerOf(context).scale(14);
          final width = constraints.maxWidth * 14 / text;
          final compactProfileWidth = width < 324 ? 108.0 : 132.0;
          final profile = _profile(l10n, compact: width < 324);
          final help = _help(l10n, compact: width < 324);
          if (constraints.maxWidth <
              _minimumWidth(context, l10n, compact: width < 324)) {
            return Column(
              children: [
                Align(alignment: AlignmentDirectional.centerStart, child: logo),
                Row(
                  spacing: PulsysSpacing.s2,
                  children: [
                    Expanded(child: profile),
                    Expanded(child: help),
                  ],
                ),
              ],
            );
          }
          return Row(
            spacing: PulsysSpacing.s2,
            children: [
              logo,
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: SizedBox(width: compactProfileWidth, child: profile),
                ),
              ),
              help,
            ],
          );
        },
      ),
    );
  }

  double _minimumWidth(
    BuildContext context,
    AppLocalizations l10n, {
    required bool compact,
  }) {
    double measure(String text, TextStyle style) => TextPainter.computeWidth(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    const paddingAndGaps = 8 + 16 + 20 + 16;
    final icons = compact ? 23 : 65;
    return measure(l10n.wordmark, PulsysTypography.wordmark) +
        measure(l10n.overviewLocal, PulsysTypography.smallLabel) +
        measure(l10n.navNeedHelp, PulsysTypography.smallLabel) +
        paddingAndGaps +
        icons;
  }

  Widget _profile(AppLocalizations l10n, {required bool compact}) {
    final name = displayName?.trim();
    final title = isDemo
        ? l10n.pulseDemoTag
        : !compact && name != null && name.isNotEmpty && name.length <= 14
        ? name
        : l10n.overviewLocal;
    return Semantics(
      button: true,
      label: [
        l10n.pulseLocalProfile,
        if (isDemo) l10n.pulseDemoTag,
        if (name != null && name.isNotEmpty) name,
      ].join(', '),
      onTap: onProfile,
      excludeSemantics: true,
      child: PulsysSurface(
        key: const ValueKey('nav-crew'),
        onTap: onProfile,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        radius: PulsysRadii.pill,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: PulsysSpacing.s1,
          children: [
            const Icon(Icons.person_outline, size: 19),
            Flexible(child: Text(title, style: PulsysTypography.smallLabel)),
            if (!compact) const Icon(Icons.keyboard_arrow_down, size: 17),
          ],
        ),
      ),
    );
  }

  Widget _help(AppLocalizations l10n, {required bool compact}) =>
      OutlinedButton(
        key: const ValueKey('nav-help'),
        onPressed: onHelp,
        style:
            OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              foregroundColor: PulsysColors.emergency,
              backgroundColor: PulsysColors.glassShade,
              shape: const StadiumBorder(),
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? const BorderSide(
                        color: PulsysColors.focus,
                        width: PulsysBorders.focus,
                      )
                    : const BorderSide(color: PulsysColors.emergency),
              ),
            ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: PulsysSpacing.s1,
          children: [
            if (!compact)
              const Icon(Icons.report_gmailerrorred_outlined, size: 17),
            Flexible(
              child: Text(
                l10n.navNeedHelp,
                textAlign: TextAlign.center,
                style: PulsysTypography.smallLabel.copyWith(
                  color: PulsysColors.emergency,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
}

class PageIndicators extends StatelessWidget {
  const PageIndicators({super.key, required this.page, required this.onSelect});

  final AppPage page;
  final ValueChanged<AppPage> onSelect;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey('page-indicators'),
    decoration: const BoxDecoration(
      color: Color(0x99111519),
      border: Border(top: BorderSide(color: PulsysColors.divider)),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final text = MediaQuery.textScalerOf(context).scale(12);
        final vertical = constraints.maxWidth / text < 25;
        if (vertical) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: _button(AppPage.history)),
                  Expanded(child: _button(AppPage.today)),
                ],
              ),
              SizedBox(
                width: double.infinity,
                child: _button(AppPage.recommendations),
              ),
            ],
          );
        }
        return Row(
          children: [
            for (final item in AppPage.values)
              Expanded(
                flex: item == AppPage.today ? 2 : 3,
                child: _button(item),
              ),
          ],
        );
      },
    ),
  );

  Widget _button(AppPage item) => _PageButton(
    page: item,
    selected: page == item,
    onSelect: () => onSelect(item),
  );
}

class _PageButton extends StatelessWidget {
  const _PageButton({
    required this.page,
    required this.selected,
    required this.onSelect,
  });

  final AppPage page;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final label = switch (page) {
      AppPage.history => l10n.navHistory,
      AppPage.today => l10n.navToday,
      AppPage.recommendations => l10n.navRecommendations,
    };
    return Semantics(
      key: ValueKey<String>('nav-${page.name}'),
      container: true,
      button: true,
      selected: selected,
      label: label,
      onTap: onSelect,
      excludeSemantics: true,
      child: TextButton(
        onPressed: onSelect,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : PulsysMotion.normal,
              curve: PulsysMotion.ease,
              width: selected ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: selected ? PulsysColors.silver : Colors.transparent,
                border: Border.all(
                  color: selected ? PulsysColors.silver : PulsysColors.neutral,
                ),
                borderRadius: BorderRadius.circular(PulsysRadii.sm),
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: PulsysTypography.smallLabel.copyWith(
                fontWeight: FontWeight.w500,
                color: selected ? PulsysColors.text : PulsysColors.neutral,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
