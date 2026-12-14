import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/design/theme.dart';
import 'package:pulsys/features/body/body_screen.dart';
import 'package:pulsys/l10n/generated/app_localizations.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_pulsys_api.dart';

const _names = <String, String>{
  'head': 'Head',
  'neck': 'Neck',
  'chest': 'Chest',
  'abdomen': 'Abdomen',
  'right_arm': 'Right arm',
  'left_arm': 'Left arm',
  'right_hand': 'Right hand',
  'left_hand': 'Left hand',
  'right_leg': 'Right leg',
  'left_leg': 'Left leg',
  'right_foot': 'Right foot',
  'left_foot': 'Left foot',
  'back': 'Back',
  'other': 'Other',
};

Widget _app(PulsysApi api) => MaterialApp(
  theme: PulsysTheme.dark(reducedMotion: true),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: BodyScreen(api: api),
);

void _viewport(
  WidgetTester tester, {
  double scale = 1,
  double width = 390,
  double height = 900,
}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

FakePulsysApi _sample({bool demo = false, bool otherAlarm = false}) =>
    FakePulsysApi(
      demoTarget: demo ? const DemoTarget(generation: 'test') : null,
      initialZones: [
        for (final zone in BodyZone.values)
          if (zone != BodyZone.other || otherAlarm)
            ZoneState(
              zoneId: zone,
              status: switch (zone) {
                BodyZone.neck => EvaluationStatus.change,
                BodyZone.leftArm || BodyZone.other => EvaluationStatus.alarm,
                BodyZone.back => EvaluationStatus.stable,
                _ => EvaluationStatus.notEvaluated,
              },
              symptoms: zone == BodyZone.neck
                  ? [
                      SymptomEvaluation(
                        status: EvaluationStatus.notEvaluated,
                        reason: NotEvaluatedReason.stale,
                        evaluatedAtUtc: DateTime.utc(2026, 11, 16, 8, 42, 10),
                        ruleId: 'fixture.first',
                        ruleVersion: 'v1-test',
                        sourceKind: SourceKind.published,
                        sourceRef: 'fixture-reference',
                        inputRecordIds: const [],
                        inputEventIds: const [],
                      ),
                      SymptomEvaluation(
                        status: EvaluationStatus.change,
                        evaluatedAtUtc: DateTime.utc(
                          2026,
                          11,
                          17,
                          10,
                          0,
                          0,
                          189,
                        ),
                        ruleId: 'fixture.second',
                        ruleVersion: 'v2-test',
                        sourceKind: SourceKind.demoHeuristic,
                        inputRecordIds: const [],
                        inputEventIds: const [],
                      ),
                    ]
                  : [],
            ),
      ],
    );

String _expectedStatus(String id) => switch (id) {
  'neck' => 'Change',
  'left_arm' => 'Alarm',
  'back' => 'Stable',
  'other' => 'Status unavailable',
  _ => 'Not evaluated',
};

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Finder _insideDetail(String text) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

Offset _rasterPoint(Rect canvas, Offset pixel) =>
    canvas.topLeft +
    Offset(canvas.width * pixel.dx / 664, canvas.height * pixel.dy / 1594);

List<Widget> _demoCards(String side) => [
  for (var index = 0; index < 4; index++)
    SizedBox(key: ValueKey('$side-$index'), height: 76),
];

Widget _appWithBody(
  ZoneSnapshot snapshot, {
  ValueChanged<Offset>? onZonePressed,
  ValueChanged<BodyZone>? onSymptom,
}) => MaterialApp(
  theme: PulsysTheme.dark(reducedMotion: true),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: BodyPanel(
        snapshot: snapshot,
        leading: _demoCards('leading'),
        trailing: _demoCards('trailing'),
        onZonePressed: onZonePressed,
        onSymptom: onSymptom,
      ),
    ),
  ),
);

