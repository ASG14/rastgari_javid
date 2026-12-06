/// نقطه‌ی ورود سیستم طراحی برنامه.
///
/// ساختار:
/// - app_palette.dart     پالت خام رنگ‌ها (blue1..blue10 و ...)
/// - app_colors.dart      توکن‌های معنایی رنگ برای روز و شب
/// - app_typography.dart  مقیاس نوشته‌ها (t1..t10) و خانواده‌ی فونت
/// - app_shadows.dart     سایه‌ها
/// - ../theme/app_spacing.dart  فاصله‌ها (s1..s10)
/// - ../theme/app_radius.dart   شعاع گوشه‌ها (r1..r7)
/// - ../theme/app_theme.dart    ساخت ThemeData روز و شب از توکن‌ها
/// - app_theme_controller.dart  انتخاب حالت روز و شب
///
/// ویجت‌ها باید فقط از این فایل‌ها مقدار بگیرند و مقدار ثابت (hardcoded) ننویسند.
library;

export 'app_colors.dart';
export 'app_palette.dart';
export 'app_shadows.dart';
export 'app_theme_controller.dart';
export 'app_typography.dart';
export 'design_context.dart';