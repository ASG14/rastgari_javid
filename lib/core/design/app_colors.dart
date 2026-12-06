import 'package:flutter/material.dart';

import 'app_palette.dart';

/// توکن‌های معنایی رنگ؛ هر ویجت بر اساس نقش رنگ (نه نام رنگ) انتخاب می‌کند.
///
/// مثال: به‌جای Colors.blue از colors.primary استفاده کنید.
/// این کلاس به‌عنوان ThemeExtension در تم ثبت می‌شود، پس حالت روز و شب
/// با همین توکن‌ها کار می‌کند.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.success,
    required this.warning,
    required this.error,
    required this.onError,
    required this.shadow,
  });

  /// پالت روز.
  static const AppColors light = AppColors(
    primary: AppPalette.blue7,
    onPrimary: AppPalette.white,
    primaryContainer: AppPalette.blue2,
    onPrimaryContainer: AppPalette.blue10,
    secondaryContainer: AppPalette.slate3,
    onSecondaryContainer: AppPalette.slate8,
    background: AppPalette.slate1,
    surface: AppPalette.white,
    surfaceMuted: AppPalette.slate2,
    border: AppPalette.slate3,
    borderStrong: AppPalette.slate4,
    textPrimary: AppPalette.slate9,
    textSecondary: AppPalette.slate6,
    textTertiary: AppPalette.slate5,
    success: AppPalette.green7,
    warning: AppPalette.amber7,
    error: AppPalette.red7,
    onError: AppPalette.white,
    shadow: AppPalette.shadowLight,
  );

  /// پالت شب.
  static const AppColors dark = AppColors(
    primary: AppPalette.blue5,
    onPrimary: AppPalette.blue10,
    primaryContainer: AppPalette.blue9,
    onPrimaryContainer: AppPalette.blue2,
    secondaryContainer: AppPalette.slate8,
    onSecondaryContainer: AppPalette.slate2,
    background: AppPalette.slate10,
    surface: AppPalette.slate9,
    surfaceMuted: AppPalette.slate8,
    border: AppPalette.slate8,
    borderStrong: AppPalette.slate7,
    textPrimary: AppPalette.slate2,
    textSecondary: AppPalette.slate5,
    textTertiary: AppPalette.slate6,
    success: AppPalette.green5,
    warning: AppPalette.amber5,
    error: AppPalette.red5,
    onError: AppPalette.slate10,
    shadow: AppPalette.shadowDark,
  );

  /// رنگ شفاف برای Material و InkWell.
  static const Color transparent = AppPalette.transparent;

  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondaryContainer;
  final Color onSecondaryContainer;
  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color success;
  final Color warning;
  final Color error;
  final Color onError;

  /// رنگ سایه‌ها؛ در حالت شب تیره‌تر است.
  final Color shadow;

  @override
  AppColors copyWith({
    Color? primary,
    Color? onPrimary,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? secondaryContainer,
    Color? onSecondaryContainer,
    Color? background,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? success,
    Color? warning,
    Color? error,
    Color? onError,
    Color? shadow,
  }) {
    return AppColors(
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      secondaryContainer: secondaryContainer ?? this.secondaryContainer,
      onSecondaryContainer: onSecondaryContainer ?? this.onSecondaryContainer,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      onError: onError ?? this.onError,
      shadow: shadow ?? this.shadow,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;

    return AppColors(
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primaryContainer: Color.lerp(
        primaryContainer,
        other.primaryContainer,
        t,
      )!,
      onPrimaryContainer: Color.lerp(
        onPrimaryContainer,
        other.onPrimaryContainer,
        t,
      )!,
      secondaryContainer: Color.lerp(
        secondaryContainer,
        other.secondaryContainer,
        t,
      )!,
      onSecondaryContainer: Color.lerp(
        onSecondaryContainer,
        other.onSecondaryContainer,
        t,
      )!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      onError: Color.lerp(onError, other.onError, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
    );
  }
}
