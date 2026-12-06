import 'package:flutter/material.dart';

/// شعاع گوشه‌های استاندارد برنامه: r1 (کم) تا r7 (خیلی گرد).
abstract final class AppRadius {
  static const double r1 = 4;
  static const double r2 = 8;
  static const double r3 = 12;
  static const double r4 = 16;
  static const double r5 = 20;
  static const double r6 = 24;
  static const double r7 = 32;
  static const double rFull = 999;

  static BorderRadius get r1All => BorderRadius.circular(r1);
  static BorderRadius get r2All => BorderRadius.circular(r2);
  static BorderRadius get r3All => BorderRadius.circular(r3);
  static BorderRadius get r4All => BorderRadius.circular(r4);
  static BorderRadius get r5All => BorderRadius.circular(r5);
  static BorderRadius get r6All => BorderRadius.circular(r6);
  static BorderRadius get r7All => BorderRadius.circular(r7);
  static BorderRadius get fullAll => BorderRadius.circular(rFull);

  // نام‌های قدیمی برای سازگاری.
  static const double sm = r3;
  static const double md = r4;
  static const double lg = r5;
  static const double xl = r6;
  static const double xxl = r7;

  static BorderRadius get smAll => r3All;
  static BorderRadius get mdAll => r4All;
  static BorderRadius get lgAll => r5All;
  static BorderRadius get xlAll => r6All;
  static BorderRadius get xxlAll => r7All;
}