void main() {
  testWidgets('front figure labels astronaut sides at 320 dp and 2x text', (
    tester,
  ) async {
    _viewport(tester, scale: 2, width: 320);
    await tester.pumpWidget(_app(_sample()));
    await tester.pumpAndSettle();

    final right = find.text('R');
    final left = find.text('L');
    expect(right, findsOneWidget);
    expect(left, findsOneWidget);
    expect(
      tester.semantics.find(right),
      isSemantics(label: 'Astronaut’s right'),
    );
    expect(tester.semantics.find(left), isSemantics(label: 'Astronaut’s left'));
    final rightPosition = tester.getCenter(right);
    final leftPosition = tester.getCenter(left);
    expect(rightPosition.dx, lessThan(leftPosition.dx));
    expect(rightPosition.dy, leftPosition.dy);
    expect(
      rightPosition.dx,
      lessThan(
        tester.getCenter(find.byKey(const ValueKey('figure-right_arm'))).dx,
      ),
    );
    expect(
      leftPosition.dx,
      greaterThan(
        tester.getCenter(find.byKey(const ValueKey('figure-left_arm'))).dx,
      ),
    );
    expect(right.hitTestable(), findsOneWidget);
    expect(left.hitTestable(), findsOneWidget);
    expect(MediaQuery.textScalerOf(tester.element(right)).scale(14), 28);
    expect(tester.takeException(), isNull);
  });

  testWidgets('all 14 targets in each view announce the zone and Rust status', (
    tester,
  ) async {
    _viewport(tester);
    final api = _sample();
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    for (final view in ['figure', 'list']) {
      if (view == 'list') {
        await _tap(tester, find.text('Show zone list'));
      }
      for (final entry in _names.entries) {
        final target = find.byKey(ValueKey('$view-${entry.key}'));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        final label = '${entry.value}, ${_expectedStatus(entry.key)}';
        final node = tester.semantics.find(target);
        expect(
          node,
          isSemantics(label: label, isButton: true, hasTapAction: true),
        );
        expect(node.rect.width, greaterThanOrEqualTo(48));
        expect(node.rect.height, greaterThanOrEqualTo(48));
        tester.semantics.tap(find.semantics.byLabel(label));
        await tester.pumpAndSettle();
        expect(_insideDetail(entry.value), findsOneWidget);
        expect(_insideDetail(_expectedStatus(entry.key)), findsWidgets);
        await _tap(tester, _insideDetail('Close'));
        expect(tester.semantics.find(target), isSemantics(isSelected: true));
      }
    }
    expect(api.zoneStatusCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('touching the painted neck opens the same evidence as its row', (
    tester,
  ) async {
    _viewport(tester);
    await tester.pumpWidget(_app(_sample()));
    await tester.pumpAndSettle();
    final canvas = find.byKey(const ValueKey('body-canvas'));
    await tester.ensureVisible(canvas);
    final rect = tester.getRect(canvas);
    await tester.tapAt(
      rect.topLeft + Offset(rect.width * .5, rect.height * 233 / 1594),
    );
    await tester.pumpAndSettle();

    for (final view in ['figure', 'list']) {
      if (view == 'list') {
        await _tap(tester, find.text('Show zone list'));
        await _tap(tester, find.byKey(const ValueKey('list-neck')));
      }
      expect(_insideDetail('Neck'), findsOneWidget);
      expect(_insideDetail('Change'), findsNWidgets(2));
      expect(_insideDetail('Not evaluated'), findsOneWidget);
      expect(_insideDetail('Stale reading'), findsOneWidget);
      expect(_insideDetail('18 Nov 2026, 12:00:00'), findsOneWidget);
      expect(_insideDetail('16 Nov 2026, 08:42:10'), findsOneWidget);
      expect(_insideDetail('17 Nov 2026, 10:00:00.189'), findsOneWidget);
      for (final field in [
        'fixture.first',
        'v1-test',
        'fixture.second',
        'v2-test',
        'Published source',
        'fixture-reference',
        'Demo rule, not medical advice.',
      ]) {
        expect(_insideDetail(field), findsOneWidget);
      }
      expect(_insideDetail('Not provided'), findsNWidgets(2));
      await _tap(tester, _insideDetail('Close'));
    }
  });

  testWidgets('skin pixels on the raster select their anatomical zones', (
    tester,
  ) async {
    _viewport(tester);
    await tester.pumpWidget(_app(_sample()));
    await tester.pumpAndSettle();
    final canvas = find.byKey(const ValueKey('body-canvas'));
    await tester.ensureVisible(canvas);
    final rect = tester.getRect(canvas);
    final image = tester.widget<Image>(canvas);
    expect(image.image, const AssetImage('lib/design/images/body.png'));
    expect(rect.width / rect.height, closeTo(664 / 1594, .0001));
    const skin = <(Offset, String)>[
      (Offset(331, 118), 'Head'),
      (Offset(332, 233), 'Neck'),
      (Offset(337, 403), 'Chest'),
      (Offset(334, 666), 'Abdomen'),
      (Offset(139, 548), 'Right arm'),
      (Offset(525, 548), 'Left arm'),
      (Offset(56, 830), 'Right hand'),
      (Offset(606, 830), 'Left hand'),
      (Offset(250, 1198), 'Right leg'),
      (Offset(407, 1198), 'Left leg'),
      (Offset(245, 1540), 'Right foot'),
      (Offset(414, 1540), 'Left foot'),
    ];
    for (final (point, name) in skin) {
      await tester.tapAt(_rasterPoint(rect, point));
      await tester.pumpAndSettle();
      expect(_insideDetail(name), findsOneWidget);
      await _tap(tester, _insideDetail('Close'));
    }
  });

  testWidgets('Today prioritizes neck skin within the enlarged head target', (
    tester,
  ) async {
    _viewport(tester, width: 360);
    final snapshot = await _sample(otherAlarm: true).zoneStatus();
    final presses = <Offset>[];
    final records = <BodyZone>[];
    await tester.pumpWidget(
      _appWithBody(
        snapshot,
        onZonePressed: presses.add,
        onSymptom: records.add,
      ),
    );
    await tester.pumpAndSettle();

    final panel = tester.getRect(find.byKey(const ValueKey('body-stage')));
    final canvas = tester.getRect(find.byKey(const ValueKey('body-canvas')));
    expect(panel.height, inInclusiveRange(362, 384));
    expect(canvas.width, inInclusiveRange(126, 131));
    expect(canvas.height, inInclusiveRange(305, 315));
    final neck =
        canvas.topLeft + Offset(canvas.width * .5, canvas.height * 233 / 1594);
    final head = tester.getRect(find.byKey(const ValueKey('figure-head')));
    expect(head.contains(neck), isTrue);
    final gesture = await tester.startGesture(
      _rasterPoint(canvas, const Offset(332, 255)),
    );
    await gesture.moveTo(_rasterPoint(canvas, const Offset(332, 309)));
    expect(presses, isEmpty);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_insideDetail('Neck'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('body-record-symptom')));
    expect(records, [BodyZone.neck]);
    expect(presses, [_rasterPoint(canvas, const Offset(332, 309))]);

    final all = find.text('All zones');
    expect(find.byKey(const ValueKey('figure-back')), findsNothing);
    final alarm = find.byKey(const ValueKey('figure-other'));
    expect(tester.semantics.find(alarm), isSemantics(label: 'Other, Alarm'));
    await _tap(tester, all);
    expect(find.byKey(const ValueKey('body-status-legend')), findsOneWidget);
    for (final id in _names.keys) {
      expect(find.byKey(ValueKey('list-$id')), findsOneWidget);
    }
    for (final side in ['leading', 'trailing']) {
      for (var index = 0; index < 4; index++) {
        expect(find.byKey(ValueKey('$side-$index')), findsOneWidget);
      }
    }
    await _tap(tester, find.text('Show body figure'));
    expect(all, findsOneWidget);
    expect(
      tester.semantics.find(find.byKey(const ValueKey('figure-neck'))),
      isSemantics(isSelected: true),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('canceled and scrolling touches do not select a zone', (
    tester,
  ) async {
    _viewport(tester, width: 360, height: 300);
    await tester.pumpWidget(_appWithBody(await _sample().zoneStatus()));
    await tester.pumpAndSettle();

    final figure = find.byKey(const ValueKey('body-canvas'));
    final canvas = tester.getRect(figure);
    final hand = _rasterPoint(canvas, const Offset(24, 835));
    final bounds = tester.getRect(
      find.byKey(const ValueKey('body-figure-targets')),
    );
    final outside = await tester.startGesture(hand);
    await outside.moveTo(Offset(bounds.left - 1, hand.dy));
    await outside.up();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    final interrupted = await tester.startGesture(canvas.center);
    await interrupted.cancel();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    await tester.dragFrom(canvas.center, const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(tester.getRect(figure).top, lessThan(canvas.top));
    expect(find.byType(AlertDialog), findsNothing);
  });

  for (final compact in [true, false]) {
    testWidgets('the upper chest covers both shoulders (compact: $compact)', (
      tester,
    ) async {
      _viewport(tester, width: 360);
      final api = _sample();
      await tester.pumpWidget(
        compact ? _appWithBody(await api.zoneStatus()) : _app(api),
      );
      await tester.pumpAndSettle();

      final canvas = tester.getRect(find.byKey(const ValueKey('body-canvas')));
      for (final pixel in const [Offset(240, 280), Offset(423, 280)]) {
        final gesture = await tester.startGesture(_rasterPoint(canvas, pixel));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(_insideDetail('Chest'), findsOneWidget, reason: '$pixel');
        await _tap(tester, _insideDetail('Close'));
      }
    });
  }

  testWidgets('neutral zones gain a visible focus mark and open from Enter', (
    tester,
  ) async {
    _viewport(tester);
    await tester.pumpWidget(_app(_sample()));
    await tester.pumpAndSettle();

    final head = find.byKey(const ValueKey('figure-head'));
    final toggle = tester.element(find.text('Show zone list'));
    Focus.of(toggle).requestFocus();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.circle), findsNothing);
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.tab), isTrue);
    await tester.pumpAndSettle();
    expect(tester.semantics.find(head), isSemantics(isFocused: true));
    expect(find.byIcon(Icons.circle), findsOneWidget);

    expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isTrue);
    await tester.pumpAndSettle();
    expect(_insideDetail('Head'), findsOneWidget);
    await _tap(tester, _insideDetail('Close'));
    expect(tester.semantics.find(head), isSemantics(isSelected: true));
  });

  testWidgets('empty and absent zones retain distinct returned status', (
    tester,
  ) async {
    _viewport(tester);
    await tester.pumpWidget(_app(_sample()));
    await tester.pumpAndSettle();
    for (final id in ['back', 'other']) {
      await _tap(tester, find.byKey(ValueKey('figure-$id')));
      expect(_insideDetail(_expectedStatus(id)), findsOneWidget);
      expect(
        _insideDetail('No symptom evaluation was provided for this zone.'),
        findsOneWidget,
      );
      expect(_insideDetail('Not provided'), findsWidgets);
      expect(_insideDetail('Demo rule, not medical advice.'), findsNothing);
      await _tap(tester, _insideDetail('Close'));
    }
    expect(find.text('DEMO'), findsNothing);
  });

  testWidgets('loading, error, retry and DEMO follow the API response', (
    tester,
  ) async {
    final api =
        FakePulsysApi(
          latency: const Duration(milliseconds: 80),
          demoTarget: const DemoTarget(generation: 'test'),
        )..enqueueZoneStatusError(
          const ApiError(code: ApiErrorCodes.busy, message: 'fixture'),
        );
    await tester.pumpWidget(_app(api));
    expect(find.text('Loading body zones…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('Body zones could not be loaded.'), findsOneWidget);
    expect(find.byKey(const ValueKey('figure-head')), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(find.text('Loading body zones…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(api.zoneStatusCalls, 2);
    expect(find.text('DEMO'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('figure-head')));
    expect(_insideDetail('DEMO'), findsOneWidget);
    await _tap(tester, _insideDetail('Close'));
    await _tap(tester, find.text('Show zone list'));
    expect(find.text('DEMO'), findsOneWidget);
  });

  testWidgets(
    'late results from a previous API cannot replace the new profile',
    (tester) async {
      final previous = FakePulsysApi(
        latency: const Duration(seconds: 1),
        demoTarget: const DemoTarget(generation: 'previous'),
      );
      final current = _sample();
      await tester.pumpWidget(_app(previous));
      expect(find.text('Loading body zones…'), findsOneWidget);
      await tester.pumpWidget(_app(current));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(previous.zoneStatusCalls, 1);
      expect(current.zoneStatusCalls, 1);
      expect(find.text('DEMO'), findsNothing);
      await _tap(tester, find.byKey(const ValueKey('figure-neck')));
      expect(_insideDetail('fixture.first'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('figure, list and detail wrap at 2x on a narrow dark screen', (
    tester,
  ) async {
    _viewport(tester, scale: 2, width: 320);
    await tester.pumpWidget(_app(_sample(demo: true)));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(BodyScreen));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(MediaQuery.textScalerOf(context).scale(16), 32);
    expect(tester.takeException(), isNull);
    await _tap(tester, find.byKey(const ValueKey('figure-other')));
    await tester.ensureVisible(_insideDetail('Rule ID'));
    expect(tester.takeException(), isNull);
    await _tap(tester, _insideDetail('Close'));
    await _tap(tester, find.text('Show zone list'));
    await _tap(tester, find.byKey(const ValueKey('list-neck')));
    await tester.ensureVisible(_insideDetail('v2-test'));
    expect(_insideDetail('DEMO'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
