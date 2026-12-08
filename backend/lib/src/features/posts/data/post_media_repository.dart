
import 'package:backend/src/core/database/database_pool.dart';
import 'package:postgres/postgres.dart';

/// Database operations for post media attachments.
class PostMediaRepository {
  /// Creates a published post and attaches its media atomically.
  Future<Map<String, dynamic>> createPublicPost({
    required int userId,
    required String content,
    required List<Map<String, dynamic>> media,
  }) {
    return database.runTx((session) async {
      final mediaIds = media
          .map((item) => item['media_asset_id'] as int)
          .toList();

      if (mediaIds.isNotEmpty) {
        final placeholders = <String>[];
        final parameters = <String, dynamic>{'userId': userId};

        for (var i = 0; i < mediaIds.length; i++) {
          final key = 'assetId$i';
          placeholders.add('@$key');
          parameters[key] = mediaIds[i];
        }

        final assets = await session.execute(
          Sql.named('''
            SELECT id
            FROM public.media_assets
            WHERE id IN (${placeholders.join(', ')})
              AND uploaded_by_user_id = @userId
              AND processing_status = 'ready'
              AND deleted_at IS NULL
            FOR UPDATE
          '''),
          parameters: parameters,
        );

        if (assets.length != mediaIds.length) {
          throw const PostMediaException(
            'یک یا چند رسانه پیدا نشدند، هنوز آماده نیستند یا متعلق به شما نیستند.',
            statusCode: 422,
          );
        }
      }

      final insertedPost = await session.execute(
        Sql.named('''
          INSERT INTO public.posts (
            user_id,
            content,
            visibility,
            status,
            published_at
          )
          VALUES (
            @userId,
            @content,
            'public',
            'published',
            CURRENT_TIMESTAMP
          )
          RETURNING
            id,
            user_id,
            content,
            visibility,
            published_at,
            created_at
        '''),
        parameters: {
          'userId': userId,
          'content': content,
        },
      );

      if (insertedPost.isEmpty) {
        throw StateError('The post was not created.');
      }

      final post = insertedPost.first.toColumnMap();
      final postId = (post['id'] as num).toInt();

      await session.execute(
        Sql.named('''
          INSERT INTO public.post_stats (post_id)
          VALUES (@postId)
        '''),
        parameters: {'postId': postId},
      );

      for (var i = 0; i < media.length; i++) {
        final item = media[i];

        await session.execute(
          Sql.named('''
            INSERT INTO public.post_media (
              post_id,
              media_asset_id,
              sort_order,
              alt_text
            )
            VALUES (
              @postId,
              @assetId,
              @sortOrder,
              @altText
            )
          '''),
          parameters: {
            'postId': postId,
            'assetId': item['media_asset_id'],
            'sortOrder': i,
            'altText': item['alt_text'],
          },
        );
      }

      final result = await session.execute(
        Sql.named('''
          SELECT
            p.id AS post_id,
            p.content,
            p.visibility,
            p.published_at,
            p.created_at,
            u.id AS author_id,
            u.username,
            u.display_name,
            u.avatar_storage_key,
            COALESCE(s.likes_count, 0) AS likes_count,
            COALESCE(s.comments_count, 0) AS comments_count,
            COALESCE(s.reposts_count, 0) AS reposts_count,
            FALSE AS is_liked
          FROM public.posts AS p
          JOIN public.users AS u ON u.id = p.user_id
          LEFT JOIN public.post_stats AS s ON s.post_id = p.id
          WHERE p.id = @postId
          LIMIT 1
        '''),
        parameters: {'postId': postId},
      );

      if (result.isEmpty) {
        throw StateError('The created post could not be retrieved.');
      }

      final row = result.first.toColumnMap();

      return {
        'id': row['post_id'],
        'content': row['content'],
        'visibility': row['visibility'],
        'published_at': row['published_at']?.toString(),
        'created_at': row['created_at']?.toString(),
        'author': {
          'id': row['author_id'],
          'username': row['username'],
          'display_name': row['display_name'],
          'avatar_storage_key': row['avatar_storage_key'],
        },
        'likes_count': row['likes_count'],
        'comments_count': row['comments_count'],
        'reposts_count': row['reposts_count'],
        'is_liked': false,
      };
    });
  }

  /// Retrieves media and all available variants for multiple posts.
  ///
  /// Returns a map keyed by post ID.
  Future<Map<int, List<Map<String, dynamic>>>> getMediaForPosts({
    required List<int> postIds,
  }) async {
    if (postIds.isEmpty) {
      return {};
    }

    final placeholders = <String>[];
    final parameters = <String, dynamic>{};

    for (var i = 0; i < postIds.length; i++) {
      final key = 'postId$i';
      placeholders.add('@$key');
      parameters[key] = postIds[i];
    }

    final result = await database.execute(
      Sql.named('''
        SELECT
          pm.post_id,
          pm.media_asset_id,
          pm.sort_order,
          pm.alt_text,
          assets.media_type,
          assets.mime_type AS original_mime_type,
          assets.width AS original_width,
          assets.height AS original_height,
          variants.variant_key,
          variants.mime_type AS variant_mime_type,
          variants.width AS variant_width,
          variants.height AS variant_height,
          variants.size_bytes AS variant_size_bytes
        FROM public.post_media AS pm
        JOIN public.media_assets AS assets
          ON assets.id = pm.media_asset_id
        LEFT JOIN public.media_variants AS variants
          ON variants.media_asset_id = assets.id
        WHERE pm.post_id IN (${placeholders.join(', ')})
          AND assets.processing_status = 'ready'
          AND assets.deleted_at IS NULL
        ORDER BY pm.post_id, pm.sort_order, variants.variant_key
      '''),
      parameters: parameters,
    );

    final grouped = <int, Map<int, Map<String, dynamic>>>{};

    for (final row in result) {
      final data = row.toColumnMap();
      final postId = (data['post_id'] as num).toInt();
      final assetId = (data['media_asset_id'] as num).toInt();

      final postMedia = grouped.putIfAbsent(postId, () => {});
      final media = postMedia.putIfAbsent(assetId, () {
        return {
          'media_asset_id': assetId,
          'media_type': data['media_type'],
          'mime_type': data['original_mime_type'],
          'width': data['original_width'],
          'height': data['original_height'],
          'sort_order': data['sort_order'],
          'alt_text': data['alt_text'],
          'variants': <Map<String, dynamic>>[],
        };
      });

      final variantKey = data['variant_key'] as String?;

      if (variantKey != null) {
        final variants = media['variants'] as List<Map<String, dynamic>>;

        variants.add({
          'key': variantKey,
          'mime_type': data['variant_mime_type'],
          'size_bytes': data['variant_size_bytes'],
          'width': data['variant_width'],
          'height': data['variant_height'],
          'url': '/media/$assetId?variant=$variantKey',
        });
      }
    }

    return grouped.map(
      (postId, mediaMap) => MapEntry(
        postId,
        mediaMap.values.toList(),
      ),
    );
  }
}

/// Represents a post media validation or persistence error.
class PostMediaException implements Exception {
  const PostMediaException(
    this.message, {
    this.statusCode = 400,
  });

  final String message;
  final int statusCode;

  @override
  String toString() => message;
}
