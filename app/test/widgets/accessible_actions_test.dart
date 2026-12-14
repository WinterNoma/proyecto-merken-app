import 'dart:ui' show SemanticsAction;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/app.dart';
import 'package:pulsys/design/theme.dart';
import 'package:pulsys/features/events/event_history_screen.dart';
import 'package:pulsys/features/history/record_history_screen.dart';
import 'package:pulsys/features/records/record_screen.dart';
import 'package:pulsys/l10n/generated/app_localizations.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_journal_api.dart';
import '../fakes/fake_pulsys_api.dart';
import '../support/demo_overview.dart';
import '../support/overview_fixture.dart';

const _systemPadding = FakeViewPadding(top: 24, bottom: 48);

void main() {
  testWidgets('primary action stays legible as it becomes available', (
    tester,
  ) async {
    final label = find.text('Save reading');
    final button = find.byType(FilledButton);
    final contrast = CustomMinimumContrastGuideline(finder: label);
    Widget page({required bool enabled}) => _pageApp(
      Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: enabled ? () {} : null,
            child: const Text('Save reading'),
          ),
        ),
      ),
    );

    await tester.pumpWidget(page(enabled: false));
    await tester.pumpAndSettle();
    final target = tester.getRect(button);
    for (final enabled in [true, false]) {
      await tester.pumpWidget(page(enabled: enabled));
      for (final ms in [40, 40, 40, 80]) {
        await tester.pump(Duration(milliseconds: ms));
        expect(label.hitTestable(), findsOneWidget);
        expect(tester.getRect(button), target);
        await expectLater(tester, meetsGuideline(contrast));
      }
    }
  });

  testWidgets('manual choices keep the final action above the safe area', (
    tester,
  ) async {
    await _mount(
      tester,
      const Size(320, 568),
      PulsysApp(api: demoOverviewApi(), clock: overviewClock),
    );
    final type = find.byKey(const ValueKey('overview-type'));
    await tester.ensureVisible(type);
    await tester.pumpAndSettle();
    expect(type.hitTestable(), findsOneWidget);
    await tester.tap(type);
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    final sheetScroll = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(Scrollable),
    );
    final symptom = find.byKey(const ValueKey('overview-symptom'));
    await tester.scrollUntilVisible(symptom, 100, scrollable: sheetScroll);
    await tester.pumpAndSettle();
    _expectAction(tester, symptom, 'Log a symptom');
    final nutrition = find.byKey(const ValueKey('entry-nutrition'));
    await tester.scrollUntilVisible(nutrition, 160, scrollable: sheetScroll);
    await tester.pumpAndSettle();

    _expectAction(tester, nutrition, 'Nutrition');
    _expectInsideSafeArea(tester, nutrition);
    await _expectTapGuidelines(tester);
    await tester.tap(nutrition);
    await tester.pumpAndSettle();
    final form = tester.widget<RecordScreen>(find.byType(RecordScreen));
    expect(form.indicator, Indicator.nutrition);
    expect(tester.takeException(), isNull);
  });

  testWidgets('symptom history identifies the zone filter and popup actions', (
    tester,
  ) async {
    final page = RecordHistoryScreen(
      api: FakePulsysApi(),
      indicator: Indicator.symptom,
      clock: overviewClock,
    );
    await _mount(tester, const Size(360, 800), _pageApp(page));
    final filter = find.byKey(const ValueKey('record-history-zone'));
    await tester.ensureVisible(filter);
    await tester.pumpAndSettle();

    _expectAction(tester, filter, 'All zones', name: 'Body zone');
    _expectInsideSafeArea(tester, filter);
    _activate(tester, filter);
    await tester.pumpAndSettle();

    final head = find.text('Head').hitTestable();
    _expectAction(tester, head, 'Head', name: 'Head');
    await _expectTapGuidelines(tester);
    _activate(tester, head);
    await tester.pumpAndSettle();
    _expectAction(tester, filter, 'Head', name: 'Body zone');
    expect(tester.takeException(), isNull);
  });

  testWidgets('event history announces a failure and offers Try again at 2x', (
    tester,
  ) async {
    await _mount(
      tester,
      const Size(320, 568),
      _pageApp(
        EventHistoryScreen(api: FakePulsysApi(journal: _EventJournal())),
      ),
    );
    final retry = find.widgetWithText(OutlinedButton, 'Try again');
    await tester.scrollUntilVisible(retry, 100);
    await tester.pumpAndSettle();

    final notice = find.bySemanticsLabel('Events could not be loaded.');
    expect(notice, findsOneWidget);
    expect(
      tester.getSemantics(notice),
      matchesSemantics(
        label: 'Events could not be loaded.',
        isLiveRegion: true,
      ),
    );
    _expectAction(tester, retry, 'Try again');
    _expectInsideSafeArea(tester, retry);
    await _expectTapGuidelines(tester);
    _activate(tester, retry);
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(find.text('Urgent events'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _mount(WidgetTester tester, Size size, Widget app) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.android;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.padding = _systemPadding;
  tester.view.viewPadding = _systemPadding;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(app);
  await tester.pumpAndSettle();
}

Widget _pageApp(Widget page) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: PulsysTheme.dark(reducedMotion: true),
  home: page,
);

void _expectAction(
  WidgetTester tester,
  Finder target,
  String label, {
  String? name,
}) {
  expect(target.hitTestable(), findsOneWidget);
  final node = tester.getSemantics(target);
  final semantics = node.getSemanticsData();
  expect(semantics.hasAction(SemanticsAction.tap), isTrue, reason: label);
  expect([semantics.label, semantics.value].join(' '), contains(label));
  if (name != null) expect(semantics.label, contains(name));
  expect(node.rect.width, greaterThanOrEqualTo(48), reason: label);
  expect(node.rect.height, greaterThanOrEqualTo(48), reason: label);
}

void _activate(WidgetTester tester, Finder target) {
  final id = tester.getSemantics(target).id;
  tester.semantics.tap(find.semantics.byPredicate((node) => node.id == id));
}

void _expectInsideSafeArea(WidgetTester tester, Finder target) {
  final bounds = tester.getRect(target);
  expect(bounds.top, greaterThanOrEqualTo(_systemPadding.top));
  expect(
    bounds.bottom,
    lessThanOrEqualTo(tester.view.physicalSize.height - _systemPadding.bottom),
  );
}

Future<void> _expectTapGuidelines(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

class _EventJournal extends FakeJournalApi {
  bool _failNext = true;

  @override
  Future<List<EventPoint>> listEvents({int limit = 100}) {
    if (_failNext) {
      _failNext = false;
      throw const ApiError(
        code: ApiErrorCodes.storageError,
        message: 'Fixture',
      );
    }
    return super.listEvents(limit: limit);
  }
}
