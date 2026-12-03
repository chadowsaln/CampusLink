import 'package:campuslink_design_system/src/theme/campus_colors.dart';
import 'package:campuslink_design_system/src/theme/campus_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// CampusLink Material 3 theme factory.
///
/// ```dart
/// MaterialApp(
///   theme: CampusTheme.light(locale: locale),
///   darkTheme: CampusTheme.dark(locale: locale),
/// )
/// ```
abstract final class CampusTheme {
  static const double cardRadius = 20;
  static const double fieldRadius = 14;
  static const double buttonRadius = 14;

  static bool isArabic(Locale? locale) => locale?.languageCode == 'ar';

  static ThemeData dark({Locale? locale, TextTheme? textTheme}) {
    return _build(
      brightness: Brightness.dark,
      locale: locale,
      textTheme: textTheme,
    );
  }

  static ThemeData light({Locale? locale, TextTheme? textTheme}) {
    return _build(
      brightness: Brightness.light,
      locale: locale,
      textTheme: textTheme,
    );
  }

  static ThemeData _build({
    required Brightness brightness,
    Locale? locale,
    TextTheme? textTheme,
  }) {
    final isDark = brightness == Brightness.dark;
    final scheme = _scheme(isDark);
    final typography =
        textTheme ??
        CampusTypography.textTheme(
          color: scheme.onSurface,
          arabic: isArabic(locale),
          mutedColor: scheme.onSurfaceVariant,
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark
          ? CampusColors.navy900
          : CampusColors.cloud,
      textTheme: typography,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
    );

    final outline = scheme.outline.withValues(alpha: isDark ? 0.5 : 0.35);

    return base.copyWith(
      primaryTextTheme: typography,
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        backgroundColor: isDark ? CampusColors.navy900 : CampusColors.cloud,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleTextStyle: typography.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: outline),
        ),
      ),
      dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 22),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? CampusColors.navy800
            : scheme.surfaceContainerHighest.withValues(alpha: 0.75),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        hintStyle: typography.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
        ),
        labelStyle: typography.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        floatingLabelStyle: typography.bodySmall?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w600,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(fieldRadius),
          borderSide: BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(fieldRadius),
          borderSide: BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(fieldRadius),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(fieldRadius),
          borderSide: BorderSide(color: scheme.error, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(fieldRadius),
          borderSide: BorderSide(color: scheme.error, width: 1.6),
        ),
        errorStyle: typography.bodySmall?.copyWith(color: scheme.error),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 48)),
          textStyle: WidgetStatePropertyAll<TextStyle>(
            typography.labelLarge ?? const TextStyle(),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(buttonRadius),
            ),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 48)),
          side: WidgetStatePropertyAll<BorderSide>(BorderSide(color: outline)),
          textStyle: WidgetStatePropertyAll<TextStyle>(
            typography.labelLarge ?? const TextStyle(),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(buttonRadius),
            ),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 44)),
          textStyle: WidgetStatePropertyAll<TextStyle>(
            typography.labelLarge ?? const TextStyle(),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(buttonRadius),
            ),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? CampusColors.navy900 : CampusColors.white,
        elevation: 0,
        height: 68,
        indicatorColor: scheme.primary.withValues(alpha: isDark ? 0.26 : 0.14),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
          (states) => states.contains(WidgetState.selected)
              ? typography.labelMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                )
              : typography.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
        ),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: scheme.primary.withValues(alpha: isDark ? 0.26 : 0.14),
        labelType: NavigationRailLabelType.all,
        selectedLabelTextStyle: typography.labelMedium?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: typography.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        selectedIconTheme: IconThemeData(color: scheme.primary, size: 24),
        unselectedIconTheme: IconThemeData(
          color: scheme.onSurfaceVariant,
          size: 24,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? CampusColors.navy700 : CampusColors.ink,
        contentTextStyle: typography.bodyMedium?.copyWith(
          color: CampusColors.white,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? CampusColors.navy700 : CampusColors.ink,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: typography.bodySmall?.copyWith(color: CampusColors.white),
      ),
    );
  }

  static ColorScheme _scheme(bool isDark) {
    if (isDark) {
      return const ColorScheme.dark(
        primary: CampusColors.electricPurple,
        onPrimary: CampusColors.white,
        primaryContainer: CampusColors.electricPurpleDark,
        onPrimaryContainer: CampusColors.electricPurpleLight,
        secondary: CampusColors.royalBlue,
        onSecondary: CampusColors.white,
        secondaryContainer: Color(0xFF1E3A8A),
        onSecondaryContainer: CampusColors.royalBlueLight,
        tertiary: CampusColors.info,
        onTertiary: CampusColors.darkNavy,
        error: CampusColors.error,
        onError: CampusColors.white,
        surface: CampusColors.navy800,
        onSurface: Color(0xFFE7EAF3),
        onSurfaceVariant: Color(0xFFA5AEC3),
        surfaceContainerHighest: CampusColors.navy700,
        outline: CampusColors.navy600,
        outlineVariant: CampusColors.navy700,
        shadow: Colors.black,
      );
    }
    return const ColorScheme.light(
      primary: CampusColors.electricPurple,
      primaryContainer: CampusColors.mist,
      onPrimaryContainer: CampusColors.electricPurpleDark,
      secondary: CampusColors.royalBlue,
      onSecondary: CampusColors.white,
      secondaryContainer: Color(0xFFDBEAFE),
      onSecondaryContainer: Color(0xFF1E3A8A),
      tertiary: Color(0xFF0EA5E9),
      onTertiary: CampusColors.white,
      error: CampusColors.error,
      onSurface: CampusColors.ink,
      onSurfaceVariant: CampusColors.slate,
      surfaceContainerHighest: CampusColors.mist,
      outline: Color(0xFFCBD5E1),
      outlineVariant: Color(0xFFE2E8F0),
      shadow: Color(0x1A0B1020),
    );
  }
}
