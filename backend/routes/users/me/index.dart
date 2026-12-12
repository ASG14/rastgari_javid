import 'dart:io';

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/core/di/app_services.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/users/application/user_service.dart';
import 'package:dart_frog/dart_frog.dart';

final _userService = appServices.userService;

/// Converts values that are not directly JSON-encodable.
Object? _toJsonSafe(Object? value) {
  if (value is DateTime) {
    return value.toIso8601String();
  }

  if (value is Map) {
    return value.map(
      (key, item) => MapEntry(key.toString(), _toJsonSafe(item)),
    );
  }

  if (value is Iterable) {
    return value.map(_toJsonSafe).toList();
  }

  return value;
}

Future<Response> onRequest(RequestContext context) async {
  final method = context.request.method.value;

  if (method != 'GET' && method != 'PATCH') {
    return Response.json(
      statusCode: 405,
      body: {'error': 'این متد پشتیبانی نمی‌شود.'},
    );
  }

  final Map<String, dynamic> currentUser;

  try {
    currentUser = await requireCurrentUser(
      context,
      missingTokenMessage: 'برای ادامه ابتدا وارد حساب کاربری شوید.',
      malformedTokenMessage: 'فرمت توکن ورود معتبر نیست.',
      invalidUserMessage: 'اطلاعات حساب کاربری معتبر نیست.',
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    stderr
      ..writeln('========== USER PROFILE AUTH ERROR ==========')
      ..writeln('Error: $error')
      ..writeln('StackTrace: $stackTrace')
      ..writeln('=============================================');

    return Response.json(
      statusCode: 500,
      body: {'error': 'در پردازش اطلاعات پروفایل خطایی رخ داد.'},
    );
  }

  final userId = userIdFromUser(currentUser);

  try {
    if (method == 'GET') {
      return Response.json(
        body: {
          'message': 'اطلاعات پروفایل دریافت شد.',
          'data': _toJsonSafe(currentUser),
        },
      );
    }

    final Object? decoded;

    try {
      decoded = await context.request.json();
    } catch (_) {
      return Response.json(
        statusCode: 400,
        body: {'error': 'بدنه درخواست باید JSON معتبر باشد.'},
      );
    }

    if (decoded is! Map<String, dynamic>) {
      return Response.json(
        statusCode: 400,
        body: {'error': 'ساختار درخواست معتبر نیست.'},
      );
    }

    final username = decoded['username'];
    final displayName = decoded['display_name'];

    final updateBio = decoded.containsKey('bio');
    final bio = decoded['bio'];

    final updateIsPrivate = decoded.containsKey('is_private');
    final isPrivate = decoded['is_private'];

    final updateAvatar = decoded.containsKey('avatar_media_asset_id');
    final avatarMediaAssetId = decoded['avatar_media_asset_id'];

    if (username != null && username is! String) {
      return Response.json(
        statusCode: 400,
        body: {'error': 'نام کاربری باید متن باشد.'},
      );
    }

    if (displayName != null && displayName is! String) {
      return Response.json(
        statusCode: 400,
        body: {'error': 'نام نمایشی باید متن باشد.'},
      );
    }

    if (updateBio && bio != null && bio is! String) {
      return Response.json(
        statusCode: 400,
        body: {'error': 'توضیحات پروفایل باید متن یا null باشد.'},
      );
    }

    if (updateIsPrivate && isPrivate is! bool) {
      return Response.json(
        statusCode: 400,
        body: {'error': 'وضعیت حریم خصوصی باید true یا false باشد.'},
      );
    }

    if (updateAvatar &&
        avatarMediaAssetId != null &&
        avatarMediaAssetId is! int) {
      return Response.json(
        statusCode: 400,
        body: {'error': 'شناسه تصویر پروفایل باید عدد صحیح یا null باشد.'},
      );
    }

    if (username == null &&
        displayName == null &&
        !updateBio &&
        !updateIsPrivate &&
        !updateAvatar) {
      return Response.json(
        statusCode: 400,
        body: {
          'error': 'حداقل یک فیلد برای به‌روزرسانی ارسال کنید.',
        },
      );
    }

    final updatedProfile = await _userService.updateProfile(
      userId: userId,
      username: username as String?,
      displayName: displayName as String?,
      updateBio: updateBio,
      bio: bio as String?,
      updateIsPrivate: updateIsPrivate,
      isPrivate: isPrivate as bool?,
      updateAvatar: updateAvatar,
      avatarMediaAssetId: avatarMediaAssetId as int?,
    );

    return Response.json(
      body: {
        'message': 'پروفایل با موفقیت به‌روزرسانی شد.',
        'data': _toJsonSafe(updatedProfile),
      },
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } on UserException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    stderr
      ..writeln('========== USER PROFILE ERROR ==========')
      ..writeln('Error: $error')
      ..writeln('StackTrace: $stackTrace')
      ..writeln('========================================');

    return Response.json(
      statusCode: 500,
      body: {'error': 'در پردازش اطلاعات پروفایل خطایی رخ داد.'},
    );
  }
}
