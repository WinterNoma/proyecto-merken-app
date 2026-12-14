import 'package:material_ui/material_ui.dart';

import 'tokens/colors.dart';
import 'tokens/spacing.dart';
import 'tokens/typography.dart';

enum PulsysTone { ok, warn, alarm, neutral }

@immutable
final class PulsysToneColors {
  const PulsysToneColors({required this.foreground, required this.background});

  final Color foreground;
  final Color background;

  static PulsysToneColors forTone(PulsysTone tone) {
    return switch (tone) {
      PulsysTone.ok => const PulsysToneColors(
        foreground: PulsysColors.ok,
        background: PulsysColors.okBg,
      ),
      PulsysTone.warn => const PulsysToneColors(
        foreground: PulsysColors.warn,
        background: PulsysColors.warnBg,
      ),
      PulsysTone.alarm => const PulsysToneColors(
        foreground: PulsysColors.alarm,
        background: PulsysColors.alarmBg,
      ),
      PulsysTone.neutral => const PulsysToneColors(
        foreground: PulsysColors.neutral,
        background: PulsysColors.neutralBg,
      ),
    };
  }
}

abstract final class PulsysTheme {
  static const _colorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: PulsysColors.accent,
    onPrimary: PulsysColors.onAccent,
    secondary: PulsysColors.surfaceRaised,
    onSecondary: PulsysColors.text,
    error: PulsysColors.alarm,
    onError: PulsysColors.onEmergency,
    surface: PulsysColors.surface,
    onSurface: PulsysColors.text,
    surfaceContainerHighest: PulsysColors.surfaceRaised,
    onSurfaceVariant: PulsysColors.textMuted,
    outline: PulsysColors.border,
    outlineVariant: PulsysColors.divider,
    scrim: PulsysColors.scrim,
  );

  static const _controlRadius = BorderRadius.all(
    Radius.circular(PulsysRadii.md),
  );
  static const _outline = BorderSide(
    color: PulsysColors.border,
    width: PulsysBorders.control,
  );
  static const _divider = BorderSide(
    color: PulsysColors.divider,
    width: PulsysBorders.control,
  );
  static const _focus = BorderSide(
    color: PulsysColors.focus,
    width: PulsysBorders.focus,
  );
  static const _typography = TextTheme(
    headlineMedium: PulsysTypography.sectionTitle,
    titleLarge: PulsysTypography.componentHeading,
    titleMedium: PulsysTypography.bodyStrong,
    bodyLarge: PulsysTypography.body,
    bodyMedium: PulsysTypography.body,
    bodySmall: PulsysTypography.caption,
    labelLarge: PulsysTypography.label,
    labelSmall: PulsysTypography.identifier,
  );
  static const _reducedTransitions = PageTransitionsTheme(
    builders: <TargetPlatform, PageTransitionsBuilder>{
      TargetPlatform.android: _NoAnimationTransitionsBuilder(),
      TargetPlatform.iOS: _NoAnimationTransitionsBuilder(),
      TargetPlatform.linux: _NoAnimationTransitionsBuilder(),
      TargetPlatform.macOS: _NoAnimationTransitionsBuilder(),
      TargetPlatform.windows: _NoAnimationTransitionsBuilder(),
    },
  );

  static ThemeData dark({bool reducedMotion = false}) => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: _colorScheme,
    fontFamily: PulsysTypography.bodyFamily,
    focusColor: PulsysColors.glassReflection,
    iconTheme: const IconThemeData(
      color: PulsysColors.text,
      size: PulsysSpacing.iconSize,
    ),
    scaffoldBackgroundColor: PulsysColors.bg,
    canvasColor: PulsysColors.surface,
    splashFactory: NoSplash.splashFactory,
    pageTransitionsTheme: reducedMotion
        ? _reducedTransitions
        : const PageTransitionsTheme(),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xDD11151A),
      foregroundColor: PulsysColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: PulsysTypography.componentHeading,
      shape: Border(bottom: _divider),
    ),
    cardTheme: const CardThemeData(
      color: PulsysColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(PulsysRadii.lg)),
        side: _divider,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: PulsysColors.divider,
      thickness: PulsysBorders.control,
      space: PulsysSpacing.s4,
    ),
    dialogTheme: _dialog,
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: PulsysColors.sheet,
      showDragHandle: true,
      dragHandleColor: PulsysColors.border,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(PulsysRadii.panel),
        ),
        side: _divider,
      ),
    ),
    inputDecorationTheme: _inputs(),
    textButtonTheme: TextButtonThemeData(style: _textButton()),
    filledButtonTheme: FilledButtonThemeData(style: _filledButton()),
    outlinedButtonTheme: OutlinedButtonThemeData(style: _outlinedButton()),
    textTheme: _typography,
  );

  static const _dialog = DialogThemeData(
    backgroundColor: PulsysColors.sheet,
    elevation: 0,
    shadowColor: PulsysColors.dialogShadow,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(PulsysRadii.panel)),
      side: _outline,
    ),
    titleTextStyle: PulsysTypography.componentHeading,
    contentTextStyle: PulsysTypography.body,
  );

  static InputDecorationTheme _inputs() {
    const inputBorder = OutlineInputBorder(
      borderRadius: _controlRadius,
      borderSide: _outline,
    );
    const focusedInputBorder = OutlineInputBorder(
      borderRadius: _controlRadius,
      borderSide: _focus,
    );
    const errorInputBorder = OutlineInputBorder(
      borderRadius: _controlRadius,
      borderSide: BorderSide(
        color: PulsysColors.alarm,
        width: PulsysBorders.focus,
      ),
    );
    return InputDecorationTheme(
      filled: true,
      fillColor: PulsysColors.sheet,
      labelStyle: PulsysTypography.label,
      floatingLabelStyle: PulsysTypography.label,
      hintStyle: PulsysTypography.caption,
      helperStyle: PulsysTypography.caption,
      errorStyle: PulsysTypography.caption.copyWith(color: PulsysColors.alarm),
      suffixStyle: PulsysTypography.dataCaption,
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: focusedInputBorder,
      errorBorder: errorInputBorder,
      focusedErrorBorder: errorInputBorder,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: PulsysSpacing.s3,
        vertical: PulsysSpacing.s3,
      ),
    );
  }

  static const _button = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(
      Size(PulsysSpacing.minTarget, PulsysSpacing.minTarget),
    ),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(
        horizontal: PulsysSpacing.s4,
        vertical: PulsysSpacing.s3,
      ),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: _controlRadius),
    ),
    textStyle: WidgetStatePropertyAll(PulsysTypography.bodyStrong),
  );

  static ButtonStyle _textButton() => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(
      Size.square(PulsysSpacing.minTarget),
    ),
    textStyle: const WidgetStatePropertyAll(PulsysTypography.label),
    side: WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.focused) ? _focus : BorderSide.none,
    ),
  );

  static ButtonStyle _filledButton() => _button.copyWith(
    // The foreground and surface invert together when availability changes.
    animationDuration: Duration.zero,
    backgroundColor: WidgetStateProperty.resolveWith(_fillColor),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? PulsysColors.textMuted
          : PulsysColors.onAccent,
    ),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return const BorderSide(
          color: PulsysColors.onAccent,
          width: PulsysBorders.focus,
        );
      }
      if (states.contains(WidgetState.disabled)) return _outline;
      return BorderSide.none;
    }),
  );

  static Color _fillColor(Set<WidgetState> states) {
    if (states.contains(WidgetState.disabled)) {
      return PulsysColors.surfaceRaised;
    }
    if (states.contains(WidgetState.pressed)) {
      return PulsysColors.accentPressed;
    }
    if (states.contains(WidgetState.hovered)) {
      return PulsysColors.accentHover;
    }
    return PulsysColors.accent;
  }

  static ButtonStyle _outlinedButton() => _button.copyWith(
    backgroundColor: const WidgetStatePropertyAll(PulsysColors.surface),
    foregroundColor: const WidgetStatePropertyAll(PulsysColors.text),
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused) ? _focus : _outline,
    ),
  );
}

final class _NoAnimationTransitionsBuilder extends PageTransitionsBuilder {
  const _NoAnimationTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
