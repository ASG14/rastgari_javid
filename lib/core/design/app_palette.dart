import 'package:flutter/material.dart';

/// پالت خام رنگ‌ها؛ مثل یک جعبه‌ی رنگ.
///
/// قاعده‌ی نام‌گذاری: هر رنگ یک شماره‌ی ۱ تا ۱۰ دارد که از روشن (۱) به تیره (۱۰) می‌رود.
/// ۱ = 50، ۲ = 100، ۳ = 200، ۴ = 300، ۵ = 400، ۶ = 500، ۷ = 600، ۸ = 700، ۹ = 800، ۱۰ = 900.
///
/// ویجت‌ها مستقیم از این کلاس استفاده نمی‌کنند؛ از توکن‌های معنایی AppColors استفاده کنند.
abstract final class AppPalette {
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color transparent = Color(0x00000000);
  static const Color shadowLight = Color(0x14000000);
  static const Color shadowDark = Color(0x66000000);

  // آبی (رنگ اصلی برند)
  static const Color blue1 = Color(0xFFEFF6FF);
  static const Color blue2 = Color(0xFFDBEAFE);
  static const Color blue3 = Color(0xFFBFDBFE);
  static const Color blue4 = Color(0xFF93C5FD);
  static const Color blue5 = Color(0xFF60A5FA);
  static const Color blue6 = Color(0xFF3B82F6);
  static const Color blue7 = Color(0xFF2563EB);
  static const Color blue8 = Color(0xFF1D4ED8);
  static const Color blue9 = Color(0xFF1E40AF);
  static const Color blue10 = Color(0xFF1E3A8A);

  // خاکستری مایل به آبی (رنگ‌های متن و سطح)
  static const Color slate1 = Color(0xFFF8FAFC);
  static const Color slate2 = Color(0xFFF1F5F9);
  static const Color slate3 = Color(0xFFE2E8F0);
  static const Color slate4 = Color(0xFFCBD5E1);
  static const Color slate5 = Color(0xFF94A3B8);
  static const Color slate6 = Color(0xFF64748B);
  static const Color slate7 = Color(0xFF475569);
  static const Color slate8 = Color(0xFF334155);
  static const Color slate9 = Color(0xFF1E293B);
  static const Color slate10 = Color(0xFF0F172A);

  // سبز (موفقیت)
  static const Color green1 = Color(0xFFF0FDF4);
  static const Color green2 = Color(0xFFDCFCE7);
  static const Color green3 = Color(0xFFBBF7D0);
  static const Color green4 = Color(0xFF86EFAC);
  static const Color green5 = Color(0xFF4ADE80);
  static const Color green6 = Color(0xFF22C55E);
  static const Color green7 = Color(0xFF16A34A);
  static const Color green8 = Color(0xFF15803D);
  static const Color green9 = Color(0xFF166534);
  static const Color green10 = Color(0xFF14532D);

  // قرمز (خطا)
  static const Color red1 = Color(0xFFFEF2F2);
  static const Color red2 = Color(0xFFFEE2E2);
  static const Color red3 = Color(0xFFFECACA);
  static const Color red4 = Color(0xFFFCA5A5);
  static const Color red5 = Color(0xFFF87171);
  static const Color red6 = Color(0xFFEF4444);
  static const Color red7 = Color(0xFFDC2626);
  static const Color red8 = Color(0xFFB91C1C);
  static const Color red9 = Color(0xFF991B1B);
  static const Color red10 = Color(0xFF7F1D1D);

  // کهربایی (هشدار)
  static const Color amber1 = Color(0xFFFFFBEB);
  static const Color amber2 = Color(0xFFFEF3C7);
  static const Color amber3 = Color(0xFFFDE68A);
  static const Color amber4 = Color(0xFFFCD34D);
  static const Color amber5 = Color(0xFFFBBF24);
  static const Color amber6 = Color(0xFFF59E0B);
  static const Color amber7 = Color(0xFFD97706);
  static const Color amber8 = Color(0xFFB45309);
  static const Color amber9 = Color(0xFF92400E);
  static const Color amber10 = Color(0xFF78350F);
}
