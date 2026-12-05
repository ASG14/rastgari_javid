import 'package:flutter_test/flutter_test.dart';
import 'package:rastgari_javid/features/notifications/models/notification_item.dart';

void main() {
  test('comment notifications map to a comment target', () {
    final item = NotificationItem.fromJson({
      'id': 1,
      'type': 'post_comment',
      'post_id': 5,
      'comment_id': 7,
      'created_at': '2026-01-01T10:00:00Z',
      'read_at': null,
      'is_read': false,
      'actor': {'id': 2, 'username': 'ali', 'display_name': 'علی'},
      'content_preview': 'سلام',
    });

    expect(item, isA<PostCommentNotification>());
    expect(item.message, 'علی برای پست شما دیدگاهی نوشت.');
    expect(item.isRead, isFalse);

    final target = item.target;
    expect(target, isA<CommentTarget>());
    expect((target! as CommentTarget).postId, 5);
    expect((target as CommentTarget).commentId, 7);
  });

  test('like notification without post id has no target', () {
    final item = NotificationItem.fromJson({
      'id': 2,
      'type': 'post_like',
      'post_id': null,
      'created_at': '2026-01-01T10:00:00Z',
      'is_read': false,
      'actor': {'id': 3, 'username': 'sara'},
    });

    expect(item, isA<PostLikeNotification>());
    expect(item.target, isNull);
    expect(item.actorName, 'sara');
  });

  test('unknown types fall back safely and can be marked as read', () {
    final item = NotificationItem.fromJson({
      'id': 3,
      'type': 'future_type',
      'created_at': '2026-01-01T10:00:00Z',
      'is_read': false,
    });

    expect(item, isA<UnknownNotification>());
    expect(item.markAsRead(DateTime(2026)).isRead, isTrue);
  });
}
