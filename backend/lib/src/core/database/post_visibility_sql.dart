// ignore_for_file: lines_longer_than_80_chars

/// قوانین مشترک دیده‌شدن پست‌ها و حساب‌ها در کوئری‌های SQL.
///
/// هر کوئری که پست یا نویسنده‌ی آن را برمی‌گرداند باید از این توابع استفاده کند
/// تا قانون حریم خصوصی فقط در یک جا تعریف شود. نام‌های جدول با آرگومان‌ها
/// داده می‌شوند، و مقدار بیننده همیشه یک پارامتر نامگذاری‌شده است.
///
/// مثال: viewer = '@currentUserId'
abstract final class PostVisibilitySql {
  /// پست منتشرشده و نویسنده‌ی فعال و حذف‌نشده.
  static String publishedPostOfActiveAuthor({
    required String post,
    required String author,
  }) {
    return '''
      $post.status = 'published'
      AND $post.deleted_at IS NULL
      AND $author.status = 'active'
      AND $author.deleted_at IS NULL''';
  }

  /// پست برای بیننده قابل مشاهده است: مالک، یا عمومی با دسترسی، یا دنبال‌کننده‌ها.
  static String visibleToViewer({
    required String post,
    required String author,
    required String viewer,
  }) {
    return '''
      (
        $post.user_id = CAST($viewer AS BIGINT)
        OR (
          $post.visibility = 'public'
          AND (
            $author.is_private = FALSE
            OR EXISTS (
              SELECT 1
              FROM public.user_follows AS uf
              WHERE uf.follower_user_id = CAST($viewer AS BIGINT)
                AND uf.following_user_id = $author.id
            )
          )
        )
        OR (
          $post.visibility = 'followers'
          AND EXISTS (
            SELECT 1
            FROM public.user_follows AS uf
            WHERE uf.follower_user_id = CAST($viewer AS BIGINT)
              AND uf.following_user_id = $author.id
          )
        )
      )''';
  }

  /// بیننده و نویسنده یکدیگر را مسدود نکرده‌اند.
  ///
  /// اگر [viewerMayBeNull] باشد، بیننده‌ی ناشناس هم مجاز است.
  static String notBlockedBetween({
    required String author,
    required String viewer,
    bool viewerMayBeNull = false,
  }) {
    final guard = viewerMayBeNull ? 'CAST($viewer AS BIGINT) IS NULL OR ' : '';

    return '''
      (
        $guard NOT EXISTS (
          SELECT 1
          FROM public.user_blocks AS b
          WHERE (
            b.blocker_user_id = CAST($viewer AS BIGINT)
            AND b.blocked_user_id = $author.id
          )
          OR (
            b.blocker_user_id = $author.id
            AND b.blocked_user_id = CAST($viewer AS BIGINT)
          )
        )
      )''';
  }
}
