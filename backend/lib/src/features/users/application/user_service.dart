import 'package:backend/src/features/users/data/user_repository.dart';

/// Represents a profile-related validation error.
class UserException implements Exception {
  const UserException(
    this.message, {
    this.statusCode = 400,
  });

  final String message;
  final int statusCode;

  @override
  String toString() => message;
}

/// Handles user profile operations and validation.
class UserService {
  UserService(this._repository);

  final UserRepository _repository;

  /// Updates the authenticated user's profile.
  ///
  /// Omitted fields remain unchanged.
  /// Sending bio: null clears the bio.
  /// Setting updateAvatar to true with a null asset ID clears the avatar.
  Future<Map<String, dynamic>> updateProfile({
    required int userId,
    String? username,
    String? displayName,
    bool updateBio = false,
    String? bio,
    bool updateIsPrivate = false,
    bool? isPrivate,
    bool updateAvatar = false,
    int? avatarMediaAssetId,
  }) async {
    if (userId < 1) {
      throw const UserException(
        'شناسه کاربر معتبر نیست.',
        statusCode: 401,
      );
    }

    if (updateIsPrivate && isPrivate == null) {
      throw const UserException(
        'وضعیت حریم خصوصی حساب معتبر نیست.',
      );
    }

    if (updateAvatar && avatarMediaAssetId != null) {
      if (avatarMediaAssetId < 1) {
        throw const UserException(
          'شناسه تصویر پروفایل معتبر نیست.',
        );
      }

      final isValidAvatar = await _repository.isOwnedReadyImage(
        userId: userId,
        mediaAssetId: avatarMediaAssetId,
      );

      if (!isValidAvatar) {
        throw const UserException(
          'تصویر انتخاب‌شده معتبر نیست، متعلق به حساب شما نیست '
          'یا هنوز پردازش آن کامل نشده است.',
          statusCode: 422,
        );
      }
    }

    final normalizedUsername = username?.trim();
    final normalizedDisplayName = displayName?.trim();
    final normalizedBio = bio?.trim();

    if (normalizedUsername != null) {
      if (!RegExp(r'^[A-Za-z0-9_]{3,30}$').hasMatch(normalizedUsername)) {
        throw const UserException(
          'نام کاربری باید ۳ تا ۳۰ کاراکتر و شامل '
          'حروف انگلیسی، عدد یا زیرخط باشد.',
        );
      }

      if (await _repository.usernameExists(
        username: normalizedUsername,
        excludingUserId: userId,
      )) {
        throw const UserException(
          'این نام کاربری قبلاً ثبت شده است.',
          statusCode: 409,
        );
      }
    }

    if (normalizedDisplayName != null &&
        (normalizedDisplayName.isEmpty || normalizedDisplayName.length > 100)) {
      throw const UserException(
        'نام نمایشی باید بین ۱ تا ۱۰۰ کاراکتر باشد.',
      );
    }

    if (updateBio && normalizedBio != null && normalizedBio.length > 500) {
      throw const UserException(
        'توضیحات پروفایل نمی‌تواند بیشتر از ۵۰۰ کاراکتر باشد.',
      );
    }

    final currentProfile = await _repository.getProfile(userId);

    if (currentProfile == null) {
      throw const UserException(
        'کاربر موردنظر یافت نشد یا حساب او فعال نیست.',
        statusCode: 404,
      );
    }

    final updatedProfile = await _repository.updateProfile(
      userId: userId,
      username: normalizedUsername ?? currentProfile['username'] as String,
      displayName:
          normalizedDisplayName ?? currentProfile['display_name'] as String,
      updateBio: updateBio,
      bio: normalizedBio,
      updateIsPrivate: updateIsPrivate,
      isPrivate: isPrivate,
      updateAvatar: updateAvatar,
      avatarMediaAssetId: avatarMediaAssetId,
    );

    if (updatedProfile == null) {
      throw const UserException(
        'به‌روزرسانی پروفایل انجام نشد.',
        statusCode: 404,
      );
    }

    return updatedProfile;
  }
}
