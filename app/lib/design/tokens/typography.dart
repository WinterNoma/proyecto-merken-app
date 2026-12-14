import 'package:flutter/painting.dart';

import 'colors.dart';

abstract final class PulsysTypography {
  static const String headingFamily = 'Barlow Semi Condensed';
  static const String bodyFamily = 'Public Sans';
  static const String dataFamily = 'Roboto Mono';

  static const List<String> headingFallback = <String>['Arial', 'sans-serif'];
  static const List<String> bodyFallback = <String>['Arial', 'sans-serif'];
  static const List<String> dataFallback = <String>['Consolas', 'monospace'];

  static const List<FontFeature> tabularLining = <FontFeature>[
    FontFeature.tabularFigures(),
    FontFeature.liningFigures(),
  ];

  static const TextStyle wordmark = TextStyle(
    fontFamily: headingFamily,
    fontFamilyFallback: headingFallback,
    fontSize: 22,
    fontWeight: FontWeight.w600,
    letterSpacing: 2.4,
    height: 1.1,
    color: PulsysColors.text,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontFamily: headingFamily,
    fontFamilyFallback: headingFallback,
    fontSize: 28,
    fontWeight: FontWeight.w600,
    height: 1.1,
    color: PulsysColors.text,
  );

  static const TextStyle componentHeading = TextStyle(
    fontFamily: headingFamily,
    fontFamilyFallback: headingFallback,
    fontSize: 21,
    fontWeight: FontWeight.w600,
    height: 1.18,
    color: PulsysColors.text,
  );

  static const TextStyle body = TextStyle(
    fontFamily: bodyFamily,
    fontFamilyFallback: bodyFallback,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.4,
    color: PulsysColors.text,
  );

  static const TextStyle bodyStrong = TextStyle(
    fontFamily: bodyFamily,
    fontFamilyFallback: bodyFallback,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.4,
    color: PulsysColors.text,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: bodyFamily,
    fontFamilyFallback: bodyFallback,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.4,
    color: PulsysColors.textMuted,
  );

  static const TextStyle label = TextStyle(
    fontFamily: bodyFamily,
    fontFamilyFallback: bodyFallback,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.3,
    color: PulsysColors.text,
  );

  static const TextStyle identifier = TextStyle(
    fontFamily: bodyFamily,
    fontFamilyFallback: bodyFallback,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 12 * 0.08,
    height: 1.25,
    color: PulsysColors.textMuted,
  );

  static const TextStyle metric = TextStyle(
    fontFamily: bodyFamily,
    fontFamilyFallback: bodyFallback,
    fontSize: 23,
    fontWeight: FontWeight.w600,
    letterSpacing: -.7,
    height: 1.15,
    fontFeatures: tabularLining,
    color: PulsysColors.text,
  );

  static const TextStyle smallLabel = TextStyle(
    fontFamily: bodyFamily,
    fontFamilyFallback: bodyFallback,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.25,
    color: PulsysColors.text,
  );

  static const TextStyle dataPrimary = TextStyle(
    fontFamily: dataFamily,
    fontFamilyFallback: dataFallback,
    fontSize: 48,
    fontWeight: FontWeight.w400,
    height: 1.1,
    fontFeatures: tabularLining,
    color: PulsysColors.text,
  );

  static const TextStyle dataBody = TextStyle(
    fontFamily: dataFamily,
    fontFamilyFallback: dataFallback,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.35,
    fontFeatures: tabularLining,
    color: PulsysColors.text,
  );

  static const TextStyle dataCaption = TextStyle(
    fontFamily: dataFamily,
    fontFamilyFallback: dataFallback,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.35,
    fontFeatures: tabularLining,
    color: PulsysColors.textMuted,
  );
}
