import 'package:flutter/material.dart';

// ---------------------------------------------------------------------------
// مقصد کلیک
// ---------------------------------------------------------------------------

/// مقصدی که کلیک روی یک اعلان به آن می‌رسد.
///
/// مدل فقط «کجا» را مشخص می‌کند؛ «چگونه رفتن» (push، تب، هدایت به صفحه‌ی
/// دیدگاه و ...) بر عهده‌ی لایه‌ی نمایش است.
sealed class NotificationTarget {
  const NotificationTarget();
}

final class PostTarget extends NotificationTarget {
  const PostTarget({required this.postId});

  final int postId;
}

final class CommentTarget extends NotificationTarget {
  const CommentTarget({required this.postId, required this.commentId});

  final int postId;
  final int commentId;
}

// ---------------------------------------------------------------------------
// قابلیت‌های مشترک بین نوع‌های اعلان
// ---------------------------------------------------------------------------

/// اعلان‌هایی که به یک پست مرتبط‌اند.
abstract interface class PostRelated {
  int? get postId;
}

/// اعلان‌هایی که به یک دیدگاه یا پاسخ مرتبط‌اند.
abstract interface class CommentRelated implements PostRelated {
  int? get commentId;
}

// ---------------------------------------------------------------------------
// فیلدهای مشترک همه‌ی اعلان‌ها
// ---------------------------------------------------------------------------

final class NotificationCore {
  const NotificationCore({
    required this.id,
    required this.createdAt,
    required this.isRead,
    this.readAt,
    this.actorId,
    this.actorUsername,
    this.actorDisplayName,
    this.contentPreview,
  });

  final String id;
  final DateTime createdAt;
  final bool isRead;
  final DateTime? readAt;
  final int? actorId;
  final String? actorUsername;
  final String? actorDisplayName;
  final String? contentPreview;

  String get actorName {
    final displayName = actorDisplayName?.trim();

    if (displayName != null && displayName.isNotEmpty) {
      return displayName;
    }

    final username = actorUsername?.trim();

    if (username != null && username.isNotEmpty) {
      return username;
    }

    return 'یک کاربر';
  }

  NotificationCore markAsRead(DateTime at) {
    return NotificationCore(
      id: id,
      createdAt: createdAt,
      isRead: true,
      readAt: at,
      actorId: actorId,
      actorUsername: actorUsername,
      actorDisplayName: actorDisplayName,
      contentPreview: contentPreview,
    );
  }
}

// ---------------------------------------------------------------------------
// کلاس پایه‌ی sealed
// ---------------------------------------------------------------------------

/// پایه‌ی همه‌ی اعلان‌ها.
///
/// چون کلاس sealed است، هر `switch` روی آن باید همه‌ی نوع‌ها را پوشش دهد.
/// با اضافه‌شدن نوع جدید، کامپایلر محل‌هایی که باید به‌روز شوند را نشان می‌دهد.
sealed class NotificationItem {
  const NotificationItem(this.core);

  final NotificationCore core;

  /// متن توضیحی اعلان بعد از نام ارسال‌کننده.
  String get messageBody;

  /// آیکن نمایش‌داده‌شده برای این نوع اعلان.
  IconData get icon;

  /// مقصد کلیک روی اعلان. null یعنی این اعلان قابل کلیک نیست.
  NotificationTarget? get target => null;

  /// ساخت نسخه‌ی جدید از همین نوع با هسته‌ی جدید؛ برای علامت‌گذاری به‌عنوان خوانده‌شده.
  NotificationItem withCore(NotificationCore core);

  NotificationItem markAsRead(DateTime at) => withCore(core.markAsRead(at));

  String get id => core.id;
  DateTime get createdAt => core.createdAt;
  bool get isRead => core.isRead;
  int? get actorId => core.actorId;
  String get actorName => core.actorName;
  String? get contentPreview => core.contentPreview;

  String get message => '$actorName$messageBody';

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    final actorValue = json['actor'];

    final actor = actorValue is Map
        ? Map<String, dynamic>.from(actorValue)
        : <String, dynamic>{};

    final id = _stringValue(json['id']);
    final type = _stringValue(json['type'] ?? json['notification_type']);
    final createdAt = DateTime.tryParse(_stringValue(json['created_at']));

    if (id.isEmpty) {
      throw const FormatException('شناسه اعلان در پاسخ سرور وجود ندارد.');
    }

    if (type.isEmpty) {
      throw const FormatException('نوع اعلان در پاسخ سرور وجود ندارد.');
    }

    if (createdAt == null) {
      throw const FormatException('زمان ایجاد اعلان در پاسخ سرور معتبر نیست.');
    }

    final readAtValue = json['read_at'];

    final readAt = readAtValue == null
        ? null
        : DateTime.tryParse(_stringValue(readAtValue));

    final core = NotificationCore(
      id: id,
      createdAt: createdAt,
      isRead: _boolValue(json['is_read']) || readAt != null,
      readAt: readAt,
      actorId: _intValue(actor['id'] ?? json['actor_id']),
      actorUsername: _nullableString(
        actor['username'] ?? json['actor_username'],
      ),
      actorDisplayName: _nullableString(
        actor['display_name'] ?? json['actor_display_name'],
      ),
      contentPreview: _nullableString(json['content_preview']),
    );

