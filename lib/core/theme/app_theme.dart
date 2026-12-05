import 'package:flutter/material.dart';

/// تم اصلی برنامه. همه‌ی تنظیمات ظاهری سراسری فقط از اینجا تعریف می‌شوند.
abstract final class AppTheme {
  static const Color _seed = Colors.blue;
  static const Color _scaffold = Color(0xFFF8FAFC);

  static ThemeData light() {
    return ThemeData(
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _seed,
        brightness: Brightness.light,
      ),
      useMaterial3: true,
      scaffoldBackgroundColor: _scaffold,
      inputDecorationTheme: const InputDecorationTheme(
        alignLabelWithHint: true,
      ),
    );
  }
}
