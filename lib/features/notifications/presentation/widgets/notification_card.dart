import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

import '../../models/notification_item.dart';

class NotificationCard extends StatelessWidget {
  const NotificationCard({
    super.key,
    required this.notification,
    required this.time,
    this.isFollowRequestProcessing = false,
    this.followRequestResult,
    this.onAcceptFollowRequest,
    this.onRejectFollowRequest,
    this.onActorTap,
    this.onTap,
  });

  final NotificationItem notification;
  final String time;

  final bool isFollowRequestProcessing;
  final String? followRequestResult;

  final VoidCallback? onAcceptFollowRequest;
  final VoidCallback? onRejectFollowRequest;

  /// کلیک روی نام و یوزرنیم ارسال‌کننده؛ به پروفایل او می‌رود.
  final VoidCallback? onActorTap;

  /// کلیک روی کل کارت؛ به نوشته یا دیدگاه مرتبط با اعلان می‌رود.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final followRequestId = switch (notification) {
      FollowRequestNotification(:final followRequestId) => followRequestId,
      _ => null,
    };

    final showFollowActions =
        followRequestId != null && followRequestResult == null;

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s5,
        vertical: AppSpacing.s3,
      ),
      leading: CircleAvatar(
        backgroundColor: notification.isRead
            ? colors.surfaceContainerHighest
            : colors.primaryContainer,
        child: Icon(
          notification.icon,
          color: notification.isRead ? colors.onSurfaceVariant : colors.primary,
        ),
      ),
      title: _buildTitle(theme, colors),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (notification.contentPreview != null) ...[
            const SizedBox(height: AppSpacing.s3),
            Text(
              notification.contentPreview!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.s3),
          Text(
            time,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (showFollowActions) ...[
            const SizedBox(height: AppSpacing.s4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: isFollowRequestProcessing
                      ? null
                      : onAcceptFollowRequest,
                  icon: const Icon(Icons.check_circle_outline, size: 18),
                  label: const Text('تأیید درخواست'),
                ),
                OutlinedButton.icon(
                  onPressed: isFollowRequestProcessing
                      ? null
                      : onRejectFollowRequest,
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('رد درخواست'),
                ),
                if (isFollowRequestProcessing)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.s3),
                    child: SizedBox(
                      width: AppSpacing.s6,
                      height: AppSpacing.s6,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
              ],
            ),
          ],
          if (followRequestResult != null) ...[
            const SizedBox(height: AppSpacing.s3),
            Text(
              followRequestResult!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      trailing: notification.isRead
          ? null
          : Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
              ),
            ),
    );
  }

  Widget _buildTitle(ThemeData theme, ColorScheme colors) {
    final baseStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: notification.isRead ? FontWeight.normal : FontWeight.w700,
    );

    if (onActorTap == null) {
      return Text(notification.message, style: baseStyle);
    }

    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: GestureDetector(
              onTap: onActorTap,
              child: Text(
                notification.actorName,
                style: baseStyle?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          TextSpan(text: notification.messageBody),
        ],
      ),
    );
  }
}
