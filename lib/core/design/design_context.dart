import 'package:flutter/material.dart';

import 'app_colors.dart';

/// دسترسی سریع به توکن‌های رنگ از BuildContext.
///
/// مثال: final colors = context.colors;
extension AppDesignContext on BuildContext {
  AppColors get colors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;
}
