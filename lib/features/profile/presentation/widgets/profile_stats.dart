import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

class ProfileStats extends StatelessWidget {
  const ProfileStats({
    super.key,
    required this.postsCount,
    required this.followersCount,
    required this.followingCount,
    required this.memorialProfilesCount,
    this.isLoading = false,
    this.error,
    this.onRetry,
    this.onFollowersTap,
    this.onFollowingTap,
  });

  final int postsCount;
  final int followersCount;
  final int followingCount;
  final int memorialProfilesCount;

  final bool isLoading;
  final String? error;
  final VoidCallback? onRetry;

  final VoidCallback? onFollowersTap;
  final VoidCallback? onFollowingTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.s5),
        child: Center(
          child: SizedBox(
            width: AppSpacing.s6,
            height: AppSpacing.s6,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s3),
        child: Center(
          child: TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('دریافت آمار ناموفق بود؛ تلاش دوباره'),
          ),
        ),
      );
    }

    final stats = [
      (label: 'پست‌ها', count: postsCount, onTap: null as VoidCallback?),
      (label: 'دنبال‌کننده', count: followersCount, onTap: onFollowersTap),
      (label: 'دنبال‌شونده', count: followingCount, onTap: onFollowingTap),
      (
        label: 'عزیزان آسمانی',
        count: memorialProfilesCount,
        onTap: null as VoidCallback?,
      ),
    ];

    return Row(
      children: [
        for (final stat in stats)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s1),
              child: Material(
                color: AppColors.transparent,
                child: InkWell(
                  onTap: stat.onTap,
                  borderRadius: AppRadius.r3All,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.s2,
                      horizontal: AppSpacing.s1,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          stat.count.toString(),
                          textDirection: TextDirection.ltr,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s2),
                        Text(
                          stat.label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
