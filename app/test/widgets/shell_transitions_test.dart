import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/app.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../support/demo_overview.dart';
import '../support/golden_fonts.dart';
import '../support/overview_fixture.dart';

Finder _key(String name) => find.byKey(ValueKey(name));
Finder _tab(String name) => _key('nav-$name');
Finder get _today => find.byKey(const PageStorageKey<String>('today-scroll'));
Finder _range(String period) => find.widgetWithText(ChoiceChip, period);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadGoldenFonts);

  testWidgets(
    'page controls reverse in flight without moving the dock or exiting on Back',
    (tester) async {
      await _mount(tester);
      final dock = _dock(tester);
      await tester.tap(_tab('history'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final slide = tester.getTopLeft(_today).dx;
      expect(slide, inExclusiveRange(0, 360));
      expect(_dock(tester), dock);

      await tester.tap(_tab('recommendations'));
      await tester.pump();
      expect(tester.getTopLeft(_today).dx, closeTo(slide, .1));
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.getTopLeft(_today).dx, lessThan(slide));
      expect(_dock(tester), dock);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(_today).dx, closeTo(0, .01));
      expect(tester.getSemantics(_tab('today')), isSemantics(isSelected: true));
      expect(_dock(tester), dock);
    },
  );

  testWidgets(
    'keyboard focus stays on the destination and returns from a sheet and a zone',
    (tester) async {
      await _mount(tester);
      for (final page in ['history', 'recommendations', 'today']) {
        final focus = await _activate(tester, _tab(page));
        expect(focus.hasPrimaryFocus, isTrue, reason: page);
        expect(tester.getSemantics(_tab(page)), isSemantics(isSelected: true));
      }
      final manual = await _activate(tester, _key('overview-type'));
      expect(find.text('Choose a reading'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(manual.hasPrimaryFocus, isTrue);
      await tester.tap(find.text('All zones'));
      await tester.pumpAndSettle();
      final head = await _activate(tester, _key('list-head'));
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(head.hasPrimaryFocus, isTrue);
    },
  );

  testWidgets('period buttons keep their hit areas throughout selection', (
    tester,
  ) async {
    await _mount(tester);
    await _tap(tester, _tab('history'));
    List<Rect> bounds() => [
      for (final period in ['6 h', '24 h', '7 days'])
        tester.getRect(_range(period)),
    ];
    final before = bounds();
    await tester.tap(_range('6 h'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(bounds(), before);
    await tester.pumpAndSettle();
    expect(bounds(), before);
  });

  testWidgets(
    'switching pages retains the selected range and the visible history rows',
    (tester) async {
      await _mount(tester);
      await _tap(tester, _tab('history'));
      await _tap(tester, _range('6 h'));
      await tester.drag(find.text('Pulse trend'), const Offset(0, -270));
      await tester.pumpAndSettle();
      final chart = _key('history-trend-plot');
      final top = tester.getTopLeft(chart).dy;
      await _tap(tester, _tab('today'));
      await _tap(tester, _tab('history'));
      expect(tester.widget<ChoiceChip>(_range('6 h')).selected, isTrue);
      expect(tester.getTopLeft(chart).dy, closeTo(top, .01));
      await _tap(tester, _tab('today'));
      await tester.tap(find.text('All zones'));
      await tester.pumpAndSettle();
      await _tap(tester, _tab('recommendations'));
      await _tap(tester, _tab('today'));
      expect(_key('list-head'), findsOneWidget);
    },
  );

  testWidgets('rapid taps and an interrupted swipe end on the last tab', (
    tester,
  ) async {
    await _mount(tester);
    final dock = _dock(tester);
    for (final page in ['history', 'history', 'today', 'today']) {
      await tester.tap(_tab(page));
    }
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(_today).dx, closeTo(0, .01));
    expect(tester.getSemantics(_tab('today')), isSemantics(isSelected: true));
    await tester.tap(_tab('recommendations'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 115));
    final x = tester.getTopLeft(_today).dx;
    expect(x, inExclusiveRange(-360, 0));
    final drag = await tester.startGesture(const Offset(80, 380));
    await drag.moveBy(const Offset(30, 0));
    await tester.pump();
    await drag.moveBy(const Offset(150, 0));
    await tester.pump(const Duration(milliseconds: 64));
    expect(tester.getTopLeft(_today).dx, greaterThan(x));
    await drag.up();
    await tester.tap(_tab('history'));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(_tab('history')), isSemantics(isSelected: true));
    expect(find.text('Pulse trend').hitTestable(), findsOneWidget);
    expect(_dock(tester), dock);
  });

  testWidgets(
    'the alerts shortcut reveals and focuses its section while the dock keeps position',
    (tester) async {
      await _mount(
        tester,
        alert: alertEvaluation(
          const EventCause(EventKind.needHelp),
          'demo-request',
        ),
      );
      final alerts = find.text('Active event alerts');
      final link = _key('overview-alerts');
      expect(find.text('View event alerts (1)'), findsOneWidget);
      await _tap(tester, _tab('recommendations'));
      final incomplete = find.text('Incomplete measurement evaluations');
      await tester.ensureVisible(incomplete);
      await tester.pumpAndSettle();
      await _tap(tester, incomplete);
      for (final keyboard in [false, true]) {
        await tester.drag(
          find.byKey(const PageStorageKey<String>('recommendations-scroll')),
          const Offset(0, -1800),
        );
        await tester.pumpAndSettle();
        final offset = tester.getTopLeft(alerts);
        expect(alerts.hitTestable(), findsNothing);
        await _tap(tester, _tab('today'));
        await _tap(tester, _tab('recommendations'));
        expect(tester.getTopLeft(alerts), offset);
        await _tap(tester, _tab('today'));
        if (keyboard) {
          await _activate(tester, link);
        } else {
          await _tap(tester, link);
        }
        expect(alerts.hitTestable(), findsOneWidget);
        if (keyboard) {
          expect(Focus.of(tester.element(alerts)).hasPrimaryFocus, isTrue);
        }
      }
    },
  );

  testWidgets('reduced motion switches pages without intermediate content', (
    tester,
  ) async {
    await _mount(tester, reduced: true);
    await tester.tap(_tab('history'));
    await tester.pump();
    expect(
      tester
          .getTopLeft(
            find.byKey(const PageStorageKey<String>('history-scroll')),
          )
          .dx,
      0,
    );
    expect(tester.getSemantics(_tab('history')), isSemantics(isSelected: true));
  });
}

List<Rect> _dock(WidgetTester tester) => [
  for (final page in ['history', 'today', 'recommendations'])
    tester.getRect(_tab(page)),
];

Future<void> _mount(
  WidgetTester tester, {
  bool reduced = false,
  HealthEvaluation? alert,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData.fromView(tester.view)
          .copyWith(disableAnimations: reduced),
      child: PulsysApp(
        api: demoOverviewApi(alert: alert),
        clock: overviewClock,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<FocusNode> _activate(WidgetTester tester, Finder button) async {
  final label = find.descendant(of: button, matching: find.byType(Text)).first;
  final focus = Focus.of(tester.element(label));
  focus.requestFocus();
  await tester.pumpAndSettle();
  expect(focus.hasPrimaryFocus, isTrue);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
  return focus;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}
