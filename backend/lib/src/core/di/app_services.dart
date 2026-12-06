import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/auth/data/auth_repository.dart';
import 'package:backend/src/features/comments/application/comment_service.dart';
import 'package:backend/src/features/comments/data/comment_repository.dart';
import 'package:backend/src/features/memorial_profiles/application/memorial_profile_service.dart';
import 'package:backend/src/features/memorial_profiles/data/memorial_profile_repository.dart';
import 'package:backend/src/features/notifications/application/notification_service.dart';
import 'package:backend/src/features/notifications/data/notification_repository.dart';
import 'package:backend/src/features/posts/application/post_service.dart';
import 'package:backend/src/features/posts/data/post_repository.dart';
import 'package:backend/src/features/users/application/follow_request_query_service.dart';
import 'package:backend/src/features/users/application/user_block_query_service.dart';
import 'package:backend/src/features/users/application/user_block_service.dart';
import 'package:backend/src/features/users/application/user_connection_query_service.dart';
import 'package:backend/src/features/users/application/user_public_profile_service.dart';
import 'package:backend/src/features/users/application/user_relationship_service.dart';
import 'package:backend/src/features/users/application/user_service.dart';
import 'package:backend/src/features/users/data/follow_request_query_repository.dart';
import 'package:backend/src/features/users/data/user_block_query_repository.dart';
import 'package:backend/src/features/users/data/user_block_repository.dart';
import 'package:backend/src/features/users/data/user_connection_query_repository.dart';
import 'package:backend/src/features/users/data/user_public_profile_repository.dart';
import 'package:backend/src/features/users/data/user_relationship_repository.dart';
import 'package:backend/src/features/users/data/user_repository.dart';

/// نقطه‌ی ترکیب سرویس‌ها (Composition Root).
///
/// هر سرویس و ریپازیتوری فقط یک بار ساخته می‌شود و در همه‌ی مسیرها مشترک است.
/// برای تست، هر سرویس را می‌توان از طریق سازنده با نسخه‌ی جعلی جایگزین کرد.
class AppServices {
  AppServices({
    AuthService? authService,
    PostService? postService,
    CommentService? commentService,
    NotificationService? notificationService,
    MemorialProfileService? memorialProfileService,
    UserService? userService,
    UserPublicProfileService? userPublicProfileService,
    UserRelationshipService? userRelationshipService,
    UserBlockService? userBlockService,
    UserBlockQueryService? userBlockQueryService,
    UserConnectionQueryService? userConnectionQueryService,
    FollowRequestQueryService? followRequestQueryService,
  }) : _authService = authService,
       _postService = postService,
       _commentService = commentService,
       _notificationService = notificationService,
       _memorialProfileService = memorialProfileService,
       _userService = userService,
       _userPublicProfileService = userPublicProfileService,
       _userRelationshipService = userRelationshipService,
       _userBlockService = userBlockService,
       _userBlockQueryService = userBlockQueryService,
       _userConnectionQueryService = userConnectionQueryService,
       _followRequestQueryService = followRequestQueryService;

  AuthService? _authService;
  AuthService get authService => _authService ??= AuthService(AuthRepository());

  PostService? _postService;
  PostService get postService => _postService ??= PostService(PostRepository());

  CommentService? _commentService;
  CommentService get commentService =>
      _commentService ??= CommentService(CommentRepository());

  NotificationService? _notificationService;
  NotificationService get notificationService =>
      _notificationService ??= NotificationService(NotificationRepository());

  MemorialProfileService? _memorialProfileService;
  MemorialProfileService get memorialProfileService =>
      _memorialProfileService ??= MemorialProfileService(
        MemorialProfileRepository(),
      );

  UserService? _userService;
  UserService get userService => _userService ??= UserService(UserRepository());

  UserPublicProfileService? _userPublicProfileService;
  UserPublicProfileService get userPublicProfileService =>
      _userPublicProfileService ??= UserPublicProfileService(
        UserPublicProfileRepository(),
      );

  UserRelationshipService? _userRelationshipService;
  UserRelationshipService get userRelationshipService =>
      _userRelationshipService ??= UserRelationshipService(
        UserRelationshipRepository(),
      );

  UserBlockService? _userBlockService;
  UserBlockService get userBlockService =>
      _userBlockService ??= UserBlockService(UserBlockRepository());

  UserBlockQueryService? _userBlockQueryService;
  UserBlockQueryService get userBlockQueryService => _userBlockQueryService ??=
      UserBlockQueryService(UserBlockQueryRepository());

  UserConnectionQueryService? _userConnectionQueryService;
  UserConnectionQueryService get userConnectionQueryService =>
      _userConnectionQueryService ??= UserConnectionQueryService(
        UserConnectionQueryRepository(),
      );

  FollowRequestQueryService? _followRequestQueryService;
  FollowRequestQueryService get followRequestQueryService =>
      _followRequestQueryService ??= FollowRequestQueryService(
        FollowRequestQueryRepository(),
      );
}

/// نمونه‌ی مشترک برای همه‌ی مسیرهای Backend.
final appServices = AppServices();
