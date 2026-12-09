import 'package:backend/src/features/posts/data/post_media_repository.dart';

export 'package:backend/src/features/posts/data/post_media_repository.dart'
    show PostMediaException;

/// Application service for post media attachments.
class PostMediaService {
  /// Creates a post media service.
  PostMediaService(this._repository);

  final PostMediaRepository _repository;

  /// Creates a post with its media attachments.
  Future<Map<String, dynamic>> createPublicPost({
    required int userId,
    required String content,
    List<dynamic>? media,
  }) async {
    if (userId < 1) {
      throw const PostMediaException(
        'شناسه کاربر معتبر نیست.',
        statusCode: 401,
      );
    }

    final normalizedContent = content.trim();

    if (normalizedContent.isEmpty) {
      throw const PostMediaException(
        'متن پست نمی‌تواند خالی باشد.',
      );
    }

    if (normalizedContent.length > 10000) {
      throw const PostMediaException(
        'متن پست نمی‌تواند بیشتر از ۱۰۰۰۰ کاراکتر باشد.',
      );
    }

    final normalizedMedia = <Map<String, dynamic>>[];
    final seenIds = <int>{};

    if (media != null) {
      if (media.length > 10) {
        throw const PostMediaException(
          'هر پست حداکثر می‌تواند ۱۰ رسانه داشته باشد.',
        );
      }

      for (final item in media) {
        if (item is! Map) {
          throw const PostMediaException(
            'ساختار اطلاعات رسانه معتبر نیست.',
          );
        }

        final rawId = item['media_asset_id'];
        final assetId = rawId is int
            ? rawId
            : rawId is String
            ? int.tryParse(rawId)
            : null;

        if (assetId == null || assetId < 1) {
          throw const PostMediaException(
            'شناسه یکی از رسانه‌ها معتبر نیست.',
          );
        }

        if (!seenIds.add(assetId)) {
          throw const PostMediaException(
            'یک رسانه نمی‌تواند بیش از یک بار به همان پست متصل شود.',
          );
        }

        final rawAltText = item['alt_text'];

        if (rawAltText != null && rawAltText is! String) {
          throw const PostMediaException(
            'متن جایگزین رسانه معتبر نیست.',
          );
        }

        final altText = (rawAltText as String?)?.trim();

        if (altText != null && altText.length > 500) {
          throw const PostMediaException(
            'متن جایگزین رسانه نمی‌تواند بیشتر از ۵۰۰ کاراکتر باشد.',
          );
        }

        normalizedMedia.add({
          'media_asset_id': assetId,
          'alt_text': altText == null || altText.isEmpty ? null : altText,
        });
      }
    }

    final post = await _repository.createPublicPost(
      userId: userId,
      content: normalizedContent,
      media: normalizedMedia,
    );

    final enriched = await attachToPosts([post]);

    return enriched.first;
  }

  /// Adds media information to a collection of posts.
  Future<List<Map<String, dynamic>>> attachToPosts(
    List<Map<String, dynamic>> posts,
  ) async {
    if (posts.isEmpty) {
      return posts;
    }

    final postIds = <int>[];

    for (final post in posts) {
      final rawId = post['id'];

      final id = rawId is int
          ? rawId
          : rawId is num
          ? rawId.toInt()
          : null;

      if (id != null && id > 0) {
        postIds.add(id);
      }
    }

    if (postIds.isEmpty) {
      return posts
          .map((post) => {...post, 'media': <Map<String, dynamic>>[]})
          .toList();
    }

    final mediaByPost = await _repository.getMediaForPosts(
      postIds: postIds,
    );

    return posts.map((post) {
      final rawId = post['id'];
      final postId = rawId is num ? rawId.toInt() : -1;

      return {
        ...post,
        'media': mediaByPost[postId] ?? <Map<String, dynamic>>[],
      };
    }).toList();
  }
}
