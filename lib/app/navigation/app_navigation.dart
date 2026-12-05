import 'package:flutter/material.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/profile/presentation/screens/user_profile_screen.dart';

/// مرکز مسیریابی به پروفایل‌ها.
///
/// پروفایل خود کاربر از طریق تب «پروفایل من» در MainNavigation باز می‌شود و
/// پروفایل سایر کاربران از طریق route. تصمیم‌گیری در این کلاس انجام می‌شود تا
/// کارت‌ها و صفحات نیازی به تکرار این منطق نداشته باشند.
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

  /// باز کردن پروفایل یک کاربر. اگر شناسه برابر کاربر واردشده باشد، تب پروفایل من انتخاب می‌شود.
  static void openUserProfile({
    required BuildContext context,
    required int targetUserId,
    required int currentUserId,
    required AuthRepository authRepository,
  }) {
    if (targetUserId == currentUserId) {
      openOwnProfile(context);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserProfileScreen(
          userId: targetUserId,
          currentUserId: currentUserId,
          authRepository: authRepository,
        ),
      ),
    );
  }
}
