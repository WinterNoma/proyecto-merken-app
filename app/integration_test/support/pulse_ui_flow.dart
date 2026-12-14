import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/app.dart';
import 'package:pulsys/features/history/history_screen.dart';
import 'package:pulsys/features/overview/status_summary.dart';
import 'package:pulsys/features/pulse/pulse_controller.dart';
import 'package:pulsys/features/pulse/pulse_format.dart';
import 'package:pulsys/features/pulse/pulse_screen.dart';
import 'package:pulsys/features/records/record_format.dart';
import 'package:pulsys/l10n/generated/app_localizations.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import 'pulse_flow_driver.dart';
import 'pulse_flow_store.dart';

Future<void> runPulseUiFlow(WidgetTester tester) async {
  final store = await PulseFlowStore.create('pulse-ui-');
  final first = await store.open();
  final driver = PulseFlowDriver(tester, first);

  await _expectConfirmationRules(driver.api);
  await _openPulseFromToday(driver);
  final l10n = AppLocalizations.of(tester.element(find.byType(PulseScreen)));
  final original = await _saveOriginal(driver, l10n);
  await _openPulseFromHistory(driver, l10n, original);
  final corrected = await _correctOriginal(driver, l10n, original);
  final independent = await _saveIndependentReading(
    driver,
    original: original,
    corrected: corrected,
  );
  final statusLabel = await _expectRefreshedHistory(
    driver,
    l10n,
    original: original,
    corrected: corrected,
    independent: independent,
  );
  await _expectNavigationAfterSaving(driver, l10n, statusLabel);

  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  await first.close();
  final reopened = await store.open();
  await _expectReopenedUiState(
    PulseFlowDriver(tester, reopened),
    original: original,
    corrected: corrected,
    independent: independent,
  );
}

Future<void> _expectConfirmationRules(PulsysApi first) async {
  final probe = await first.preparePulse(
    PulseInput(key: '720cb72b-5624-454d-b57a-5e281ccf41be', bpm: Bpm(201)),
  );
  expect(probe.requiresConfirmation, isTrue);
  expect(
    probe.warnings,
    contains(
      const PulseWarning(
        code: PulseWarning.unusualValue,
        ruleId: 'plaus.heart_rate',
      ),
    ),
  );
  expect(await first.effectivePulseHistory(), isEmpty);
}

Future<void> _openPulseFromToday(PulseFlowDriver driver) async {
  final tester = driver.tester;
  await tester.pumpWidget(PulsysApp(api: driver.api));
  await driver.waitUntil(
    () =>
        driver.pageSelected('today') &&
        find.byKey(const ValueKey('overview-pulse-card')).evaluate().isNotEmpty,
    expected: 'Today with its pulse card',
  );
  await driver.tapVisible(find.byKey(const ValueKey('overview-pulse-card')));
  await driver.waitUntil(() {
    final controller = driver.controller;
    return controller != null &&
        controller.canSubmit &&
        !controller.historyLoading &&
        !controller.historyLoadFailed &&
        controller.zoneSnapshot != null &&
        !controller.zonesLoadFailed;
  }, expected: 'the editable form with initial history and zones loaded');
}

Future<void> _saveForConfirmation(
  PulseFlowDriver driver,
  AppLocalizations l10n, {
  required String bpm,
}) async {
  await driver.enterBpm(bpm: bpm);
  await driver.tapVisible(
    find.byKey(const ValueKey<String>('pulse-save-button')),
  );
  await driver.waitUntil(
    () => find.text(l10n.confirmDialogTitle).evaluate().isNotEmpty,
    expected: l10n.confirmDialogTitle,
    unexpected: () => driver.controller?.phase == PulseFormPhase.saved,
  );
}

Future<PulsePoint> _saveOriginal(
  PulseFlowDriver driver,
  AppLocalizations l10n,
) async {
  final tester = driver.tester;
  final first = driver.api;
  await _saveForConfirmation(driver, l10n, bpm: '201');
  expect(await first.effectivePulseHistory(), isEmpty);
  await driver.tapVisible(find.text(l10n.confirmDialogConfirm));
  await driver.waitUntil(
    () => find.text('201 bpm').evaluate().isNotEmpty,
    expected: 'the saved 201 bpm reading in history',
  );
  final original = (await first.effectivePulseHistory()).single;
  expect(
    tester
        .widget<FilledButton>(
          find.byKey(const ValueKey<String>('pulse-save-button')),
        )
        .onPressed,
    isNull,
  );
  expect(await first.effectivePulseHistory(), hasLength(1));
  return original;
}

