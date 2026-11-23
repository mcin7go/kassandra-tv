import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'tokens.dart';

/// Apple-like look on Material 3: grouped backgrounds, SF-style type scale,
/// flat surfaces, iOS page transitions everywhere.
ThemeData kassandraTheme(Brightness brightness) {
  final k = brightness == Brightness.dark ? KColors.dark : KColors.light;
  final base = ThemeData(
    brightness: brightness,
    useMaterial3: true,
    // Inter (SIL OFL, bundled in assets/fonts) — closest open match to Apple's SF Pro.
    fontFamily: 'Inter',
    colorScheme: ColorScheme.fromSeed(
      seedColor: k.accent,
      brightness: brightness,
      primary: k.accent,
      surface: k.card,
      error: k.danger,
    ),
  );
  final text = base.textTheme.apply(bodyColor: k.label, displayColor: k.label);
  TextStyle s(TextStyle? t, double size, FontWeight w, [double spacing = 0]) =>
      (t ?? const TextStyle()).copyWith(fontSize: size, fontWeight: w, letterSpacing: spacing, height: 1.2);
  return base.copyWith(
    scaffoldBackgroundColor: k.background,
    canvasColor: k.background,
    extensions: [k],
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textTheme: text.copyWith(
      displayLarge: s(text.displayLarge, 56, FontWeight.w300, -1.5),
      displayMedium: s(text.displayMedium, 44, FontWeight.w300, -1),
      headlineLarge: s(text.headlineLarge, 34, FontWeight.w700, 0.37),
      headlineMedium: s(text.headlineMedium, 28, FontWeight.w700, 0.36),
      titleLarge: s(text.titleLarge, 22, FontWeight.w700, 0.35),
      titleMedium: s(text.titleMedium, 17, FontWeight.w600, -0.41),
      titleSmall: s(text.titleSmall, 15, FontWeight.w600, -0.24),
      bodyLarge: s(text.bodyLarge, 17, FontWeight.w400, -0.41),
      bodyMedium: s(text.bodyMedium, 15, FontWeight.w400, -0.24),
      bodySmall: s(text.bodySmall, 13, FontWeight.w400, -0.08),
      labelLarge: s(text.labelLarge, 15, FontWeight.w600, -0.24),
      labelMedium: s(text.labelMedium, 13, FontWeight.w500, -0.08),
      labelSmall: s(text.labelSmall, 11, FontWeight.w500, 0.07),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: k.background,
      surfaceTintColor: Colors.transparent,
      foregroundColor: k.label,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: k.card.withValues(alpha: brightness == Brightness.dark ? 0.94 : 0.96),
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      elevation: 0,
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: states.contains(WidgetState.selected) ? k.accent : k.neutral,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(size: 26, color: states.contains(WidgetState.selected) ? k.accent : k.neutral),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: k.card,
      indicatorColor: k.accent.withValues(alpha: 0.12),
      selectedIconTheme: IconThemeData(color: k.accent),
      unselectedIconTheme: IconThemeData(color: k.neutral),
      selectedLabelTextStyle: TextStyle(color: k.accent, fontWeight: FontWeight.w600),
      unselectedLabelTextStyle: TextStyle(color: k.neutral),
    ),
    dividerTheme: DividerThemeData(color: k.separator, thickness: 0.5, space: 0.5),
    cupertinoOverrideTheme: CupertinoThemeData(brightness: brightness, primaryColor: k.accent),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}

/// System / light / dark, chosen in Settings.
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController([super.value = ThemeMode.system]);
}

/// Smallest font size on the 1920×1080 TV canvas (docs/preview/README.md).
const kTvMinFontSize = 16.0;

/// Android TV theme from docs/preview: [KColors.tv] palette, Inter with tabular figures,
/// type sizes in 1920×1080 canvas pixels (the shell scales the canvas to the screen).
ThemeData kassandraTvTheme() {
  const k = KColors.tv;
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: 'Inter',
    colorScheme: ColorScheme.fromSeed(
      seedColor: k.accent,
      brightness: Brightness.dark,
      primary: k.accent,
      surface: k.card,
      error: k.danger,
    ),
  );
  TextStyle s(double size, FontWeight w, {Color? color, double spacing = 0}) => TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    fontWeight: w,
    letterSpacing: spacing,
    height: 1.2,
    color: color ?? k.label,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  return base.copyWith(
    scaffoldBackgroundColor: k.background,
    canvasColor: k.background,
    extensions: const [k],
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    focusColor: Colors.transparent,
    textTheme: TextTheme(
      displayLarge: s(112, FontWeight.w300, spacing: -2), // hero temperature
      displayMedium: s(44, FontWeight.w300), // KPI value
      displaySmall: s(36, FontWeight.w300), // room tile temperature
      headlineLarge: s(32, FontWeight.w600),
      headlineMedium: s(30, FontWeight.w400), // stat value
      headlineSmall: s(26, FontWeight.w300), // clock
      titleLarge: s(22, FontWeight.w600), // brand, room heading
      titleMedium: s(20, FontWeight.w500), // tab, control name
      titleSmall: s(19, FontWeight.w500), // chip, list row
      bodyLarge: s(19, FontWeight.w400),
      bodyMedium: s(18, FontWeight.w400, color: k.secondaryLabel),
      bodySmall: s(16, FontWeight.w400, color: k.secondaryLabel), // state, meta
      labelLarge: s(16, FontWeight.w500, color: k.secondaryLabel, spacing: 0.64), // SECTION (caps)
      labelMedium: s(16, FontWeight.w500, color: k.secondaryLabel),
      labelSmall: s(16, FontWeight.w500, color: k.tertiaryLabel),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: k.cardElevated,
      contentTextStyle: s(18, FontWeight.w500),
      behavior: SnackBarBehavior.floating,
      width: 640,
    ),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {for (final p in TargetPlatform.values) p: const FadeUpwardsPageTransitionsBuilder()},
    ),
  );
}
