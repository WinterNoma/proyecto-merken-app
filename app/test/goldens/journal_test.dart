@Tags(<String>['golden'])
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/app.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../support/demo_overview.dart';
import '../support/golden_fonts.dart';
import '../support/overview_fixture.dart';

const _boundary = ValueKey<String>('journal-golden');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadGoldenFonts);

  testWidgets('DEMO readings, detail and local actions at 360 dp', (
    tester,
  ) async {
    await _mount(tester, const Size(360, 800));
    expectBodyPainted(tester);
    expect(find.text('This is guidance, not a diagnosis.'), findsOneWidget);
    expect(
      find.text('Simulated records. Not uploaded to ground.'),
      findsOneWidget,
    );
    await _capture(tester, 'today');
    await _open(tester, 'overview-type');
    await _capture(tester, 'manual_choices');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _open(tester, 'overview-pressure-card');
    await _capture(tester, 'pressure');
    await _back(tester);
    await _open(tester, 'nav-help');
    await _capture(tester, 'help');
    await _back(tester);
    await _open(tester, 'nav-crew');
    await _capture(tester, 'profile');
    await _back(tester);
    await _open(tester, 'nav-recommendations');
    await _capture(tester, 'recommendations');
    await _open(tester, 'nav-history');
    await _open(tester, 'history-pressure-card');
    await _capture(tester, 'pressure_history');
  });
  for (final size in const [
    Size(320, 568),
    Size(360, 800),
    Size(411, 891),
    Size(430, 932),
  ]) {
    testWidgets(
      'Alarm, long measurement and units are reachable at $size and 2x',
      (tester) async {
        final api = demoOverviewApi(
          pressure: const BloodPressureValue(
            systolicMmHg: 123.125,
            diastolicMmHg: 79.875,
          ),
          alert: alertEvaluation(
            const EventCause(EventKind.needHelp),
            'demo-request',
          ),
        );
        await _mount(tester, size, scale: 2, systemInsets: true, api: api);
        expect(find.text('Alarm'), findsOneWidget);
        await _reveal(tester, 'overview-alerts');
        expect(
          find.byKey(const ValueKey('nav-help')).hitTestable(),
          findsOneWidget,
        );
        final pressure = await _reveal(tester, 'overview-pressure-card');
        expect(
          tester.getSemantics(pressure).getSemanticsData().label,
          contains('123.125/79.875 mmHg'),
        );
        if (size.width == 411) {
          await _capture(tester, 'pressure_zoom', size: '411');
        }
        await _reveal(tester, 'overview-type');
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(320, 568), 2.0),
    (Size(360, 800), 1.0),
    (Size(411, 891), 1.0),
    (Size(430, 932), 1.0),
  ]) {
    testWidgets('Today fits safe areas at $size, ${scale}x', (tester) async {
      await _mount(tester, size, scale: scale, systemInsets: true);
      expectBodyPainted(tester);
      if (size.width >= 360) {
        _expectDashboardVisible(tester);
        if (size.width == 360) {
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
      } else {
        expect(
          tester
              .getTopLeft(find.byKey(const ValueKey('overview-pulse-card')))
              .dy,
          greaterThan(
            tester.getBottomLeft(find.byKey(const ValueKey('body-canvas'))).dy,
          ),
        );
      }
      await _capture(
        tester,
        'today_safe',
        size: '${size.width.toInt()}_${scale.toInt()}x',
      );
      if (size.width == 320) {
        await _open(tester, 'overview-type');
        await _open(tester, 'overview-symptom');
        expect(find.text('Record Symptom'), findsOneWidget);
      }
    });
  }
}

void _expectDashboardVisible(WidgetTester tester) {
  final region = tester.getRect(find.byKey(const ValueKey('app-pages')));
  for (final key in [
    'body-stage',
    'overview-context',
    'overview-assistant',
    'overview-type',
    'overview-feeling',
    'mic-preview',
  ]) {
    final target = tester.getRect(find.byKey(ValueKey(key)));
    expect(target.top, greaterThanOrEqualTo(region.top - .01), reason: key);
    expect(target.bottom, lessThanOrEqualTo(region.bottom + .01), reason: key);
  }
  final disclosure = find.text('This is guidance, not a diagnosis.');
  expect(
    tester.getBottomLeft(disclosure).dy,
    lessThanOrEqualTo(region.bottom - 3.99),
  );
  expect(find.text('All zones').hitTestable(), findsOneWidget);
  expect(find.byKey(const ValueKey('nav-help')).hitTestable(), findsOneWidget);
}

Future<void> _mount(
  WidgetTester tester,
  Size size, {
  double scale = 1,
  bool systemInsets = false,
  PulsysApi? api,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  debugDefaultTargetPlatformOverride = TargetPlatform.android;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  await warmBodyAsset(tester);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData.fromView(tester.view).copyWith(
        disableAnimations: true,
        textScaler: TextScaler.linear(scale),
        padding: systemInsets
            ? const EdgeInsets.only(top: 24, bottom: 48)
            : EdgeInsets.zero,
      ),
      child: RepaintBoundary(
        key: _boundary,
        child: PulsysApp(api: api ?? demoOverviewApi(), clock: overviewClock),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<Finder> _reveal(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  final area = tester.getRect(find.byKey(const ValueKey('app-pages')));
  final bounds = tester.getRect(target);
  expect(bounds.top, greaterThanOrEqualTo(area.top - .01), reason: key);
  expect(bounds.bottom, lessThanOrEqualTo(area.bottom + .01), reason: key);
  return target;
}

Future<void> _open(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.pageBack();
  await tester.pumpAndSettle();
}

Future<void> _capture(
  WidgetTester tester,
  String name, {
  String size = '360',
}) async {
  expect(tester.takeException(), isNull);
  await expectLater(
    find.byKey(_boundary),
    matchesGoldenFile('baselines/demo_${name}_$size.png'),
  );
}
