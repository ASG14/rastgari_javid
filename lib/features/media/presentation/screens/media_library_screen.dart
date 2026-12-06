import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

/// کتابخانه‌ی رسانه‌ای مؤسسه.
///
/// فعلاً فقط ساختار و پیام خالی را نمایش می‌دهد. محتوای واقعی در مرحله‌ی
/// بعدی و پس از آماده‌شدن مدل‌ها و اتصال به Backend اضافه می‌شود.
class MediaLibraryScreen extends StatelessWidget {
  const MediaLibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.video_library_outlined,
                size: 56,
                color: colors.primary,
              ),
              const SizedBox(height: AppSpacing.s5),
              Text(
                'کتابخانه رسانه‌ای',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: AppSpacing.s3),
              Text(
                'پادکست‌ها و ویدیوکست‌های مؤسسه به‌زودی در این بخش نمایش داده می‌شوند.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.8,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
