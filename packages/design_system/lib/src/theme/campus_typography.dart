import 'package:flutter/material.dart';

/// Typography scale shared by Arabic (Cairo) and English (Inter) layouts.
///
/// The font families are declared here so host applications can register the
/// matching assets once (see `docs/ARCHITECTURE.md`). When an asset is missing
/// Flutter falls back to the platform font instead of showing tofu boxes.
abstract final class CampusTypography {
  static const String englishFontFamily = 'Inter';
  static const String arabicFontFamily = 'Cairo';

  static const List<String> _englishFallback = <String>[
    'Inter',
    'Cairo',
    'IBM Plex Sans Arabic',
    'Roboto',
    'sans-serif',
  ];

  static const List<String> _arabicFallback = <String>[
    'Cairo',
    'IBM Plex Sans Arabic',
    'Noto Sans Arabic',
    'Inter',
    'Roboto',
    'sans-serif',
  ];

  /// Builds the complete Material 3 [TextTheme] for the given [color].
  static TextTheme textTheme({
    required Color color,
    bool arabic = false,
    Color? mutedColor,
  }) {
    final family = arabic ? arabicFontFamily : englishFontFamily;
    final fallback = arabic ? _arabicFallback : _englishFallback;
    final height = arabic ? 1.55 : 1.3;
    final muted = mutedColor ?? color.withValues(alpha: 0.68);

    TextStyle style(
      double size,
      FontWeight weight, {
      double? letterSpacing,
      Color? overrideColor,
      double? overrideHeight,
    }) {
      return TextStyle(
        fontFamily: family,
        fontFamilyFallback: fallback,
        fontSize: size,
        fontWeight: weight,
        color: overrideColor ?? color,
        height: overrideHeight ?? height,
        letterSpacing: letterSpacing ?? 0,
      );
    }

    return TextTheme(
      displayLarge: style(57, FontWeight.w700, letterSpacing: -0.5),
      displayMedium: style(45, FontWeight.w700, letterSpacing: -0.5),
      displaySmall: style(36, FontWeight.w700),
      headlineLarge: style(32, FontWeight.w700),
      headlineMedium: style(28, FontWeight.w600),
      headlineSmall: style(24, FontWeight.w600),
      titleLarge: style(22, FontWeight.w600),
      titleMedium: style(16, FontWeight.w600),
      titleSmall: style(14, FontWeight.w600),
      bodyLarge: style(16, FontWeight.w400),
      bodyMedium: style(14, FontWeight.w400),
      bodySmall: style(12, FontWeight.w400, overrideColor: muted),
      labelLarge: style(14, FontWeight.w600),
      labelMedium: style(12, FontWeight.w600),
      labelSmall: style(11, FontWeight.w500, overrideColor: muted),
    );
  }
}
