import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../design/tokens/typography.dart';
import '../features/assistant/recommendations_screen.dart';
import '../features/crew/crew_screen.dart';
import '../features/crew/profile_screen.dart';
import '../features/events/event_screen.dart';
import '../features/history/history_screen.dart';
import '../features/history/record_history_screen.dart';
import '../features/records/record_screen.dart';
import '../features/overview/overview_controller.dart';
import '../features/overview/overview_screen.dart';
import '../features/overview/status_summary.dart';
import '../features/overview/vital_card.dart';
import '../l10n/generated/app_localizations.dart';
import '../platform/pulsys_api.dart';

enum AppPage { history, today, recommendations }

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.api,
    required this.openPulse,
    this.clock,
  });

  final PulsysApi api;
  final Future<void> Function(BuildContext context) openPulse;
  final DateTime Function()? clock;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final PageController _pages = PageController(initialPage: 1);
  late OverviewController _controller;
  AppPage _page = AppPage.today;
  int _revision = 0;
  ImportTarget? _crewSelection;

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  void _loadSession() {
    _crewSelection = null;
    _controller = OverviewController(api: widget.api, clock: widget.clock);
    unawaited(_controller.load());
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.api, oldWidget.api)) {
      _controller.dispose();
      _revision++;
      _loadSession();
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _selectPage(AppPage page) {
    FocusManager.instance.primaryFocus?.unfocus();
    _pages.jumpToPage(page.index);
    setState(() => _page = page);
  }

  void _record(Indicator indicator, {BodyZone? zone}) {
    if (indicator == Indicator.heartRate) {
      unawaited(_afterVisit(widget.openPulse(context)));
      return;
    }
    _open(
      '/record/${indicator.name}',
      RecordScreen(api: widget.api, indicator: indicator, initialZone: zone),
    );
  }

  void _history(Indicator indicator) => _open(
    '/history/${indicator.name}',
    RecordHistoryScreen(
      api: widget.api,
      indicator: indicator,
      clock: widget.clock,
    ),
  );

  void _event(EventKind kind) =>
      _open('/events/${kind.name}', EventScreen(api: widget.api, kind: kind));

  void _profile() => _open(
    '/profile',
    ProfileScreen(api: widget.api, onOpenCrew: _crew),
    mayLoadScenario: true,
  );

  Future<void> _crew() => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/crew'),
      builder: (_) => CrewScreen(
        api: widget.api,
        initialSelection: _crewSelection,
        onSelected: (target) => _crewSelection = target,
      ),
    ),
  );

  void _open(String route, Widget page, {bool mayLoadScenario = false}) {
    final visit = Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: route),
        builder: (_) => page,
      ),
    );
    unawaited(_afterVisit(visit, mayLoadScenario: mayLoadScenario));
  }

  Future<void> _afterVisit(
    Future<void> visit, {
    bool mayLoadScenario = false,
  }) async {
    final session = _controller;
    await visit;
    if (!mounted || !identical(session, _controller)) return;
    setState(() => _revision++);
    await session.load(
      discardPrevious:
          mayLoadScenario ||
          session.snapshot?.isDemo == true ||
          session.latestPulse?.isDemo == true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope<void>(
      canPop: _page == AppPage.today,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _selectPage(AppPage.today);
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: <Widget>[
              _appHeader(l10n),
              Expanded(child: _pageArea(l10n)),
              _pageIndicators(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _appHeader(AppLocalizations l10n) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: <Widget>[
      Expanded(
        child: TextButton(
          key: const ValueKey<String>('nav-home'),
          onPressed: () => _selectPage(AppPage.today),
          child: Text(l10n.wordmark, style: PulsysTypography.wordmark),
        ),
      ),
      Expanded(
        child: OutlinedButton(
          key: const ValueKey<String>('nav-crew'),
          onPressed: _profile,
          child: Text(l10n.pulseLocalProfile),
        ),
      ),
      Expanded(
        child: TextButton(
          key: const ValueKey<String>('nav-help'),
          onPressed: () => _event(EventKind.needHelp),
          child: Text(l10n.navNeedHelp),
        ),
      ),
    ],
  );

  Widget _pageArea(AppLocalizations l10n) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => Column(
      children: <Widget>[
        if (_controller.loading) Text(l10n.navLoadingStatus),
        if (_controller.statusFailed || _controller.historyFailed)
          OutlinedButton(
            onPressed: () => unawaited(_controller.load()),
            child: Text(l10n.navRetryStatus),
          ),
        Expanded(
          child: PageView(
            key: const ValueKey<String>('app-pages'),
            controller: _pages,
            onPageChanged: (index) =>
                setState(() => _page = AppPage.values[index]),
            children: <Widget>[
              _historyPage(l10n),
              OverviewScreen(
                controller: _controller,
                onRecord: _record,
                onSymptom: (zone) => _record(Indicator.symptom, zone: zone),
                onFeeling: () => _event(EventKind.feelingReport),
                onViewAlerts: () => _selectPage(AppPage.recommendations),
              ),
              RecommendationsScreen(
                controller: _controller,
                onNeedHelp: () => _event(EventKind.needHelp),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _historyPage(AppLocalizations l10n) {
    final snapshot = _controller.snapshot;
    return HistoryScreen(
      api: widget.api,
      clock: widget.clock,
      refreshToken: _revision,
      onOpenDemo: _profile,
      beforeTrend: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (snapshot?.pulse.persistent ?? false)
            PersistentPulseAlert(controller: _controller),
          if (snapshot != null)
            ProfileSummary(
              snapshot: snapshot,
              notice: overviewResultNotice(
                l10n,
                _controller.status,
                l10n.navEvaluation,
                previousAtUtc: snapshot.evaluatedAtUtc,
              ),
            ),
        ],
      ),
      afterTrend: IndicatorList(
        controller: _controller,
        onOpenPulse: () => _record(Indicator.heartRate),
        onOpenHistory: _history,
      ),
    );
  }

  Widget _pageIndicators() => Row(
    key: const ValueKey<String>('page-indicators'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      for (final page in AppPage.values)
        Expanded(
          child: _PageButton(
            page: page,
            selected: _page == page,
            onSelect: () => _selectPage(page),
          ),
        ),
    ],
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
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.center,
            style: selected ? PulsysTypography.bodyStrong : null,
          ),
        ),
      ),
    );
  }
}
