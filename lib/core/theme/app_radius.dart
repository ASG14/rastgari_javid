import 'package:flutter/material.dart';

/// شعاع گوشه‌های استاندارد برنامه: r1 (کم) تا r7 (خیلی گرد).
///
/// همه‌ی مقادیر const هستند تا در ویجت‌های const هم قابل استفاده باشند.
abstract final class AppRadius {
  static const double r1 = 4;
  static const double r2 = 8;
  static const double r3 = 12;
  static const double r4 = 16;
  static const double r5 = 20;
  static const double r6 = 24;
  static const double r7 = 32;
  static const double rFull = 999;

  static const BorderRadius r1All = BorderRadius.all(Radius.circular(r1));
  static const BorderRadius r2All = BorderRadius.all(Radius.circular(r2));
  static const BorderRadius r3All = BorderRadius.all(Radius.circular(r3));
  static const BorderRadius r4All = BorderRadius.all(Radius.circular(r4));
  static const BorderRadius r5All = BorderRadius.all(Radius.circular(r5));
  static const BorderRadius r6All = BorderRadius.all(Radius.circular(r6));
  static const BorderRadius r7All = BorderRadius.all(Radius.circular(r7));
  static const BorderRadius fullAll = BorderRadius.all(Radius.circular(rFull));

  // نام‌های قدیمی برای سازگاری.
  static const double sm = r3;
  static const double md = r4;
  static const double lg = r5;
  static const double xl = r6;
  static const double xxl = r7;

  static const BorderRadius smAll = r3All;
  static const BorderRadius mdAll = r4All;
  static const BorderRadius lgAll = r5All;
  static const BorderRadius xlAll = r6All;
  static const BorderRadius xxlAll = r7All;
}
