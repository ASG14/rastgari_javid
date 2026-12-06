import 'package:flutter/material.dart';

import '../design/design.dart';
import 'readable_error.dart';

/// نمایش یکدست پیام‌های کوتاه (SnackBar) در کل برنامه.
///
/// رنگ‌ها از توکن‌های طراحی می‌آیند و با حالت روز و شب هماهنگ‌اند:
/// - show: پیام عادی
/// - showSuccess: پیام موفقیت (سبز)
/// - showError: پیام خطا (قرمز)، خطا به متن خوانا تبدیل می‌شود
abstract final class AppSnackbar {
  static void show(BuildContext context, String message) {
    _display(context, message);
  }

  static void showSuccess(BuildContext context, String message) {
    final colors = context.colors;

    _display(
      context,
      message,
      background: colors.success,
      foreground: colors.onError,
    );
  }

  /// نمایش خطا با پیشوند اختیاری، مثلاً «انجام عملیات ناموفق بود».
  static void showError(BuildContext context, Object error, {String? prefix}) {
    final colors = context.colors;
    final details = readableErrorMessage(error);

    _display(
      context,
      prefix == null ? details : '$prefix: $details',
      background: colors.error,
      foreground: colors.onError,
    );
  }

  static void _display(
    BuildContext context,
    String message, {
    Color? background,
    Color? foreground,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);

    if (messenger == null) return;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: foreground == null
                ? null
                : AppTypography.t7.copyWith(color: foreground),
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: background,
        ),
      );
  }
}
