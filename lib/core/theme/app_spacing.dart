/// فاصله‌های استاندارد برنامه: s1 (کوچک‌ترین) تا s10 (بزرگ‌ترین).
///
/// مقدار هر کدام به پیکسل: s1=2، s2=4، s3=8، s4=12، s5=16، s6=20، s7=24، s8=28، s9=32، s10=40.
/// برای تغییر تراکم کل برنامه، فقط همین مقادیر عوض می‌شوند.
abstract final class AppSpacing {
  static const double s1 = 2;
  static const double s2 = 4;
  static const double s3 = 8;
  static const double s4 = 12;
  static const double s5 = 16;
  static const double s6 = 20;
  static const double s7 = 24;
  static const double s8 = 28;
  static const double s9 = 32;
  static const double s10 = 40;

  // نام‌های قدیمی برای سازگاری؛ کد جدید از s1..s10 استفاده کند.
  static const double xs = s2;
  static const double sm = s3;
  static const double md = s4;
  static const double lg = s5;
  static const double xl = s6;
  static const double xxl = s8;
}
