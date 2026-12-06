import 'dart:developer' as developer;

import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/features/auth/application/auth_service.dart';
import 'package:backend/src/features/users/application/user_public_profile_service.dart';
import 'package:backend/src/features/users/data/user_public_profile_repository.dart';
import 'package:dart_frog/dart_frog.dart';


final _profileService = UserPublicProfileService(
  UserPublicProfileRepository(),
);

/// Handles GET requests for public user profiles.
Future<Response> onRequest(
  RequestContext context,
  String id,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response.json(
      statusCode: 405,
      body: {'error': 'این متد پشتیبانی نمی‌شود.'},
    );
  }

  final int userId;

  try {
    userId = await requireUserId(
      context,
      missingTokenMessage: 'برای مشاهده پروفایل ابتدا وارد حساب کاربری شوید.',
      malformedTokenMessage: 'فرمت توکن ورود معتبر نیست.',
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Authentication failed for users route.',
      error: error,
      stackTrace: stackTrace,
      name: 'users.auth',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'بررسی هویت کاربر با خطا مواجه شد.'},
    );
  }

  final targetUserId = int.tryParse(id);

  if (targetUserId == null || targetUserId < 1) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'شناسه کاربر مقصد معتبر نیست.'},
    );
  }

  try {
    final viewerUserId = userId;

    final profile = await _profileService.getPublicProfile(
      viewerUserId: viewerUserId,
      targetUserId: targetUserId,
    );

    return Response.json(
      body: {
        'message': 'پروفایل کاربر دریافت شد.',
        'data': profile,
      },
    );
  } on AuthException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } on UserPublicProfileException catch (error) {
    return Response.json(
      statusCode: error.statusCode,
      body: {'error': error.message},
    );
  } catch (error, stackTrace) {
    developer.log(
      'Failed to retrieve public user profile.',
      error: error,
      stackTrace: stackTrace,
      name: 'users.public_profile',
    );

    return Response.json(
      statusCode: 500,
      body: {'error': 'دریافت پروفایل کاربر با خطا مواجه شد.'},
    );
  }
}
