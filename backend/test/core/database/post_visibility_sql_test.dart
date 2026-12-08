// ignore_for_file: lines_longer_than_80_chars

import 'package:backend/src/core/database/post_visibility_sql.dart';
import 'package:test/test.dart';

void main() {
  group('publishedPostOfActiveAuthor', () {
    test('requires a published post and an active, undeleted author', () {
      final sql = PostVisibilitySql.publishedPostOfActiveAuthor(
        post: 'p',
        author: 'u',
      );

      expect(sql, contains("p.status = 'published'"));
      expect(sql, contains('p.deleted_at IS NULL'));
      expect(sql, contains("u.status = 'active'"));
      expect(sql, contains('u.deleted_at IS NULL'));
    });
  });

  group('visibleToViewer', () {
    final sql = PostVisibilitySql.visibleToViewer(
      post: 'p',
      author: 'u',
      viewer: '@currentUserId',
    );

    test('lets the owner see their own posts', () {
      expect(sql, contains('p.user_id = CAST(@currentUserId AS BIGINT)'));
    });

    test('allows public posts of public accounts or followed accounts', () {
      expect(sql, contains("p.visibility = 'public'"));
      expect(sql, contains('u.is_private = FALSE'));
    });

    test('allows follower-only posts only for followers', () {
      expect(sql, contains("p.visibility = 'followers'"));
      expect(sql, contains('uf.following_user_id = u.id'));
    });

    test('uses the given table aliases and viewer parameter', () {
      final custom = PostVisibilitySql.visibleToViewer(
        post: 'post_alias',
        author: 'author_alias',
        viewer: '@viewer',
      );

      expect(custom, contains('post_alias.visibility'));
      expect(custom, contains('author_alias.is_private'));
      expect(custom, contains('CAST(@viewer AS BIGINT)'));
    });
  });

  group('notBlockedBetween', () {
    test('checks blocks in both directions', () {
      final sql = PostVisibilitySql.notBlockedBetween(
        author: 'u',
        viewer: '@currentUserId',
      );

      expect(
        sql,
        contains('b.blocker_user_id = CAST(@currentUserId AS BIGINT)'),
      );
      expect(sql, contains('b.blocked_user_id = u.id'));
      expect(sql, contains('b.blocker_user_id = u.id'));
      expect(sql, isNot(contains('IS NULL')));
    });

    test('allows an anonymous viewer when requested', () {
      final sql = PostVisibilitySql.notBlockedBetween(
        author: 'u',
        viewer: '@currentUserId',
        viewerMayBeNull: true,
      );

      expect(sql, contains('CAST(@currentUserId AS BIGINT) IS NULL OR'));
    });
  });
}