    final postId = _intValue(json['post_id']);
    final commentId = _intValue(json['comment_id']);
    final followRequestId = _intValue(json['follow_request_id']);

    return switch (type) {
      'user_follow' => FollowNotification(core),
      'follow_request' => FollowRequestNotification(
        core,
        followRequestId: followRequestId,
      ),
      'follow_request_accepted' => FollowRequestAcceptedNotification(core),
      'post_like' => PostLikeNotification(core, postId: postId),
      'post_comment' => PostCommentNotification(
        core,
        postId: postId,
        commentId: commentId,
      ),
      'comment_reply' => CommentReplyNotification(
        core,
        postId: postId,
        commentId: commentId,
      ),
      _ => UnknownNotification(core, rawType: type),
    };
  }

  static String _stringValue(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  static String? _nullableString(dynamic value) {
    if (value == null) return null;

    final result = value.toString();

    return result.isEmpty ? null : result;
  }

  static int? _intValue(dynamic value) {
    if (value is int) return value;
    if (value is BigInt) return value.toInt();
    if (value is num) return value.toInt();

    if (value is String) {
      return int.tryParse(value);
    }

    return null;
  }

  static bool _boolValue(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;

    if (value is String) {
      return value.toLowerCase() == 'true' || value == '1';
    }

    return false;
  }
}

/// ساخت مقصد نوشته؛ اگر شناسه‌ی پست موجود نباشد، null برمی‌گرداند.
PostTarget? _postTarget(int? postId) {
  if (postId == null) return null;

  return PostTarget(postId: postId);
}

// ---------------------------------------------------------------------------
// نوع‌های مشخص اعلان
// ---------------------------------------------------------------------------

final class FollowNotification extends NotificationItem {
  const FollowNotification(super.core);

  @override
  String get messageBody => ' شما را دنبال کرد.';

  @override
  IconData get icon => Icons.person_add_alt_1_outlined;

  @override
  NotificationItem withCore(NotificationCore core) =>
      FollowNotification(core);
}

final class FollowRequestNotification extends NotificationItem {
  const FollowRequestNotification(super.core, {this.followRequestId});

  /// فقط برای درخواست‌های در انتظار مقدار دارد.
  final int? followRequestId;

  @override
  String get messageBody => ' درخواست دنبال‌کردن شما را فرستاد.';

  @override
  IconData get icon => Icons.person_add_outlined;

  @override
  NotificationItem withCore(NotificationCore core) =>
      FollowRequestNotification(core, followRequestId: followRequestId);
}

final class FollowRequestAcceptedNotification extends NotificationItem {
  const FollowRequestAcceptedNotification(super.core);

  @override
  String get messageBody => ' درخواست دنبال‌کردن شما را پذیرفت.';

  @override
  IconData get icon => Icons.how_to_reg_outlined;

  @override
  NotificationItem withCore(NotificationCore core) =>
      FollowRequestAcceptedNotification(core);
}

final class PostLikeNotification extends NotificationItem
    implements PostRelated {
  const PostLikeNotification(super.core, {this.postId});

  @override
  final int? postId;

  @override
  String get messageBody => ' با پست شما همدلی کرد.';

  @override
  IconData get icon => Icons.favorite_outline;

  @override
  NotificationTarget? get target => _postTarget(postId);

  @override
  NotificationItem withCore(NotificationCore core) =>
      PostLikeNotification(core, postId: postId);
}

final class PostCommentNotification extends NotificationItem
    implements CommentRelated {
  const PostCommentNotification(super.core, {this.postId, this.commentId});

  @override
  final int? postId;

  @override
  final int? commentId;

  @override
  String get messageBody => ' برای پست شما دیدگاهی نوشت.';

  @override
  IconData get icon => Icons.mode_comment_outlined;

  @override
  NotificationTarget? get target => _commentTarget(postId, commentId);

  @override
  NotificationItem withCore(NotificationCore core) =>
      PostCommentNotification(core, postId: postId, commentId: commentId);
}

final class CommentReplyNotification extends NotificationItem
    implements CommentRelated {
  const CommentReplyNotification(super.core, {this.postId, this.commentId});

  @override
  final int? postId;

  @override
  final int? commentId;

  @override
  String get messageBody => ' به دیدگاه شما پاسخ داد.';

  @override
  IconData get icon => Icons.reply_rounded;

  @override
  NotificationTarget? get target => _commentTarget(postId, commentId);

  @override
  NotificationItem withCore(NotificationCore core) =>
      CommentReplyNotification(core, postId: postId, commentId: commentId);
}

/// نوع‌های ناشناخته‌ی سرور؛ برنامه با آن‌ها خراب نمی‌شود.
final class UnknownNotification extends NotificationItem {
  const UnknownNotification(super.core, {required this.rawType});

  final String rawType;

  @override
  String get messageBody => ' اعلان جدیدی برای شما فرستاد.';

  @override
  IconData get icon => Icons.notifications_outlined;

  @override
  NotificationItem withCore(NotificationCore core) =>
      UnknownNotification(core, rawType: rawType);
}

/// مقصد دیدگاه: اگر هم پست و هم دیدگاه موجود باشند، به خود دیدگاه می‌رود؛
/// در غیر این صورت به پست.
NotificationTarget? _commentTarget(int? postId, int? commentId) {
  if (postId != null && commentId != null) {
    return CommentTarget(postId: postId, commentId: commentId);
  }

  return _postTarget(postId);
}
