@Tags(<String>['golden'])
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/app.dart';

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
    await _capture(tester, 'today');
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
}

Future<void> _mount(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  debugDefaultTargetPlatformOverride = TargetPlatform.android;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData.fromView(tester.view)
          .copyWith(disableAnimations: true),
      child: RepaintBoundary(
        key: _boundary,
        child: PulsysApp(api: demoOverviewApi(), clock: overviewClock),
      ),
    ),
  );
  await tester.pumpAndSettle();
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

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await expectLater(
    find.byKey(_boundary),
    matchesGoldenFile('baselines/demo_${name}_360.png'),
  );
}
