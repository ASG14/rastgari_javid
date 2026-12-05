import 'package:flutter/material.dart';

import '../../core/session/session_user.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/comments/presentation/screens/post_comments_screen.dart';
import '../../features/posts/data/posts_repository.dart';
import '../../features/posts/presentation/screens/post_detail_screen.dart';
import '../../features/profile/presentation/screens/user_profile_screen.dart';

/// مرکز مسیریابی به پروفایل‌ها و پست‌ها.
///
/// پروفایل خود کاربر از طریق تب «پروفایل من» در MainNavigation باز می‌شود و
/// پروفایل سایر کاربران و پست‌ها از طریق route. تصمیم‌گیری در این کلاس انجام می‌شود
/// تا کارت‌ها و صفحات نیازی به تکرار این منطق نداشته باشند.
class AppNavigation {
  AppNavigation._();

  static const int profileTabIndex = 4;

  /// درخواست تغییر تب اصلی. MainNavigation به آن گوش می‌دهد و پس از اجرا مقدار را null می‌کند.
  static final ValueNotifier<int?> requestedTab = ValueNotifier<int?>(null);

  /// بازگشت به ریشه برنامه و انتخاب تب «پروفایل من».
  static void openOwnProfile(BuildContext context) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    requestedTab.value = profileTabIndex;
  }

  /// باز کردن پروفایل یک کاربر.
  ///
  /// منبع اصلی شناسه کاربر فعلی، نشست ([SessionUser]) است تا همه‌ی ورودی‌ها
  /// یک تصمیم یکسان بگیرند. [currentUserId] فقط وقتی استفاده می‌شود که نشست
  /// هنوز مقداردهی نشده باشد.
  static void openUserProfile({
    required BuildContext context,
    required int targetUserId,
    required AuthRepository authRepository,
    int? currentUserId,
  }) {
    final viewerId = SessionUser.userId ?? currentUserId;

    if (viewerId != null && targetUserId == viewerId) {
      openOwnProfile(context);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserProfileScreen(
          userId: targetUserId,
          currentUserId: viewerId ?? 0,
          authRepository: authRepository,
        ),
      ),
    );
  }

  /// باز کردن گفتگوهای یک پست و رساندن کاربر به دیدگاه مشخص.
  ///
  /// چون صفحه‌ی دیدگاه‌ها به شیء پست نیاز دارد، ابتدا پست دریافت می‌شود.
  /// در صورت خطا، Exception پرتاب می‌شود تا فراخواننده پیام مناسب نمایش دهد.
  static Future<void> openCommentInPost({
    required BuildContext context,
    required int postId,
    required int commentId,
    required AuthRepository authRepository,
  }) async {
    final token = await authRepository.readAccessToken();

    final post = await PostsRepository().getPostById(
      postId: postId,
      token: token,
    );

    if (!context.mounted) return;

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PostCommentsScreen(
          post: post,
          authRepository: authRepository,
          highlightCommentId: commentId,
        ),
      ),
    );
  }

  /// باز کردن صفحه یک پست با شناسه.
  static void openPost({
    required BuildContext context,
    required int postId,
    required AuthRepository authRepository,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            PostDetailScreen(postId: postId, authRepository: authRepository),
      ),
    );
  }
}
