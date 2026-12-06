import 'package:flutter/material.dart';

/// خانواده‌ی فونت برنامه. برای تغییر فونت کل برنامه، فقط همین مقدار را عوض کنید.
/// null یعنی فونت پیش‌فرض سیستم.
abstract final class AppFonts {
  static const String? family = null;
}

/// مقیاس نوشته‌ها از t1 (بزرگ‌ترین) تا t10 (کوچک‌ترین).
///
/// رنگ نوشته‌ها در این کلاس تعریف نمی‌شود؛ از colors.textPrimary یا colors.textSecondary
/// با copyWith استفاده کنید تا با حالت روز و شب هماهنگ بماند.
abstract final class AppTypography {
  static const TextStyle t1 = TextStyle(
    fontFamily: AppFonts.family,
    fontSize: 32,
    fontWeight: FontWeight.w800,
    height: 1.25,
  );

  static const TextStyle t2 = TextStyle(
    fontFamily: AppFonts.family,
    fontSize: 28,
    fontWeight: FontWeight.w800,
    height: 1.3,
  );

  static const TextStyle t3 = TextStyle(
    fontFamily: AppFonts.family,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );

  static const TextStyle t4 = TextStyle(
    fontFamily: AppFonts.family,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.4,
  );

  static const TextStyle t5 = TextStyle(
    fontFamily: AppFonts.family,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    height: 1.4,
  );

  static const TextStyle t6 = TextStyle(
    fontFamily: AppFonts.family,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.6,
  );

  static const TextStyle t7 = TextStyle(
    fontFamily: AppFonts.family,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.8,
  );

  static const TextStyle t8 = TextStyle(
    fontFamily: AppFonts.family,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.5,
  );

  static const TextStyle t9 = TextStyle(
    fontFamily: AppFonts.family,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  static const TextStyle t10 = TextStyle(
    fontFamily: AppFonts.family,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );
}
