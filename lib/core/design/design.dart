/// نقطه‌ی ورود سیستم طراحی برنامه.
///
/// با یک ایمپورت از این فایل، همه‌ی توکن‌های طراحی در دسترس هستند:
/// - app_palette.dart     پالت خام رنگ‌ها (blue1..blue10 و ...)
/// - app_colors.dart      توکن‌های معنایی رنگ برای روز و شب
/// - app_typography.dart  مقیاس نوشته‌ها (t1..t10) و خانواده‌ی فونت
/// - app_shadows.dart     سایه‌ها
/// - ../theme/app_spacing.dart  فاصله‌ها (s1..s10)
/// - ../theme/app_radius.dart   شعاع گوشه‌ها (r1..r7)
/// - app_theme_controller.dart  انتخاب حالت روز و شب
/// - design_context.dart        دسترسی به context.colors
///
/// ویجت‌ها باید فقط از این فایل‌ها مقدار بگیرند و مقدار ثابت ننویسند.
library;

export '../theme/app_radius.dart';
export '../theme/app_spacing.dart';
export 'app_colors.dart';
export 'app_palette.dart';
export 'app_shadows.dart';
export 'app_theme_controller.dart';
export 'app_typography.dart';
export 'design_context.dart';
