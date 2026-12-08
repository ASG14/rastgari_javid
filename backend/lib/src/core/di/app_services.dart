
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/auth/data/auth_repository.dart';
import 'package:backend/src/features/comments/application/comment_service.dart';
import 'package:backend/src/features/comments/data/comment_repository.dart';
import 'package:backend/src/features/memorial_profiles/application/memorial_profile_service.dart';
import 'package:backend/src/features/memorial_profiles/data/memorial_profile_repository.dart';
import 'package:backend/src/features/media/application/media_upload_service.dart';
import 'package:backend/src/features/media/data/media_upload_repository.dart';
import 'package:backend/src/features/media/domain/media_storage.dart';
import 'package:backend/src/features/media/infrastructure/local_media_storage.dart';
import 'package:backend/src/features/notifications/application/notification_service.dart';
import 'package:backend/src/features/notifications/data/notification_repository.dart';
import 'package:backend/src/features/posts/application/post_media_service.dart';
import 'package:backend/src/features/posts/application/post_service.dart';
import 'package:backend/src/features/posts/data/post_media_repository.dart';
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

/// Application dependency composition root.
class AppServices {
  /// Creates the application service container.
  AppServices({
    AuthService? authService,
    PostService? postService,
    PostMediaService? postMediaService,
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
    MediaUploadService? mediaUploadService,
    MediaStorage? mediaStorage,
  }) : _authService = authService,
       _postService = postService,
       _postMediaService = postMediaService,
       _commentService = commentService,
       _notificationService = notificationService,
       _memorialProfileService = memorialProfileService,
       _userService = userService,
       _userPublicProfileService = userPublicProfileService,
       _userRelationshipService = userRelationshipService,
       _userBlockService = userBlockService,
       _userBlockQueryService = userBlockQueryService,
       _userConnectionQueryService = userConnectionQueryService,
       _followRequestQueryService = followRequestQueryService,
       _mediaUploadService = mediaUploadService,
       _mediaStorage = mediaStorage;

  AuthService? _authService;
  PostService? _postService;
  PostMediaService? _postMediaService;
  CommentService? _commentService;
  NotificationService? _notificationService;
  MemorialProfileService? _memorialProfileService;
  UserService? _userService;
  UserPublicProfileService? _userPublicProfileService;
  UserRelationshipService? _userRelationshipService;
  UserBlockService? _userBlockService;
  UserBlockQueryService? _userBlockQueryService;
  UserConnectionQueryService? _userConnectionQueryService;
  FollowRequestQueryService? _followRequestQueryService;
  MediaUploadService? _mediaUploadService;
  MediaStorage? _mediaStorage;

  /// Authentication service.
  AuthService get authService => _authService ??= AuthService(AuthRepository());

  /// Post application service.
  PostService get postService => _postService ??= PostService(PostRepository());

  /// Post media application service.
  PostMediaService get postMediaService =>
      _postMediaService ??= PostMediaService(PostMediaRepository());

  /// Comment application service.
  CommentService get commentService =>
      _commentService ??= CommentService(CommentRepository());

  /// Notification application service.
  NotificationService get notificationService =>
      _notificationService ??= NotificationService(NotificationRepository());

  /// Memorial profile application service.
  MemorialProfileService get memorialProfileService =>
      _memorialProfileService ??= MemorialProfileService(
        MemorialProfileRepository(),
      );

  /// User application service.
  UserService get userService => _userService ??= UserService(UserRepository());

  /// Public profile application service.
  UserPublicProfileService get userPublicProfileService =>
      _userPublicProfileService ??= UserPublicProfileService(
        UserPublicProfileRepository(),
      );

  /// User relationship application service.
  UserRelationshipService get userRelationshipService =>
      _userRelationshipService ??= UserRelationshipService(
        UserRelationshipRepository(),
      );

  /// User block application service.
  UserBlockService get userBlockService =>
      _userBlockService ??= UserBlockService(UserBlockRepository());

  /// User block query service.
  UserBlockQueryService get userBlockQueryService =>
      _userBlockQueryService ??= UserBlockQueryService(
        UserBlockQueryRepository(),
      );

  /// User connection query service.
  UserConnectionQueryService get userConnectionQueryService =>
      _userConnectionQueryService ??= UserConnectionQueryService(
        UserConnectionQueryRepository(),
      );

  /// Follow request query service.
  FollowRequestQueryService get followRequestQueryService =>
      _followRequestQueryService ??= FollowRequestQueryService(
        FollowRequestQueryRepository(),
      );

  /// Shared media storage provider.
  MediaStorage get mediaStorage => _mediaStorage ??= LocalMediaStorage();

  /// Resumable media upload service.
  MediaUploadService get mediaUploadService =>
      _mediaUploadService ??= MediaUploadService(
        repository: const MediaUploadRepository(),
        storage: mediaStorage,
      );
}

/// Shared service container for all backend routes.
final appServices = AppServices();