Future<void> _openPulseFromHistory(
  PulseFlowDriver driver,
  AppLocalizations l10n,
  PulsePoint original,
) async {
  final tester = driver.tester;
  await tester.pageBack();
  await driver.waitUntil(
    () =>
        driver.pageSelected('today') &&
        find
            .byKey(const ValueKey('overview-pulse-card'))
            .hitTestable()
            .evaluate()
            .isNotEmpty,
    expected: 'Today after saving the original',
  );
  await driver.tapVisible(find.byKey(const ValueKey('nav-history')));
  final originalRow = find.byKey(
    ValueKey('history-reading-${original.recordId}'),
  );
  await driver.waitUntil(
    () => driver.pageSelected('history') && originalRow.evaluate().isNotEmpty,
    expected: 'History already loaded with the original row',
  );
  await driver.tapVisible(
    find.widgetWithText(ChoiceChip, l10n.historyRange6Hours),
  );
  await tester.ensureVisible(originalRow);
  await tester.pumpAndSettle();
  expect(
    find.descendant(of: originalRow, matching: find.text('201 bpm')),
    findsOneWidget,
  );
  await driver.tapVisible(find.byKey(const ValueKey('history-pulse-card')));
  await driver.waitUntil(
    () =>
        driver.controller?.historyLoading == false &&
        driver.controller?.canEdit == true,
    expected: 'pulse opened from the already loaded History',
  );
}

Future<PulsePoint> _correctOriginal(
  PulseFlowDriver driver,
  AppLocalizations l10n,
  PulsePoint original,
) async {
  final first = driver.api;
  await driver.tapVisible(
    find.byKey(ValueKey<String>('pulse-correct-${original.recordId}')),
  );
  await driver.waitUntil(() {
    final controller = driver.controller;
    return controller?.phase == PulseFormPhase.editing &&
        controller?.replaces == original.recordId &&
        (controller?.canEdit ?? false);
  }, expected: 'an editable correction of ${original.recordId}');
  await _saveForConfirmation(driver, l10n, bpm: '202');
  expect(
    (await first.effectivePulseHistory()).single.recordId,
    original.recordId,
  );
  await driver.tapVisible(find.text(l10n.confirmDialogConfirm));
  await driver.waitUntil(
    () => find.text('202 bpm').evaluate().isNotEmpty,
    expected: 'the corrected 202 bpm reading in history',
  );
  final corrected = (await first.effectivePulseHistory()).single;
  expect(corrected.recordId, isNot(original.recordId));
  expect(corrected.rootId, original.rootId);
  expect(corrected.replaces, original.recordId);
  expect(corrected.bpm, Bpm(202));
  expect(corrected.measuredAtUtc, original.measuredAtUtc);
  expect(find.text('Corrected'), findsOneWidget);
  return corrected;
}

Future<PulseReceipt> _saveIndependentReading(
  PulseFlowDriver driver, {
  required PulsePoint original,
  required PulsePoint corrected,
}) async {
  final first = driver.api;
  await driver.tapVisible(
    find.byKey(const ValueKey<String>('pulse-new-reading-button')),
  );
  expect(driver.controller?.replaces, isNull);
  expect(driver.controller?.bpmText, isEmpty);
  expect(driver.controller?.measuredAtText, isEmpty);
  await driver.enterBpm(bpm: '72');
  await driver.tapVisible(
    find.byKey(const ValueKey<String>('pulse-save-button')),
  );
  await driver.waitUntil(
    () => find.text('72 bpm').evaluate().isNotEmpty,
    expected: 'a new independent 72 bpm reading in history',
  );
  final independent = driver.controller!.lastReceipt!;
  expect(independent.replaces, isNull);
  expect(independent.rootId, independent.recordId);
  expect(independent.rootId, isNot(original.rootId));
  final effective = await first.effectivePulseHistory();
  expect(effective, hasLength(2));
  expect(effective.map((point) => point.recordId).toSet(), <String>{
    corrected.recordId,
    independent.recordId,
  });
  return independent;
}

