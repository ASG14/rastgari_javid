import 'package:flutter/material.dart';

import '../design/app_colors.dart';
import '../design/app_typography.dart';
import 'app_radius.dart';

/// ساخت ThemeData روز و شب از توکن‌های طراحی.
///
/// هیچ رنگ یا فونتی اینجا مستقیم نوشته نمی‌شود؛ همه از AppColors و AppTypography می‌آیند.
abstract final class AppTheme {
  static ThemeData light() => _build(AppColors.light, Brightness.light);

  static ThemeData dark() => _build(AppColors.dark, Brightness.dark);

  static ThemeData _build(AppColors c, Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.primaryContainer,
      onPrimaryContainer: c.onPrimaryContainer,
      secondary: c.primary,
      onSecondary: c.onPrimary,
      secondaryContainer: c.secondaryContainer,
      onSecondaryContainer: c.onSecondaryContainer,
      error: c.error,
      onError: c.onError,
      surface: c.surface,
      onSurface: c.textPrimary,
      outline: c.borderStrong,
      outlineVariant: c.border,
    );

    final textTheme = TextTheme(
      displayLarge: AppTypography.t1.copyWith(color: c.textPrimary),
      headlineMedium: AppTypography.t3.copyWith(color: c.textPrimary),
      titleLarge: AppTypography.t4.copyWith(color: c.textPrimary),
      titleMedium: AppTypography.t5.copyWith(color: c.textPrimary),
      titleSmall: AppTypography.t8.copyWith(color: c.textPrimary),
      bodyLarge: AppTypography.t6.copyWith(color: c.textPrimary),
      bodyMedium: AppTypography.t7.copyWith(color: c.textPrimary),
      bodySmall: AppTypography.t9.copyWith(color: c.textSecondary),
      labelLarge: AppTypography.t8.copyWith(color: c.textPrimary),
      labelMedium: AppTypography.t9.copyWith(color: c.textSecondary),
      labelSmall: AppTypography.t10.copyWith(color: c.textTertiary),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.background,
      canvasColor: c.surface,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: c.background,
        foregroundColor: c.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: AppTypography.t5.copyWith(color: c.textPrimary),
      ),
      dividerColor: c.border,
      inputDecorationTheme: InputDecorationTheme(
        alignLabelWithHint: true,
        filled: true,
        fillColor: c.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.r4),
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.r4),
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.r4),
          borderSide: BorderSide(color: c.primary, width: 1.5),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[c],
    );
  }
}
