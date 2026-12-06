import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';

import '../../../../app/navigation/app_navigation.dart';
import '../../../../core/ui/app_date_format.dart';
import '../../../auth/data/auth_repository.dart';
import '../../data/notification_repository.dart';
import '../../models/notification_item.dart';
import '../widgets/notification_card.dart';

enum _NotificationFilter { all, empathy, conversations, friends }

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.repository,
    required this.currentUserId,
    required this.authRepository,
  });

  final NotificationRepository repository;
  final int currentUserId;
  final AuthRepository authRepository;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<NotificationItem> _notifications = [];

  bool _isLoading = true;
  String? _errorMessage;

  _NotificationFilter _selectedFilter = _NotificationFilter.all;

  final Set<String> _processingFollowRequests = {};
  final Map<String, String> _followRequestResults = {};

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await widget.repository.getNotifications();

      final notifications = result.map(NotificationItem.fromJson).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

      if (!mounted) return;

      setState(() {
        _notifications = notifications;
        _isLoading = false;
      });

      if (notifications.any((item) => !item.isRead)) {
        try {
          await widget.repository.markAllAsRead();

          if (!mounted) return;

          final readAt = DateTime.now();

          setState(() {
            _notifications = _notifications.map((item) {
              if (item.isRead) return item;

              return item.markAsRead(readAt);
            }).toList();
          });
        } catch (_) {
          if (!mounted) return;

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'اعلان‌ها نمایش داده شدند، اما خوانده‌شدن آن‌ها ثبت نشد.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.toString();
        _isLoading = false;
      });
    }
  }

  void _openActorProfile(NotificationItem notification) {
    final actorId = notification.actorId;

    if (actorId == null || actorId < 1) return;

    AppNavigation.openUserProfile(
      context: context,
      targetUserId: actorId,
      currentUserId: widget.currentUserId,
      authRepository: widget.authRepository,
    );
  }

  /// اجرای مقصد اعلان. switch روی کلاس sealed باید همه‌ی مقصدها را پوشش دهد.
  void _openTarget(NotificationTarget target) {
    switch (target) {
      case PostTarget(:final postId):
        AppNavigation.openPost(
          context: context,
          postId: postId,
          authRepository: widget.authRepository,
        );

      case final CommentTarget commentTarget:
        _openCommentTarget(commentTarget);
    }
  }

  Future<void> _openCommentTarget(CommentTarget target) async {
    try {
      await AppNavigation.openCommentInPost(
        context: context,
        postId: target.postId,
        commentId: target.commentId,
        authRepository: widget.authRepository,
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('باز کردن دیدگاه ناموفق بود: $error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  /// پذیرش یا رد درخواست دنبال‌کردن.
  Future<void> _handleFollowRequest(
    NotificationItem notification, {
    required bool accept,
  }) async {
    final requestId = notification is FollowRequestNotification
        ? notification.followRequestId
        : null;

    if (requestId == null ||
        _processingFollowRequests.contains(notification.id) ||
        _followRequestResults.containsKey(notification.id)) {
      return;
    }

    setState(() {
      _processingFollowRequests.add(notification.id);
    });

    try {
      if (accept) {
        await widget.repository.acceptFollowRequest(requestId);
      } else {
        await widget.repository.rejectFollowRequest(requestId);
      }

      if (!mounted) return;

      setState(() {
        _processingFollowRequests.remove(notification.id);

        _followRequestResults[notification.id] = accept
            ? 'درخواست دنبال‌کردن پذیرفته شد.'
            : 'درخواست دنبال‌کردن رد شد.';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            accept
                ? 'درخواست با موفقیت پذیرفته شد.'
                : 'درخواست با موفقیت رد شد.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _processingFollowRequests.remove(notification.id);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('انجام عملیات ناموفق بود: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  List<NotificationItem> get _filteredNotifications {
    switch (_selectedFilter) {
      case _NotificationFilter.all:
        return _notifications;

      case _NotificationFilter.empathy:
        return _notifications
            .where((item) => item is PostLikeNotification)
            .toList();

      case _NotificationFilter.conversations:
        return _notifications
            .where(
              (item) =>
                  item is PostCommentNotification ||
                  item is CommentReplyNotification,
            )
            .toList();

      case _NotificationFilter.friends:
        return _notifications
            .where(
              (item) =>
                  item is FollowNotification ||
                  item is FollowRequestNotification ||
                  item is FollowRequestAcceptedNotification,
            )
            .toList();
    }
  }

  String _formatTime(DateTime date) => AppDateFormat.clock(date);

  String _dateLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final difference = today.difference(day).inDays;

    if (difference == 0) return 'امروز';
    if (difference == 1) return 'دیروز';

    final year = date.year.toString();
    final month = date.month.toString().padLeft(2, '0');
    final dayNumber = date.day.toString().padLeft(2, '0');

    return '$year/$month/$dayNumber';
  }

  Widget _buildFilters() {
    const filters = <(_NotificationFilter, String)>[
      (_NotificationFilter.all, 'همه'),
      (_NotificationFilter.empathy, 'همدلی‌ها'),
      (_NotificationFilter.conversations, 'گفتگوها'),
      (_NotificationFilter.friends, 'دوستی‌ها'),
    ];

    return SizedBox(
      height: 58,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s5,
          vertical: AppSpacing.s3,
        ),
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s3),
        itemBuilder: (context, index) {
          final (filter, label) = filters[index];

          return ChoiceChip(
            label: Text(label),
            selected: _selectedFilter == filter,
            onSelected: (_) {
              setState(() {
                _selectedFilter = filter;
              });
            },
          );
        },
      ),
    );
  }

  Widget _buildDateSeparator(String label) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s5,
        AppSpacing.s5,
        AppSpacing.s5,
        AppSpacing.s3,
      ),
      child: Row(
        children: [
          Expanded(
            child: Divider(
              color: theme.colorScheme.outlineVariant,
              thickness: 0.7,
              height: 1,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Divider(
              color: theme.colorScheme.outlineVariant,
              thickness: 0.7,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildNotificationItems(List<NotificationItem> notifications) {
    final items = <Widget>[];
    String? previousDateKey;

    for (final notification in notifications) {
      final date = notification.createdAt.toLocal();
      final dateKey = '${date.year}-${date.month}-${date.day}';
      final target = notification.target;

      if (dateKey != previousDateKey) {
        previousDateKey = dateKey;
        items.add(_buildDateSeparator(_dateLabel(date)));
      }

      items.add(
        NotificationCard(
          notification: notification,
          time: _formatTime(date),
          isFollowRequestProcessing: _processingFollowRequests.contains(
            notification.id,
          ),
          followRequestResult: _followRequestResults[notification.id],
          onAcceptFollowRequest: () {
            _handleFollowRequest(notification, accept: true);
          },
          onRejectFollowRequest: () {
            _handleFollowRequest(notification, accept: false);
          },
          onActorTap: notification.actorId == null
              ? null
              : () => _openActorProfile(notification),
          onTap: target == null ? null : () => _openTarget(target),
        ),
      );
    }

    return items;
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('اعلان‌ها')),
        body: Column(
          children: [
            _buildFilters(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadNotifications,
                child: _buildBody(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(
            height: 300,
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }

    if (_errorMessage != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.s7),
        children: [
          const SizedBox(height: 100),
          const Icon(Icons.cloud_off_outlined, size: 48),
          const SizedBox(height: AppSpacing.s5),
          const Text(
            'دریافت اعلان‌ها ناموفق بود.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.s3),
          Text(_errorMessage!, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.s5),
          Center(
            child: FilledButton.icon(
              onPressed: _loadNotifications,
              icon: const Icon(Icons.refresh),
              label: const Text('تلاش مجدد'),
            ),
          ),
        ],
      );
    }

    final notifications = _filteredNotifications;

    if (notifications.isEmpty) {
      final message = switch (_selectedFilter) {
        _NotificationFilter.all => 'اعلانی نداری.',
        _NotificationFilter.empathy => 'اعلان همدلی‌ای وجود ندارد.',
        _NotificationFilter.conversations => 'اعلان گفتگویی وجود ندارد.',
        _NotificationFilter.friends => 'اعلان مربوط به دوستی وجود ندارد.',
      };

      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.s7),
        children: [
          const SizedBox(height: 100),
          Icon(
            Icons.notifications_none_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: AppSpacing.s5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: AppSpacing.s5),
      children: _buildNotificationItems(notifications),
    );
  }
}
