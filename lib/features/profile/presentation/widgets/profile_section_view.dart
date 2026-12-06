import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_state_view.dart';

/// نمای یکدست یک بخش پروفایل (پست‌ها، عزیزان آسمانی، رویدادها).
///
/// همه‌ی حالت‌های بارگذاری، خطا، خالی و فهرست را یک‌جا مدیریت می‌کند تا
/// هر بخش فقط داده‌ی خودش را به این ویجت بدهد.
/// خروجی همیشه یک ListView است تا اسکرول تودرتوی تب‌ها بدون تغییر کار کند.
class ProfileSectionView extends StatelessWidget {
  const ProfileSectionView({
    super.key,
    required this.storageKey,
    required this.isLoading,
    required this.isEmpty,
    required this.itemCount,
    required this.itemBuilder,
    this.errorMessage,
    this.onRetry,
    this.emptyIcon = Icons.inbox_outlined,
    this.emptyTitle = '',
    this.emptyMessage,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.separatorHeight = 0,
    this.footerBuilder,
    this.onNearEnd,
  });

  /// کلید ذخیره‌ی موقعیت اسکرول؛ برای هر بخش یکتا باشد.
  final String storageKey;

  final bool isLoading;

  /// وقتی فهرست خالی است و این مقدار دارد، حالت خطا نمایش داده می‌شود.
  final String? errorMessage;
  final VoidCallback? onRetry;

  /// وقتی true باشد و خطایی نباشد، حالت خالی نمایش داده می‌شود.
  final bool isEmpty;
  final IconData emptyIcon;
  final String emptyTitle;
  final String? emptyMessage;

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;

  final EdgeInsetsGeometry padding;
  final double separatorHeight;

  /// اگر مقدار داشته باشد، در انتهای فهرست نمایش داده می‌شود (مثلاً دکمه یا نشانگر بارگذاری).
  final WidgetBuilder? footerBuilder;

  /// وقتی کاربر نزدیک انتهای فهرست است، فراخوانی می‌شود (صفحه‌بندی خودکار).
  final VoidCallback? onNearEnd;

  static const double _stateHeight = 300;
  static const double _nearEndThreshold = 400;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return _stateList(
        'loading',
        const Center(child: CircularProgressIndicator()),
      );
    }

    if (isEmpty && errorMessage != null) {
      return _stateList(
        'error',
        AppStateView.error(message: errorMessage!, onRetry: onRetry),
      );
    }

    if (isEmpty) {
      return _stateList(
        'empty',
        AppStateView(icon: emptyIcon, title: emptyTitle, message: emptyMessage),
      );
    }

    final footer = footerBuilder;

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        final callback = onNearEnd;

        if (callback != null &&
            notification.metrics.axis == Axis.vertical &&
            notification.metrics.extentAfter < _nearEndThreshold) {
          callback();
        }

        return false;
      },
      child: ListView.separated(
        key: PageStorageKey<String>('$storageKey-content'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        itemCount: itemCount + (footer == null ? 0 : 1),
        separatorBuilder: (_, _) => SizedBox(height: separatorHeight),
        itemBuilder: (context, index) {
          if (index < itemCount) {
            return itemBuilder(context, index);
          }

          return footer!(context);
        },
      ),
    );
  }

  Widget _stateList(String name, Widget child) {
    return ListView(
      key: PageStorageKey<String>('$storageKey-$name'),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [SizedBox(height: _stateHeight, child: child)],
    );
  }
}

/// پایین فهرست پست‌ها: نشانگر بارگذاری، خطا با تلاش مجدد، یا دکمه‌ی بارگذاری بیشتر.
class ProfileLoadMoreFooter extends StatelessWidget {
  const ProfileLoadMoreFooter({
    super.key,
    required this.isLoading,
    required this.hasMore,
    this.errorMessage,
    this.onLoadMore,
    this.showLoadButton = false,
  });

  final bool isLoading;
  final bool hasMore;
  final String? errorMessage;
  final VoidCallback? onLoadMore;

  /// اگر true باشد و خطایی نباشد، به‌جای بارگذاری خودکار، دکمه نمایش داده می‌شود.
  final bool showLoadButton;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.s6),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
        child: Column(
          children: [
            Text(
              'دریافت نوشته‌های بعدی ناموفق بود.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
            TextButton.icon(
              onPressed: onLoadMore,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('تلاش دوباره'),
            ),
          ],
        ),
      );
    }

    if (showLoadButton && hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
        child: Center(
          child: OutlinedButton(
            onPressed: onLoadMore,
            child: const Text('بارگذاری نوشته‌های بیشتر'),
          ),
        ),
      );
    }

    return const SizedBox(height: AppSpacing.s6);
  }
}
