import 'package:material_ui/material_ui.dart';

/// Pure monochrome high-contrast Light/Dark/Auto theme tokens for StowSlip.
///
/// Enforces WCAG 2.2 AA accessibility with pure black (#000000) and pure white
/// (#FFFFFF) surfaces and typography across both Light and Dark modes.
class StowSlipTheme {
  static const Color pureBlack = Color(0xFF000000);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const double buttonRadius = 12.0;

  static ThemeData light() => _build(isDark: false);

  static ThemeData dark() => _build(isDark: true);

  static ThemeData _build({required bool isDark}) {
    final background = isDark ? pureBlack : pureWhite;
    final foreground = isDark ? pureWhite : pureBlack;

    final colorScheme = isDark
        ? const ColorScheme.dark(
            primary: pureWhite,
            onPrimary: pureBlack,
            secondary: pureWhite,
            onSecondary: pureBlack,
            surface: pureBlack,
            onSurface: pureWhite,
            error: pureWhite,
            onError: pureBlack,
            outline: pureWhite,
          )
        : const ColorScheme.light(
            primary: pureBlack,
            onPrimary: pureWhite,
            secondary: pureBlack,
            onSecondary: pureWhite,
            surface: pureWhite,
            onSurface: pureBlack,
            error: pureBlack,
            onError: pureWhite,
            outline: pureBlack,
          );

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      cardColor: background,
      dividerColor: foreground,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: foreground),
        titleTextStyle: TextStyle(
          color: foreground,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          color: foreground,
          fontSize: 24,
          fontWeight: FontWeight.w800,
        ),
        titleLarge: TextStyle(
          color: foreground,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: TextStyle(
          color: foreground,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(color: foreground, fontSize: 15),
        bodyMedium: TextStyle(color: foreground, fontSize: 14),
        bodySmall: TextStyle(color: foreground, fontSize: 12),
        labelLarge: TextStyle(
          color: foreground,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: background,
        labelStyle: TextStyle(color: foreground, fontWeight: FontWeight.w600),
        hintStyle: TextStyle(color: foreground),
        helperStyle: TextStyle(color: foreground),
        errorStyle: TextStyle(color: foreground, fontWeight: FontWeight.w700),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: BorderSide(color: foreground, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: BorderSide(color: foreground, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: BorderSide(color: foreground, width: 2.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: BorderSide(color: foreground, width: 2.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: BorderSide(color: foreground, width: 2.5),
        ),
      ),
    );
  }
}
