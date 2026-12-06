import 'package:flutter/material.dart';

/// کنترل حالت روز و شب برای کل برنامه.
///
/// برای تغییر حالت از AppThemeController.setMode(ThemeMode.dark) استفاده کنید.
abstract final class AppThemeController {
  static final ValueNotifier<ThemeMode> mode = ValueNotifier<ThemeMode>(
    ThemeMode.light,
  );

  static void setMode(ThemeMode value) {
    mode.value = value;
  }
}
