import 'package:flutter/material.dart';

import 'readable_error.dart';

/// نمایش یکدست پیام‌های کوتاه (SnackBar) در کل برنامه.
abstract final class AppSnackbar {
  /// نمایش یک پیام ساده. اگر پیام قبلی باشد، جایگزین آن می‌شود.
  static void show(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);

    if (messenger == null) return;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  /// نمایش خطا با پیشوند اختیاری، مثلاً «انجام عملیات ناموفق بود».
  static void showError(BuildContext context, Object error, {String? prefix}) {
    final details = readableErrorMessage(error);

    show(context, prefix == null ? details : '$prefix: $details');
  }
}
