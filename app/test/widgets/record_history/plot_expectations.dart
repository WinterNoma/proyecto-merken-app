import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/features/history/records/record_history_plot.dart';
import 'package:pulsys/features/history/records/record_history_trend.dart';

const recordHistoryPlotKey = ValueKey<String>('record-history-plot');

void expectCompactRanges(WidgetTester tester) {
  final selected = find.widgetWithText(ChoiceChip, 'All time');
  final top = tester.getTopLeft(selected).dy;
  for (final label in <String>['All time', '6 h', '24 h', '7 days']) {
    final chip = find.widgetWithText(ChoiceChip, label);
    final bounds = tester.getRect(chip);
    expect(bounds.top, top);
    expect(bounds.width, greaterThanOrEqualTo(48));
    expect(bounds.height, greaterThanOrEqualTo(48));
  }
  final background = tester.widget<ChoiceChip>(selected).selectedColor;
  final foreground = tester.widget<Text>(find.text('All time')).style?.color;
  expect(background, isNotNull);
  expect(foreground, isNotNull);
  final contrast =
      (background!.computeLuminance() + 0.05) /
      (foreground!.computeLuminance() + 0.05);
  expect(contrast, greaterThanOrEqualTo(4.5));
}

void expectPressureExtrema(Finder plot, RecordHistoryTrend trend) {
  final systolic = <Offset>[];
  final diastolic = <Offset>[];
  expect(
    plot,
    paints..everything((method, args) {
      if (method == #drawCircle) systolic.add(args.first as Offset);
      if (method == #drawRect) diastolic.add((args.first as Rect).center);
      return true;
    }),
  );
  final high =
      systolic[trend.points.indexWhere((point) => point.values.primary == 169)];
  final low =
      diastolic[trend.points.indexWhere(
        (point) => point.values.secondary == 63,
      )];
  final width = systolic.last.dx - systolic.first.dx;
  expect((high.dx - systolic.first.dx) / width, closeTo(491 / 1999, 0.0001));
  expect((low.dx - diastolic.first.dx) / width, closeTo(1549 / 1999, 0.0001));
  expect(high.dy, lessThan(systolic.first.dy));
  expect(low.dy, greaterThan(diastolic.last.dy));
}

RecordHistoryTrend recordHistoryTrend(WidgetTester tester) =>
    (tester.widget<CustomPaint>(find.byKey(recordHistoryPlotKey)).painter!
            as RecordHistoryPainter)
        .trend;

Future<void> revealRecordHistory(
  WidgetTester tester,
  Finder target, {
  double scrollDelta = 200,
}) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      scrollDelta,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}
