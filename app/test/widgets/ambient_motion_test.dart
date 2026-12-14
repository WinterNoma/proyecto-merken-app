import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/app.dart';
import 'package:pulsys/design/ambient_field.dart';

import '../support/demo_overview.dart';
import '../support/golden_fonts.dart';
import '../support/overview_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadGoldenFonts);
  for (final reduced in [false, true]) {
    testWidgets(
      'Mic preview stays in place and records nothing, reduced motion $reduced',
      (tester) async {
        final api = demoOverviewApi();
        _phone(tester);
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(disableAnimations: reduced),
            child: PulsysApp(api: api, clock: overviewClock),
          ),
        );
        await tester.pumpAndSettle();

        final target = find.byKey(const ValueKey('mic-preview'));
        final manual = find.byKey(const ValueKey('overview-type'));
        final disc = find.byIcon(Icons.mic_none_rounded);
        final before = tester.getRect(target);
        final discBefore = tester.getCenter(disc);
        final manualBefore = tester.getRect(manual);
        final motion = tester
            .widget<AmbientField>(find.byType(AmbientField))
            .motion;
        var frames = 0;
        motion.addListener(() => frames++);
        await tester.pump(const Duration(milliseconds: 670));
        final restingFrames = frames;

        expect(find.text('Voice unavailable'), findsOneWidget);
        final hold = await tester.startGesture(discBefore);
        await tester.pump(const Duration(milliseconds: 150));
        await _expectMidpoint(
          tester,
          before,
          manualBefore,
          discBefore,
          reduced: reduced,
        );
        await tester.pump(const Duration(milliseconds: 280));
        expect(find.text('No audio captured'), findsOneWidget);
        expect(tester.getRect(target), before);
        expect(tester.getRect(manual), manualBefore);
        expect(
          tester.getCenter(disc).dx,
          reduced ? discBefore.dx : closeTo(before.center.dx, .1),
        );
        if (reduced) {
          expect(frames, 0);
        } else {
          expect(restingFrames, greaterThan(0));
          expect(frames - restingFrames, greaterThan(restingFrames * 2));
        }

        await tester.pump(const Duration(seconds: 1));
        await hold.up();
        await tester.pumpAndSettle();
        expect(tester.getCenter(disc), discBefore);
        expect(tester.getRect(target), before);
        expect(find.text('No audio captured'), findsNothing);
        final canceled = await tester.startGesture(discBefore);
        await tester.pump(const Duration(milliseconds: 230));
        await canceled.cancel();
        await tester.pumpAndSettle();
        expect(tester.getCenter(disc), discBefore);
        expect(tester.getRect(manual), manualBefore);
        expect(tester.getRect(target), before);
        expect(api.preparedInputs, isEmpty);
        expect(api.confirmedActions, isEmpty);
        expect(await api.journal.listEvents(), isEmpty);
      },
    );
  }

  testWidgets(
    'a short tap explains the unavailable mic and clears on cancel or exit',
    (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        PulsysApp(api: demoOverviewApi(), clock: overviewClock),
      );
      await tester.pumpAndSettle();
      final preview = find.byKey(const ValueKey('mic-preview'));
      final bounds = tester.getRect(preview);
      final hint = find.text('No audio captured');
      for (var tap = 0; tap < 2; tap++) {
        await tester.tap(preview);
        await tester.pump(const Duration(milliseconds: 100));
        expect(hint, findsOneWidget);
        expect(tester.getRect(preview), bounds);
      }
      await tester.pump(const Duration(seconds: 2));
      expect(hint, findsNothing);
      final cancel = await tester.startGesture(bounds.center);
      await tester.pump(const Duration(milliseconds: 140));
      await cancel.cancel();
      await tester.pumpAndSettle();
      expect(hint, findsNothing);
      await tester.tap(preview);
      await tester.tap(find.byKey(const ValueKey('nav-history')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('nav-today')));
      await tester.pumpAndSettle();
      expect(hint, findsNothing);
      expect(tester.getRect(preview), bounds);
    },
  );

  testWidgets(
    'Ambient work pauses off the page, behind a sheet and in background',
    (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        PulsysApp(api: demoOverviewApi(), clock: overviewClock),
      );
      await tester.pumpAndSettle();
      final motion = tester
          .widget<AmbientField>(find.byType(AmbientField))
          .motion;
      var frames = 0;
      motion.addListener(() => frames++);
      Future<void> checkActivity({required bool active}) async {
        final before = frames;
        await tester.pump(const Duration(milliseconds: 150));
        expect(frames, active ? greaterThan(before) : equals(before));
      }

      await checkActivity(active: true);
      await tester.tap(find.byKey(const ValueKey('overview-type')));
      await tester.pumpAndSettle();
      expect(find.text('Choose a reading'), findsOneWidget);
      await checkActivity(active: false);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await checkActivity(active: true);
      await tester.tap(find.byKey(const ValueKey('nav-history')));
      await tester.pumpAndSettle();
      await checkActivity(active: false);
      await tester.tap(find.byKey(const ValueKey('nav-today')));
      await tester.pumpAndSettle();
      await checkActivity(active: true);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await checkActivity(active: false);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await checkActivity(active: true);
      await tester.pumpWidget(const SizedBox.shrink());
      await checkActivity(active: false);
    },
  );
}

Future<void> _expectMidpoint(
  WidgetTester tester,
  Rect target,
  Rect manual,
  Offset origin, {
  required bool reduced,
}) async {
  final feeling = find.byKey(const ValueKey('overview-feeling'));
  final dock = find.byKey(const ValueKey('page-indicators'));
  final originalAction = tester.getRect(feeling);
  final originalNav = tester.getRect(dock);
  await tester.pump(const Duration(milliseconds: 240));
  expect(tester.getRect(feeling), originalAction);
  expect(tester.getRect(dock), originalNav);
  expect(tester.getRect(find.byKey(const ValueKey('overview-type'))), manual);
  expect(tester.getRect(find.byKey(const ValueKey('mic-preview'))), target);
  final disc = tester.getCenter(find.byIcon(Icons.mic_none_rounded));
  expect(
    disc.dx,
    reduced ? equals(origin.dx) : inExclusiveRange(origin.dx, target.center.dx),
  );
}

void _phone(WidgetTester tester) {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
