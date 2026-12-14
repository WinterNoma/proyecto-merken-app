import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/app.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../fakes/fake_crew_api.dart';
import '../fakes/fake_pulsys_api.dart';
import '../support/overview_fixture.dart';

void main() {
  testWidgets('telemetry stored after leaving Crew updates the empty diary', (
    tester,
  ) async {
    final response = Completer<GroundSnapshot>();
    final crew = FakeCrewApi()..onRefresh = () => response.future;
    final api = FakePulsysApi(crew: crew, clock: overviewClock);
    await tester.pumpWidget(PulsysApp(api: api, clock: overviewClock));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-history')));
    await tester.pumpAndSettle();
    final demo = find.text('Explore DEMO scenarios');
    expect(demo, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-crew')));
    await tester.pumpAndSettle();
    for (final label in ['Other crew members', 'Refresh simulated feed']) {
      final action = find.text(label);
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
    }
    expect(crew.refreshes, [null]);
    for (var i = 0; i < 2; i++) {
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(demo, findsOneWidget);
    api.hasOtherRecords = true;
    response.complete(
      GroundSnapshot(
        snapshotId: 'fresh',
        receivedAtUtc: overviewClock(),
        members: const [],
        stored: 1,
        skipped: 0,
      ),
    );
    await tester.pumpAndSettle();
    expect(demo, findsNothing);
    expect(find.text('No pulse readings recorded yet.'), findsOneWidget);
    expect(crew.confirmed, isEmpty);
  });
}
