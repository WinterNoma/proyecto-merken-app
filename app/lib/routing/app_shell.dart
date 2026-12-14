import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../design/ambient_field.dart';
import '../design/frame.dart';
import '../design/tokens/spacing.dart';
import '../features/assistant/recommendations_screen.dart';
import '../features/crew/crew_screen.dart';
import '../features/crew/profile_screen.dart';
import '../features/events/event_screen.dart';
import '../features/history/history_screen.dart';
import '../features/history/history_visit.dart';
import '../features/history/record_history_screen.dart';
import '../features/records/record_screen.dart';
import '../features/overview/overview_controller.dart';
import '../features/overview/overview_screen.dart';
import '../features/overview/status_summary.dart';
import '../features/overview/vital_card.dart';
import '../l10n/generated/app_localizations.dart';
import '../platform/pulsys_api.dart';

import 'shell_controls.dart';

export 'shell_controls.dart' show AppPage;

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.api,
    required this.openPulse,
    this.clock,
  });

  final PulsysApi api;
  final Future<void> Function(
    BuildContext context,
    VoidCallback onHistoryChange,
  )
  openPulse;
  final DateTime Function()? clock;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final AmbientMotion _motion = AmbientMotion();
  final FocusNode _alertFocus = FocusNode(skipTraversal: true);
  final PageController _pages = PageController(initialPage: 1);
  late OverviewController _controller;
  AppPage _page = AppPage.today;
  AppPage? _destination;
  bool _moving = false;
  int _revision = 0;
  int _recheck = 0;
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
    _alertFocus.dispose();
    _pages.dispose();
    _motion.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _selectPage(AppPage page) => unawaited(_moveTo(page));

  Future<void> _moveTo(AppPage page) async {
    if (!_pages.hasClients || _destination == page) return;
    if (!_moving && _page == page) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page.index);
      setState(() {
        _page = page;
        _destination = null;
        _moving = false;
      });
      return;
    }
    setState(() => _destination = page);
    await _pages.animateToPage(
      page.index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeInOutCubic,
    );
  }

  Future<void> _viewAlerts() async {
    final session = _controller;
    await _moveTo(AppPage.recommendations);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        !identical(session, _controller) ||
        _moving ||
        _page != AppPage.recommendations ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final anchor = _alertFocus.context;
    if (anchor == null || !anchor.mounted) return;
    final target = anchor.findRenderObject();
    if (target == null || !target.attached) return;
    _alertFocus.requestFocus();
    final scroll = Scrollable.of(anchor, axis: Axis.vertical);
    await scroll.position.ensureVisible(
      target,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : PulsysMotion.normal,
      curve: PulsysMotion.ease,
    );
  }

  bool _trackPages(ScrollNotification event) {
    if (event.depth != 0 || event.metrics.axis != Axis.horizontal) return false;
    if (event is ScrollStartNotification) {
      setState(() => _moving = true);
    } else if (event is ScrollUpdateNotification &&
        event.dragDetails != null &&
        _destination != null) {
      setState(() => _destination = null);
    } else if (event is ScrollEndNotification) {
      setState(() {
        _moving = false;
        _destination = null;
      });
    }
    return false;
  }

  void _record(Indicator indicator, {BodyZone? zone}) {
    if (indicator == Indicator.heartRate) {
      unawaited(_observeVisit((notify) => widget.openPulse(context, notify)));
      return;
    }
    unawaited(
      _observeVisit(
        (notify) => _push(
          '/record/${indicator.name}',
          RecordScreen(
            api: widget.api,
            indicator: indicator,
            initialZone: zone,
            onHistoryChange: notify,
          ),
        ),
      ),
    );
  }

  Future<void> _history(Indicator indicator) => _observeVisit(
    (notify) => _push(
      '/history/${indicator.name}',
      RecordHistoryScreen(
        api: widget.api,
        indicator: indicator,
        clock: widget.clock,
        onHistoryChange: notify,
      ),
    ),
  );

  Future<void> _event(EventKind kind) => _observeVisit(
    (notify) => _push(
      '/events/${kind.name}',
      EventScreen(api: widget.api, kind: kind, onHistoryChange: notify),
    ),
  );

  Future<void> _profile() async {
    final session = _controller;
    await _push('/profile', ProfileScreen(api: widget.api, onOpenCrew: _crew));
    await _refresh(session, mayLoadScenario: true);
  }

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

  Future<void> _push(String route, Widget page) => Navigator.of(context)
      .push<void>(
        MaterialPageRoute<void>(
          settings: RouteSettings(name: route),
          builder: (_) => page,
        ),
      );

  Future<void> _observeVisit(
    Future<void> Function(VoidCallback onHistoryChange) visit,
  ) {
    final session = _controller;
    return observeHistoryVisit(
      open: visit,
      refresh: (change) => _refresh(session, change: change),
    );
  }

  Future<void> _refresh(
    OverviewController session, {
    bool mayLoadScenario = false,
    HistoryChange change = HistoryChange.possible,
  }) async {
    if (!mounted || !identical(session, _controller)) return;
    final historyChanged = change == HistoryChange.possible;
    setState(() {
      if (historyChanged) {
        _revision++;
      } else {
        _recheck++;
      }
    });
    await session.load(
      afterWrite: historyChanged,
      discardPrevious:
          mayLoadScenario ||
          historyChanged &&
              (session.snapshot?.isDemo == true ||
                  session.latestPulse?.isDemo == true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope<void>(
      canPop: !_moving && _destination == null && _page == AppPage.today,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _selectPage(AppPage.today);
        }
      },
      child: PulsysFrame(
        ambient:
            const bool.fromEnvironment('PULSYS_AMBIENT', defaultValue: true)
            ? AmbientField(
                motion: _motion,
                visible: !_moving && _page == AppPage.today,
              )
            : null,
        body: SafeArea(
          child: Column(
            children: <Widget>[
              _appHeader(),
              Expanded(child: _pageArea(l10n)),
              PageIndicators(
                page: _destination ?? _page,
                onSelect: _selectPage,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _appHeader() => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => AppHeader(
      onHome: () => _selectPage(AppPage.today),
      onProfile: _profile,
      onHelp: () => _event(EventKind.needHelp),
      isDemo:
          _controller.snapshot?.isDemo ??
          _controller.latestPulse?.isDemo ??
          false,
      displayName:
          _controller.snapshot?.overview?.profile.identity?.displayName,
    ),
  );

  List<Widget> _statusFeedback(AppLocalizations l10n) => [
    if (_controller.loading &&
        !_controller.replacing &&
        _controller.snapshot == null)
      Text(l10n.navLoadingStatus),
    if (_controller.statusFailed || _controller.historyFailed)
      OutlinedButton(
        onPressed: _controller.loading
            ? null
            : () => unawaited(_controller.load()),
        child: Text(l10n.navRetryStatus),
      ),
  ];

  Widget _pageArea(AppLocalizations l10n) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => Column(
      children: <Widget>[
        ..._statusFeedback(l10n),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _trackPages,
            child: PageView(
              key: const ValueKey<String>('app-pages'),
              controller: _pages,
              onPageChanged: (index) =>
                  setState(() => _page = AppPage.values[index]),
              children: <Widget>[
                _slot(AppPage.history, _historyPage(l10n)),
                _slot(
                  AppPage.today,
                  OverviewScreen(
                    motion: _motion,
                    controller: _controller,
                    onRecord: _record,
                    onSymptom: (zone) => _record(Indicator.symptom, zone: zone),
                    onFeeling: () => _event(EventKind.feelingReport),
                    onViewAlerts: _viewAlerts,
                  ),
                ),
                _slot(
                  AppPage.recommendations,
                  RecommendationsScreen(
                    controller: _controller,
                    alertFocus: _alertFocus,
                    onNeedHelp: () => _event(EventKind.needHelp),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _slot(AppPage page, Widget content) => AppPageSlot(
    active: _page == page,
    updating: _controller.replacing,
    child: content,
  );

  Widget _historyPage(AppLocalizations l10n) {
    final snapshot = _controller.snapshot;
    return HistoryScreen(
      api: widget.api,
      clock: widget.clock,
      refreshToken: _revision,
      recheckToken: _recheck,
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
}
