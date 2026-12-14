import 'package:flutter/services.dart';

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
