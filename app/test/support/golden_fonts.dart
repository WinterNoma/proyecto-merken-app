import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> warmBodyAsset(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  final context = tester.element(find.byType(SizedBox));
  await tester.runAsync(
    () =>
        precacheImage(const AssetImage('lib/design/images/body.png'), context),
  );
}

void expectBodyPainted(WidgetTester tester) {
  final canvas = find.byKey(const ValueKey('body-canvas'));
  final pixels = find.descendant(of: canvas, matching: find.byType(RawImage));
  final image = tester.widget<RawImage>(pixels).image;
  expect(image?.width, 664);
  expect(image?.height, 1594);
}

Future<void> loadGoldenFonts() async {
  const fonts = <String, String>{
    'Barlow Semi Condensed':
        'lib/design/fonts/BarlowSemiCondensed-SemiBold.ttf',
    'Public Sans': 'lib/design/fonts/PublicSans-Variable.ttf',
    'Roboto Mono': 'lib/design/fonts/RobotoMono-Variable.ttf',
    'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
  };
  for (final entry in fonts.entries) {
    final loader = FontLoader(entry.key)..addFont(rootBundle.load(entry.value));
    await loader.load();
  }
}
