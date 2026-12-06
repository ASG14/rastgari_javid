import '../../../core/network/api_client.dart';
import '../models/post.dart';
import '../models/post_feed_scope.dart';

class PostsRepository {
  PostsRepository({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// دریافت یک صفحه از پست‌های عمومی.
  Future<PostFeedPage> getPublicPosts({
    String? token,
    int limit = 20,
    String? cursor,
    PostFeedScope scope = PostFeedScope.all,
  }) async {
    final path = _buildPaginatedPath(
      '/posts',
      limit: limit,
      cursor: cursor,
      scope: scope.apiValue,
    );

    final response = await _apiClient.get(path, token: token);

    return _parsePostPage(response);
  }

  /// دریافت یک صفحه از پست‌های حساب کاربری فعلی.
  ///
  /// این Endpoint تمام پست‌های منتشرشده کاربر را،
  /// مستقل از سطح نمایش آن‌ها، دریافت می‌کند.
  Future<PostFeedPage> getOwnPosts({
    required String token,
    int limit = 20,
    String? cursor,
  }) async {
    if (token.isEmpty) {
      throw const ApiException(
        'برای دریافت پست‌های شخصی ابتدا وارد حساب کاربری شوید.',
        statusCode: 401,
      );
    }

    final path = _buildPaginatedPath(
      '/users/me/posts',
      limit: limit,
      cursor: cursor,
    );

    final response = await _apiClient.get(path, token: token);

    return _parsePostPage(response);
  }

  /// دریافت نوشته‌های قابل مشاهده یک کاربر مشخص.
  ///
  /// دسترسی به نوشته‌ها در Backend و بر اساس حریم خصوصی
  /// حساب، سطح نمایش نوشته و رابطه دنبال‌کردن بررسی می‌شود.
  Future<PostFeedPage> getUserPosts({
    required int userId,
    required String token,
    int limit = 20,
    String? cursor,
  }) async {
    if (userId < 1) {
      throw const ApiException('شناسه کاربر معتبر نیست.');
    }

    if (token.isEmpty) {
      throw const ApiException(
        'برای دریافت نوشته‌های کاربر ابتدا وارد حساب کاربری شوید.',
        statusCode: 401,
      );
    }

    final path = _buildPaginatedPath(
      '/users/$userId/posts',
      limit: limit,
      cursor: cursor,
    );

    final response = await _apiClient.get(path, token: token);

    return _parsePostPage(response);
  }

  String _buildPaginatedPath(
    String endpoint, {
    required int limit,
    String? cursor,
    String? scope,
  }) {
    if (limit < 1 || limit > 50) {
      throw const ApiException('تعداد پست‌ها باید بین ۱ تا ۵۰ باشد.');
    }

    final normalizedCursor = cursor?.trim();

    final cursorValue = (normalizedCursor?.isNotEmpty ?? false)
        ? normalizedCursor
        : null;

    final uri = Uri(
      path: endpoint,
      queryParameters: {
        'limit': limit.toString(),
        'cursor': ?cursorValue,
        if (scope != null) 'scope': scope,
      },
    );

    return uri.toString();
  }

  PostFeedPage _parsePostPage(Map<String, dynamic> response) {
    final data = response['data'];
    final pagination = response['pagination'];

    if (data is! List) {
      throw const FormatException(
        'ساختار فهرست پست‌ها در پاسخ سرور معتبر نیست.',
      );
    }

    if (pagination is! Map) {
      throw const FormatException(
        'اطلاعات صفحه‌بندی پست‌ها در پاسخ سرور معتبر نیست.',
      );
    }

    final paginationData = Map<String, dynamic>.from(pagination);

    final hasMore = paginationData['has_more'];
    final nextCursor = paginationData['next_cursor'];

    if (hasMore is! bool) {
      throw const FormatException('وضعیت صفحه بعد در پاسخ سرور معتبر نیست.');
    }

    if (nextCursor != null && nextCursor is! String) {
      throw const FormatException('نشانگر صفحه بعد در پاسخ سرور معتبر نیست.');
    }

    if (hasMore && (nextCursor == null || nextCursor.isEmpty)) {
      throw const FormatException(
        'سرور وجود صفحه بعد را اعلام کرده اما نشانگر آن معتبر نیست.',
      );
    }

    final posts = data.map((item) {
      if (item is! Map) {
        throw const FormatException('اطلاعات یکی از پست‌ها معتبر نیست.');
      }

      return Post.fromJson(Map<String, dynamic>.from(item));
    }).toList();

    return PostFeedPage(
      posts: posts,
      hasMore: hasMore,
      nextCursor: nextCursor as String?,
    );
  }

  /// دریافت یک پست با شناسه.
  ///
  /// Backend بر اساس حساب کاربری و سطح دسترسی تصمیم می‌گیرد که پست قابل مشاهده است یا خیر.
  Future<Post> getPostById({required int postId, String? token}) async {
    if (postId < 1) {
      throw const ApiException('شناسه پست معتبر نیست.');
    }

    final response = await _apiClient.get('/posts/$postId', token: token);

    final data = response['data'];

    if (data is! Map) {
      throw const ApiException('ساختار پاسخ دریافت پست از سرور معتبر نیست.');
    }

    return Post.fromJson(Map<String, dynamic>.from(data));
  }

  /// انتشار یک پست عمومی.
  Future<Post> createPublicPost({
    required String content,
    required String token,
  }) async {
    final normalizedContent = content.trim();

    if (normalizedContent.isEmpty) {
      throw const ApiException('متن پست الزامی است.');
    }

    if (normalizedContent.length > 10000) {
      throw const ApiException(
        'متن پست نمی‌تواند بیشتر از ۱۰۰۰۰ کاراکتر باشد.',
      );
    }

    final response = await _apiClient.post(
      '/posts',
      token: token,
      body: {'content': normalizedContent},
    );

    final data = response['data'];

    if (data is! Map) {
      throw const ApiException('ساختار پاسخ انتشار پست از سرور معتبر نیست.');
    }

    return Post.fromJson(Map<String, dynamic>.from(data));
  }

  /// ثبت یا حذف همدلی با یک پست.
  Future<Map<String, dynamic>> setPostLike({
    required String postId,
    required bool isLiked,
    required String token,
  }) async {
    final path = '/posts/${Uri.encodeComponent(postId)}/like';

    final response = isLiked
        ? await _apiClient.post(path, token: token)
        : await _apiClient.delete(path, token: token);

    final data = response['data'];

    if (data is! Map) {
      throw const ApiException('ساختار پاسخ تغییر وضعیت همدلی معتبر نیست.');
    }

    return Map<String, dynamic>.from(data);
  }
}

/// Contains one page of posts and its pagination state.
class PostFeedPage {
  const PostFeedPage({
    required this.posts,
    required this.hasMore,
    required this.nextCursor,
  });

  final List<Post> posts;
  final bool hasMore;
  final String? nextCursor;
}