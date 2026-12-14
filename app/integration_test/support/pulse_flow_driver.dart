import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulsys/features/assistant/recommendations_screen.dart';
import 'package:pulsys/features/pulse/pulse_controller.dart';
import 'package:pulsys/features/pulse/pulse_screen.dart';
import 'package:pulsys/platform/pulsys_api.dart';

import '../../test/support/pulse_input.dart';

final class PulseFlowDriver {
  const PulseFlowDriver(this.tester, this.api);

  final WidgetTester tester;
  final PulsysApi api;

  bool pageSelected(String page) =>
      tester
          .widgetList<Semantics>(find.byKey(ValueKey('nav-$page')))
          .firstOrNull
          ?.properties
          .selected ==
      true;

  PulseController? get controller => tester
      .widgetList<PulseScreen>(find.byType(PulseScreen))
      .firstOrNull
      ?.controller;

  Future<void> expectRecommendationDisclaimer(String message) async {
    final disclaimer = find.descendant(
      of: find.byType(RecommendationsScreen),
      matching: find.text(message),
    );
    expect(disclaimer, findsOneWidget);
    final scroll = Scrollable.of(
      tester.element(disclaimer),
      axis: Axis.vertical,
    );
    await scroll.position.ensureVisible(tester.renderObject(disclaimer));
    await tester.pumpAndSettle();
    expect(pageSelected('recommendations'), isTrue);
    expect(disclaimer.hitTestable(), findsOneWidget);
    final target = tester.semantics.find(disclaimer);
    final notices = find.semantics.byLabel(message);
    expect(notices, findsOne);
    expect(notices.evaluate().single, same(target));
    for (SemanticsNode? node = target; node != null; node = node.parent) {
      expect(node.flagsCollection.isHidden, isFalse, reason: node.toString());
      expect(node.isInvisible, isFalse, reason: node.toString());
    }
  }

  Future<void> enterBpm({required String bpm}) async {
    try {
      await enterPulseBpm(tester, bpm: bpm);
      expect(controller?.bpmText, bpm);
      await waitUntil(
        () => tester.view.viewInsets.bottom > 0,
        expected: 'the native keyboard to open before ending pulse entry',
      );
    } on Object catch (error) {
      fail('Cannot enter $bpm bpm: $error. ${await _observedState()}');
    }
  }

  Future<void> tapVisible(Finder finder) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await waitUntil(
      () => tester.view.viewInsets.bottom == 0,
      expected: 'the native keyboard to close before tapping $finder',
    );
    final beforeReveal = _tapGeometry(finder);
    await tester.ensureVisible(finder);
    final afterReveal = _tapGeometry(finder);
    await tester.pumpAndSettle();
    final target = finder.hitTestable();
    if (target.evaluate().length != 1) {
      fail(
        'Cannot tap $finder. beforeReveal=$beforeReveal; '
        'afterReveal=$afterReveal; afterSettle=${_tapGeometry(finder)}; '
        '${await _observedState()}',
      );
    }
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  String _tapGeometry(Finder finder) {
    final rect = tester.getRect(finder);
    final context = tester.element(finder);
    final scrolls = tester
        .stateList<ScrollableState>(
          find.ancestor(of: finder, matching: find.byType(Scrollable)),
        )
        .map(
          (state) => <String, Object?>{
            'pixels': state.position.pixels,
            'viewport': state.position.viewportDimension,
            'activity': state.position.activity.runtimeType.toString(),
            'scrolling': state.position.isScrollingNotifier.value,
          },
        )
        .toList();
    return <String, Object?>{
      'rect': rect.toString(),
      'inset': tester.view.viewInsets.bottom,
      'mediaInset': MediaQuery.viewInsetsOf(context).bottom,
      'route': ModalRoute.of(context)?.settings.name,
      'current': ModalRoute.of(context)?.isCurrent,
      'scrolls': scrolls,
      'hits': tester
          .hitTestOnBinding(rect.center)
          .path
          .map((entry) => entry.target.runtimeType.toString())
          .toList(),
    }.toString();
  }

  Future<void> waitUntil(
    bool Function() ready, {
    required String expected,
    bool Function()? unexpected,
  }) async {
    for (var attempt = 0; attempt < 200; attempt++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (ready()) {
        return;
      }
      final form = controller;
      if ((unexpected?.call() ?? false) ||
          form?.phase == PulseFormPhase.error ||
          form?.recoveryError != null) {
        fail('Failed waiting for $expected. ${await _observedState()}');
      }
    }
    fail('Timed out waiting for $expected. ${await _observedState()}');
  }

  Future<String> _observedState() async {
    final form = controller;
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
        .where((text) => text.isNotEmpty)
        .toList();
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .map(
          (field) => <String, Object?>{
            'key': field.key.toString(),
            'text': field.controller?.text,
            'enabled': field.enabled,
            'error': field.decoration?.errorText,
          },
        )
        .toList();
    final editors = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .map(
          (editor) => <String, Object?>{
            'text': editor.controller.text,
            'focused': editor.focusNode.hasFocus,
            'readOnly': editor.readOnly,
          },
        )
        .toList();
    final buttons = tester
        .widgetList<FilledButton>(find.byType(FilledButton))
        .map(
          (button) => <String, Object?>{
            'key': button.key.toString(),
            'enabled': button.onPressed != null,
          },
        )
        .toList();
    final history = await _observedHistory();
    final recoveryError = form?.recoveryError;
    return 'phase=${form?.phase}; '
        'bpm=${form?.bpmText}; '
        'canEdit=${form?.canEdit}; '
        'canSubmit=${form?.canSubmit}; '
        'replaces=${form?.replaces}; '
        'pending=${form?.pendingConfirmation?.key}; '
        'submitError=${form?.generalError}; '
        'recoveryError=${recoveryError?.code}/${recoveryError?.field}; '
        'historyLoading=${form?.historyLoading}; '
        'historyLoadFailed=${form?.historyLoadFailed}; '
        'zonesLoadFailed=${form?.zonesLoadFailed}; '
        'keyboardInset=${tester.view.viewInsets.bottom}; '
        'fields=$fields; editors=$editors; buttons=$buttons; '
        'routeTexts=$texts; effectiveHistory=$history; '
        'frameworkException=${tester.takeException()}';
  }

  Future<String> _observedHistory() async {
    try {
      final points = await api.effectivePulseHistory().timeout(
        const Duration(seconds: 3),
      );
      return points
          .map(
            (point) => <String, Object?>{
              'id': point.recordId,
              'root': point.rootId,
              'replaces': point.replaces,
              'bpm': point.bpm.value,
            },
          )
          .toList()
          .toString();
    } on Object catch (error) {
      return switch (error) {
        ApiError(:final code, :final field, :final message) =>
          '$code/$field: $message',
        _ => error.toString(),
      };
    }
  }
}
