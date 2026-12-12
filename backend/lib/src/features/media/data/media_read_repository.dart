import 'package:backend/src/core/database/database_pool.dart';
import 'package:backend/src/core/database/post_visibility_sql.dart';
import 'package:postgres/postgres.dart';

/// Reads media metadata while enforcing ownership and post visibility.
class MediaReadRepository {
  const MediaReadRepository();

  /// Returns a ready media variant visible to [currentUserId].
  ///
  /// A null viewer represents an anonymous request.
  /// Returns null for missing, deleted, unprocessed, or inaccessible media.
  Future<Map<String, dynamic>?> getReadableMedia({
    required int mediaAssetId,
    required int? currentUserId,
    required String variantKey,
  }) async {
    final result = await database.execute(
      Sql.named('''
        SELECT
          assets.id AS media_asset_id,
          assets.uploaded_by_user_id,
          assets.media_type,
          variants.variant_key,
          variants.storage_key,
          variants.mime_type,
          variants.size_bytes,
          variants.width,
          variants.height,
          variants.checksum_sha256,
          assets.visibility
        FROM public.media_assets AS assets
        JOIN public.media_variants AS variants
          ON variants.media_asset_id = assets.id
        WHERE assets.id = @mediaAssetId
          AND variants.variant_key = @variantKey
          AND assets.processing_status = 'ready'
          AND assets.deleted_at IS NULL
          AND (
            assets.uploaded_by_user_id =
              CAST(@currentUserId AS BIGINT)

            OR assets.visibility = 'public'

            OR EXISTS (
              SELECT 1
              FROM public.users AS avatar_users
              WHERE avatar_users.avatar_media_asset_id = assets.id
                AND avatar_users.status = 'active'
                AND avatar_users.deleted_at IS NULL
                AND NOT EXISTS (
                  SELECT 1
                  FROM public.user_blocks AS blocks
                  WHERE (
                    blocks.blocker_user_id = @currentUserId
                    AND blocks.blocked_user_id = avatar_users.id
                  )
                  OR (
                    blocks.blocker_user_id = avatar_users.id
                    AND blocks.blocked_user_id = @currentUserId
                  )
                )
            )

            OR EXISTS (
              SELECT 1
              FROM public.post_media AS post_media
              JOIN public.posts AS posts
                ON posts.id = post_media.post_id
              JOIN public.users AS authors
                ON authors.id = posts.user_id
              WHERE post_media.media_asset_id = assets.id

                AND ${PostVisibilitySql.publishedPostOfActiveAuthor(post: 'posts', author: 'authors')}

                AND ${PostVisibilitySql.visibleToViewer(post: 'posts', author: 'authors', viewer: '@currentUserId')}

                AND ${PostVisibilitySql.notBlockedBetween(author: 'authors', viewer: '@currentUserId', viewerMayBeNull: true)}
            )
          )
        LIMIT 1
      '''),
      parameters: {
        'mediaAssetId': mediaAssetId,
        'currentUserId': currentUserId,
        'variantKey': variantKey,
      },
    );

    if (result.isEmpty) return null;

    return result.first.toColumnMap();
  }
}
