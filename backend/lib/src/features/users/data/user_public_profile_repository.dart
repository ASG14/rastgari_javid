import 'package:backend/src/core/database/database_pool.dart';
import 'package:backend/src/core/database/sql_rules.dart';
import 'package:postgres/postgres.dart';

/// Handles database queries for public user profiles.
class UserPublicProfileRepository {
  /// Retrieves a user's public profile and relationship state.
  ///
  /// Returns null when the target user does not exist or is inactive.
  Future<Map<String, dynamic>?> getPublicProfile({
    required int viewerUserId,
    required int targetUserId,
  }) async {
    final result = await database.execute(
      Sql.named('''
        SELECT
          u.id,
          u.username,
          u.display_name,
          u.bio,
          u.avatar_media_asset_id,
          u.is_private,
          u.created_at,

          (
            SELECT COUNT(*)
            FROM public.user_follows AS f
            INNER JOIN public.users AS follower
              ON follower.id = f.follower_user_id
            WHERE f.following_user_id = u.id
              AND follower.status = 'active'
              AND ${SqlRules.notDeleted('follower')}
          ) AS followers_count,

          (
            SELECT COUNT(*)
            FROM public.user_follows AS f
            INNER JOIN public.users AS following
              ON following.id = f.following_user_id
            WHERE f.follower_user_id = u.id
              AND following.status = 'active'
              AND ${SqlRules.notDeleted('following')}
          ) AS following_count,

          (
            SELECT COUNT(*)
            FROM public.posts AS p
            WHERE p.user_id = u.id
              AND p.status = 'published'
              AND ${SqlRules.notDeleted('p')}
          ) AS posts_count,

          (
            SELECT COUNT(DISTINCT mp.id)
            FROM public.memorial_profiles AS mp
            LEFT JOIN public.memorial_members AS mm
              ON mm.memorial_profile_id = mp.id
              AND mm.user_id = u.id
            WHERE ${SqlRules.notDeleted('mp')}
              AND (
                mp.created_by_user_id = u.id
                OR mm.user_id IS NOT NULL
              )
          ) AS memorial_profiles_count,

          EXISTS (
            SELECT 1
            FROM public.user_follows
            WHERE follower_user_id = @viewerUserId
              AND following_user_id = u.id
          ) AS is_following,

          EXISTS (
            SELECT 1
            FROM public.user_follows
            WHERE follower_user_id = u.id
              AND following_user_id = @viewerUserId
          ) AS is_followed_by,

          EXISTS (
            SELECT 1
            FROM public.follow_requests
            WHERE requester_user_id = @viewerUserId
              AND target_user_id = u.id
              AND status = 'pending'
          ) AS has_pending_follow_request,

          EXISTS (
            SELECT 1
            FROM public.follow_requests
            WHERE requester_user_id = u.id
              AND target_user_id = @viewerUserId
              AND status = 'pending'
          ) AS has_incoming_follow_request,

          EXISTS (
            SELECT 1
            FROM public.user_blocks
            WHERE (
              blocker_user_id = @viewerUserId
              AND blocked_user_id = u.id
            )
            OR (
              blocker_user_id = u.id
              AND blocked_user_id = @viewerUserId
            )
          ) AS is_blocked

        FROM public.users AS u
        WHERE u.id = @targetUserId
          AND u.status = 'active'
          AND ${SqlRules.notDeleted('u')}
        LIMIT 1
      '''),
      parameters: {
        'viewerUserId': viewerUserId,
        'targetUserId': targetUserId,
      },
    );

    if (result.isEmpty) return null;

    final data = result.first.toColumnMap();

    if (data['is_blocked'] == true) {
      return {
        'status': 'blocked',
      };
    }

    final isPrivate = data['is_private'] == true;
    final isFollowing = data['is_following'] == true;
    final isOwnProfile = viewerUserId == targetUserId;

    final canViewPosts = isOwnProfile || !isPrivate || isFollowing;

    final stats = {
      'posts_count': _toInt(data['posts_count']),
      'followers_count': _toInt(data['followers_count']),
      'following_count': _toInt(data['following_count']),
      'memorial_profiles_count': _toInt(data['memorial_profiles_count']),
    };

    return {
      'status': 'found',
      'profile': {
        'id': _toInt(data['id']),
        'username': data['username'],
        'display_name': data['display_name'],
        'bio': data['bio'],
        'avatar_media_asset_id': _toNullableInt(
          data['avatar_media_asset_id'],
        ),
        'is_private': isPrivate,
        'created_at': data['created_at']?.toString(),

        'stats': stats,

        // Legacy fields retained for compatibility.
        ...stats,

        'can_view_posts': canViewPosts,
        'relationship': {
          'is_following': isFollowing,
          'is_followed_by': data['is_followed_by'] == true,
          'has_pending_follow_request':
              data['has_pending_follow_request'] == true,
          'has_incoming_follow_request':
              data['has_incoming_follow_request'] == true,
        },
      },
    };
  }

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is BigInt) return value.toInt();
    if (value is num) return value.toInt();

    return int.parse(value.toString());
  }

  int? _toNullableInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is BigInt) return value.toInt();
    if (value is num) return value.toInt();

    return int.tryParse(value.toString());
  }
}