Future<({String pulse, String overall})> _expectRefreshedHistory(
  PulseFlowDriver driver,
  AppLocalizations l10n, {
  required PulsePoint original,
  required PulsePoint corrected,
  required PulseReceipt independent,
}) async {
  final tester = driver.tester;
  final first = driver.api;
  await tester.pageBack();
  await driver.waitUntil(
    () =>
        driver.pageSelected('history') &&
        find.byType(HistoryScreen).hitTestable().evaluate().isNotEmpty,
    expected: 'History after closing its pulse form',
  );
  final reading = find.byKey(
    ValueKey<String>('history-reading-${independent.recordId}'),
  );
  await driver.waitUntil(
    () =>
        find.byType(HistoryScreen).evaluate().isNotEmpty &&
        reading.evaluate().isNotEmpty,
    expected: 'the newly saved reading in the pulse trend',
    unexpected: () => find.text(l10n.historyUnavailable).evaluate().isNotEmpty,
  );
  await tester.ensureVisible(reading);
  await tester.pumpAndSettle();
  expect(
    find.descendant(of: reading, matching: find.text('72 bpm')),
    findsOneWidget,
  );
  expect(
    find.byKey(const ValueKey<String>('history-trend-plot')),
    findsOneWidget,
  );
  expect(
    find.byKey(ValueKey<String>('history-reading-${original.recordId}')),
    findsNothing,
  );
  expect(
    tester
        .widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, l10n.historyRange6Hours),
        )
        .selected,
    isTrue,
  );
  final correctedRow = find.byKey(
    ValueKey('history-reading-${corrected.recordId}'),
  );
  expect(
    find.descendant(of: correctedRow, matching: find.text('202 bpm')),
    findsOneWidget,
  );
  final historyCard = find.byKey(const ValueKey('history-pulse-card'));
  expect(
    find.descendant(
      of: historyCard,
      matching: find.text('72 bpm', findRichText: true),
    ),
    findsOneWidget,
  );
  final refreshed = await first.zoneStatus();
  final statusLabel = PulseFormat.pulseStatus(l10n, refreshed.pulse).label;
  expect(
    find.descendant(of: historyCard, matching: find.text(statusLabel)),
    findsOneWidget,
  );
  final overview = refreshed.overview;
  if (overview == null) fail('Missing native overview after saving a pulse.');
  return (
    pulse: statusLabel,
    overall: l10n.reasonsOverallStatus(assessmentLabel(l10n, overview.status)),
  );
}

Future<void> _expectNavigationAfterSaving(
  PulseFlowDriver driver,
  AppLocalizations l10n,
  ({String pulse, String overall}) statusLabel,
) async {
  final tester = driver.tester;
  await driver.tapVisible(find.byKey(const ValueKey('nav-recommendations')));
  expect(driver.pageSelected('recommendations'), isTrue);
  await driver.expectRecommendationDisclaimer(l10n.navGuidanceDisclaimer);
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(driver.pageSelected('today'), isTrue);
  expect(find.byKey(const ValueKey('overview-pulse-card')), findsOneWidget);
  final todayCard = find.byKey(const ValueKey('overview-pulse-card'));
  expect(
    find.descendant(
      of: todayCard,
      matching: find.text('72 bpm', findRichText: true),
    ),
    findsOneWidget,
  );
  expect(
    tester.getSemantics(todayCard).getSemanticsData().label,
    contains(statusLabel.pulse),
  );
  expect(
    find.descendant(
      of: find.byType(StatusSummary),
      matching: find.bySemanticsLabel(statusLabel.overall),
    ),
    findsOneWidget,
  );
  expect(find.byType(PulseScreen), findsNothing);
}

Future<void> _expectReopenedUiState(
  PulseFlowDriver driver, {
  required PulsePoint original,
  required PulsePoint corrected,
  required PulseReceipt independent,
}) async {
  final tester = driver.tester;
  final reopened = driver.api;
  await tester.pumpWidget(PulsysApp(api: reopened));
  await driver.waitUntil(
    () =>
        driver.pageSelected('today') &&
        find.byKey(const ValueKey('overview-pulse-card')).evaluate().isNotEmpty,
    expected: 'Today after reopening the session',
  );
  await driver.tapVisible(find.byKey(const ValueKey('nav-history')));
  await driver.waitUntil(
    () =>
        driver.pageSelected('history') &&
        find
            .byKey(ValueKey('history-reading-${corrected.recordId}'))
            .evaluate()
            .isNotEmpty,
    expected: 'the reopened 202 bpm reading in history',
  );
  final restoredRow = find.byKey(
    ValueKey('history-reading-${corrected.recordId}'),
  );
  expect(
    find.descendant(of: restoredRow, matching: find.text('202 bpm')),
    findsOneWidget,
  );
  final restored = await reopened.effectivePulseHistory();
  expect(restored, hasLength(2));
  final restoredCorrection = restored.singleWhere(
    (point) => point.recordId == corrected.recordId,
  );
  expect(restoredCorrection.rootId, original.rootId);
  expect(restoredCorrection.measuredAtUtc, original.measuredAtUtc);
  final restoredReading = restored.singleWhere(
    (point) => point.recordId == independent.recordId,
  );
  expect(restoredReading.rootId, independent.rootId);
  expect(restoredReading.replaces, isNull);
}
